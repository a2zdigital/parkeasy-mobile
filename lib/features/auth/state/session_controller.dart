import 'dart:async';

import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/auth/token_store.dart';
import 'package:app/core/files/picked_file.dart';
import 'package:app/core/providers.dart';
import 'package:app/features/auth/data/auth_repository.dart';
import 'package:app/features/auth/data/models/session.dart';
import 'package:app/features/auth/data/models/user.dart';
import 'package:app/features/auth/state/registration_role.dart';
import 'package:app/features/auth/state/session_state.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Work that runs when the person signs out or closes their account,
/// before the token is cleared, such as removing this device's push token.
///
/// [accountClosed] is true after the account was closed: the server has
/// already ended every session, so only work on this device is done.
typedef SessionEndTask = Future<void> Function({required bool accountClosed});

/// Features add to it; the session does not depend on them. Each task is
/// best-effort and must not throw.
final beforeSignOutProvider = Provider<List<SessionEndTask>>((ref) => []);

final sessionControllerProvider =
    NotifierProvider<SessionController, SessionState>(SessionController.new);

/// The single owner of "who is signed in". It writes and clears the
/// token; nothing else does.
class SessionController extends Notifier<SessionState> {
  @override
  SessionState build() {
    // The API refused the token somewhere in the app: sign out everywhere.
    final subscription = ref
        .watch(authEventsProvider)
        .unauthenticated
        .listen((_) => unawaited(expire()));
    ref.onDispose(subscription.cancel);

    return const SessionUnknown();
  }

  /// Called once at start-up, and again from the "Try again" action.
  Future<void> restore() async {
    state = const SessionUnknown();

    try {
      final tokenStore = ref.read(tokenStoreProvider);
      final token = await tokenStore.read();
      final now = ref.read(clockProvider)().toUtc();
      if (token == null || token.isExpiredAt(now)) {
        await expire();
        return;
      }

      try {
        final user = await ref.read(authRepositoryProvider).currentUser();
        final storedIntent = await tokenStore.readRegistrationIntent();
        var registrationRole = RegistrationRole.fromStorageValue(storedIntent);
        if (user.isOwner ||
            registrationRole == null ||
            (registrationRole == RegistrationRole.customer &&
                user.isProfileComplete)) {
          await tokenStore.clearRegistrationIntent();
          registrationRole = null;
        }
        state = SignedIn(user, registrationRole: registrationRole);
      } on ApiException catch (failure) {
        if (failure.code == ApiErrorCode.unauthenticated) {
          await expire();
        } else {
          state = SessionRestoreFailed(failure);
        }
      }
    } on PlatformException {
      _failRestoreForStorage();
    } on MissingPluginException {
      _failRestoreForStorage();
    }
  }

  void _failRestoreForStorage() {
    state = const SessionRestoreFailed(
      ApiException(code: ApiErrorCode.unknown),
    );
  }

  /// After a sign-in code was verified.
  Future<void> start(
    Session session, {
    RegistrationRole? registrationRole,
  }) async {
    final tokenStore = ref.read(tokenStoreProvider);
    await tokenStore.write(
      StoredToken(value: session.token, expiresAt: session.expiresAt),
    );
    final pendingRole = session.isNewUser
        ? registrationRole ?? RegistrationRole.customer
        : null;
    if (pendingRole == null) {
      await tokenStore.clearRegistrationIntent();
    } else {
      await tokenStore.writeRegistrationIntent(pendingRole.storageValue);
    }
    state = SignedIn(session.user, registrationRole: pendingRole);
  }

  /// After the profile changed.
  void updateUser(User user) {
    final current = state;
    if (current is SignedIn) {
      state = SignedIn(user, registrationRole: current.registrationRole);
    }
  }

  /// Clears the saved onboarding intent only after the backend step succeeds.
  Future<void> finishRegistration({User? user}) async {
    final tokenStore = ref.read(tokenStoreProvider);
    await tokenStore.clearRegistrationIntent();
    final current = state;
    if (current is SignedIn) {
      state = SignedIn(user ?? current.user);
    }
  }

  /// The user chose to sign out. The server is told, but signing out on
  /// this device never waits for or depends on the answer.
  Future<void> signOut() async {
    // While the token is still valid, for example to stop pushes here.
    await _runSessionEndTasks(accountClosed: false);
    final requestPrepared = Completer<void>();
    final logout = ref
        .read(authRepositoryProvider)
        .logout(
          onRequestPrepared: () {
            if (!requestPrepared.isCompleted) requestPrepared.complete();
          },
        );
    unawaited(_ignoreExpectedLogoutFailure(logout));
    try {
      await Future.any<void>([requestPrepared.future, logout]);
    } on ApiException {
      // Offline or already invalid: local sign-out still succeeds.
    } finally {
      await expire();
    }
  }

  /// The API closed the account (`DELETE /me`). Clears this device exactly
  /// as signing out does; the server has already ended every session, so
  /// it is not asked to log out.
  Future<void> endClosedAccount() async {
    await _runSessionEndTasks(accountClosed: true);
    await expire();
  }

  Future<void> _runSessionEndTasks({required bool accountClosed}) async {
    for (final task in [...ref.read(beforeSignOutProvider)]) {
      try {
        await task(accountClosed: accountClosed);
      } on Object {
        // Best-effort: nothing stops the session from ending.
      }
    }
  }

  Future<void> _ignoreExpectedLogoutFailure(Future<void> logout) async {
    try {
      await logout;
    } on ApiException {
      // Remote revocation is best-effort once the local session is cleared.
    }
  }

  /// The token is gone or no longer accepted.
  Future<void> expire() async {
    await ref.read(tokenStoreProvider).clear();
    state = const SignedOut();
    // Copies of identity documents the picker left in the app's cache.
    unawaited(ref.read(filePickerServiceProvider).clearTemporaryFiles());
  }
}
