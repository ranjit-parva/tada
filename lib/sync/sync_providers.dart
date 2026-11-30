import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'sync_controller.dart';

/// The app's [SyncController], or null in a build without sync (and in tests): then the
/// menu has no "Sync with Google" and nothing on screen mentions sync. `startTada`
/// overrides it.
final syncControllerProvider = Provider<SyncController?>((ref) => null);

/// Sync's state: phase, account, health and the last problem.
final syncStateProvider = NotifierProvider<SyncStateNotifier, SyncState>(
  SyncStateNotifier.new,
);

/// Follows [SyncController.state].
class SyncStateNotifier extends Notifier<SyncState> {
  @override
  SyncState build() {
    final controller = ref.watch(syncControllerProvider);
    if (controller == null) return SyncState.unavailable;
    void update() => state = controller.state.value;
    controller.state.addListener(update);
    ref.onDispose(() => controller.state.removeListener(update));
    return controller.state.value;
  }
}
