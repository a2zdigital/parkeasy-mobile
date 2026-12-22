import 'package:app/app/branch_reset.dart';
import 'package:app/core/platform/app_exit.dart';
import 'package:app/core/providers.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/brand_chrome.dart';
import 'package:app/features/booking/state/bookings_notifier.dart';
import 'package:app/features/gate/state/gate_lists.dart';
import 'package:app/features/notifications/state/notifications_notifier.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// One destination of a [TabShell].
class TabItem {
  const TabItem({required this.icon, required this.label, this.badge});

  final IconData icon;
  final String label;

  /// A count shown on the icon; null or zero shows nothing.
  final int? badge;
}

/// The frame of an area of the app: a bottom bar whose destinations each
/// keep their own history.
///
/// System back on the first screen of a tab: from any tab but the first
/// it goes to the first (Home); there, the first press says "Press back
/// again to exit" and a second within [exitWindow] leaves the app. Pages
/// inside a tab, sheets and dialogs close first, as go_router pops them
/// before this page; iOS swipe-back inside a tab is untouched.
class TabShell extends ConsumerStatefulWidget {
  const TabShell({
    required this.navigationShell,
    required this.items,
    this.onSelected,
    super.key,
  });

  final StatefulNavigationShell navigationShell;
  final List<TabItem> items;

  /// Called when a destination is chosen (including the current one). The
  /// tabs stay alive in the background, so a tab whose data can change
  /// elsewhere reloads here.
  final void Function(int index)? onSelected;

  static const Duration exitWindow = Duration(seconds: 2);

  @override
  ConsumerState<TabShell> createState() => _TabShellState();
}

class _TabShellState extends ConsumerState<TabShell> {
  DateTime? _lastBack;

  /// Opens tab [index]: at its first screen when it is the current one or
  /// its history ended in a finished flow.
  void _goBranch(int index) {
    final shell = widget.navigationShell;
    final stale = ref.read(staleBranchesProvider);
    final reset = index == shell.currentIndex || stale.contains(index);
    if (stale.contains(index)) {
      ref.read(staleBranchesProvider.notifier).state = {...stale}
        ..remove(index);
    }
    shell.goBranch(index, initialLocation: reset);
  }

  void _onBack() {
    if (widget.navigationShell.currentIndex != 0) {
      _lastBack = null;
      _goBranch(0);
      return;
    }
    final now = ref.read(clockProvider)();
    final last = _lastBack;
    if (last != null && now.difference(last) <= TabShell.exitWindow) {
      _lastBack = null;
      ref.read(appExitProvider)();
      return;
    }
    _lastBack = now;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(context.l10n.pressBackAgainToExit),
          duration: TabShell.exitWindow,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = context.text;
    final navigationShell = widget.navigationShell;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        body: navigationShell,
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: colors.border)),
          ),
          child: NavigationBarTheme(
            data: NavigationBarThemeData(
              backgroundColor: colors.surface,
              surfaceTintColor: colors.surface,
              indicatorColor: colors.primaryContainer,
              height: AppSize.tabBarHeight,
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              indicatorShape: const StadiumBorder(),
              labelTextStyle: WidgetStateProperty.resolveWith(
                (states) => text.label.copyWith(
                  color: states.contains(WidgetState.selected)
                      ? colors.primary
                      : colors.textSecondary,
                ),
              ),
              iconTheme: WidgetStateProperty.resolveWith(
                (states) => IconThemeData(
                  color: states.contains(WidgetState.selected)
                      ? colors.primary
                      : colors.textSecondary,
                ),
              ),
            ),
            child: NavigationBar(
              selectedIndex: navigationShell.currentIndex,
              // Pressing the current tab returns to its first screen.
              onDestinationSelected: (index) {
                widget.onSelected?.call(index);
                _goBranch(index);
              },
              destinations: [
                for (final item in widget.items)
                  NavigationDestination(
                    icon: Badge(
                      isLabelVisible: (item.badge ?? 0) > 0,
                      backgroundColor: colors.danger.solid,
                      textColor: colors.onPrimary,
                      label: Text('${item.badge}'),
                      child: Icon(item.icon),
                    ),
                    label: item.label,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The customer area.
class CustomerShell extends ConsumerWidget {
  const CustomerShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final unread = ref.watch(unreadCountProvider).valueOrNull ?? 0;

    return BrandChrome(
      child: TabShell(
        navigationShell: navigationShell,
        // Bookings change at the gate (check-in, check-out) on another phone:
        // read them again whenever the tab is opened.
        onSelected: (index) {
          if (index == 1) ref.invalidate(bookingsProvider);
        },
        items: [
          TabItem(icon: Icons.explore_outlined, label: l10n.tabExplore),
          TabItem(icon: Icons.event_note_outlined, label: l10n.tabBookings),
          TabItem(
            icon: Icons.notifications_outlined,
            label: l10n.tabActivity,
            badge: unread,
          ),
          TabItem(icon: Icons.person_outline, label: l10n.tabProfile),
        ],
      ),
    );
  }
}

/// The owner area: its own destinations, never squeezed into the
/// customer's tabs.
class OwnerShell extends StatelessWidget {
  const OwnerShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return BrandChrome(
      child: TabShell(
        navigationShell: navigationShell,
        items: [
          TabItem(
            icon: Icons.event_note_outlined,
            label: l10n.ownerTabBookings,
          ),
          TabItem(
            icon: Icons.local_parking_outlined,
            label: l10n.ownerTabFacilities,
          ),
          TabItem(
            icon: Icons.account_balance_wallet_outlined,
            label: l10n.ownerTabEarnings,
          ),
          TabItem(icon: Icons.notifications_outlined, label: l10n.tabActivity),
          TabItem(icon: Icons.person_outline, label: l10n.tabProfile),
        ],
      ),
    );
  }
}

/// Gate mode, for gate attendants: the gate itself, the vehicles inside,
/// the bookings arriving, and a short profile. Its own destinations, never
/// squeezed into the customer's or the owner's tabs.
class AttendantShell extends ConsumerWidget {
  const AttendantShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;

    return BrandChrome(
      child: TabShell(
        navigationShell: navigationShell,
        // Cars come and go all the time: read the lists again on opening.
        onSelected: (index) {
          if (index == 1) ref.invalidate(insideListProvider);
          if (index == 2) ref.invalidate(arrivingListProvider);
        },
        items: [
          TabItem(icon: Icons.qr_code_scanner, label: l10n.attendantTabGate),
          TabItem(
            icon: Icons.local_parking_outlined,
            label: l10n.attendantTabInside,
          ),
          TabItem(icon: Icons.schedule, label: l10n.attendantTabArriving),
          TabItem(icon: Icons.person_outline, label: l10n.tabProfile),
        ],
      ),
    );
  }
}
