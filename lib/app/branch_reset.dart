import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Tabs whose history ended in a finished flow and must open on their
/// first screen next time, by branch index in the shell.
///
/// Going from booking review to the new booking leaves the Explore tab's
/// own history (facility, vehicle, time, review) alive in the background,
/// and go_router has no way to clear a branch it is not showing. Marking
/// the branch here makes the shell open it at its root on the next visit,
/// so Explore never shows the finished booking form again.
final staleBranchesProvider = StateProvider<Set<int>>((ref) => const {});

/// The Explore tab's index in the customer shell.
const int exploreBranch = 0;
