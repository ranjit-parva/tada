import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:tada/app.dart';
import 'package:tada/data/data.dart';
import 'package:tada/fun/celebrations.dart';
import 'package:tada/state/providers.dart';

/// Thursday 26 November 2026, 10:30.
DateTime get testNow => DateTime(2026, 11, 26, 10, 30);

/// Records what the screens asked the celebration engine for.
class RecordingCelebrations extends Celebrations {
  final List<String> calls = [];

  /// The list emoji passed with each completion, for look B's fountain.
  final List<String> emojis = [];

  @override
  void taskCompletedWithEmoji(
    BuildContext context, {
    required Offset origin,
    required Color color,
    required String emoji,
    required int doneToday,
    required int streakDays,
  }) {
    emojis.add(emoji);
    super.taskCompletedWithEmoji(
      context,
      origin: origin,
      color: color,
      emoji: emoji,
      doneToday: doneToday,
      streakDays: streakDays,
    );
  }

  @override
  String? get lastMessage => 'Nice.';

  @override
  void taskCompleted(
    BuildContext context, {
    required Offset origin,
    required Color color,
    required int doneToday,
    required int streakDays,
  }) => calls.add('completed $doneToday $streakDays');

  @override
  void taskUncompleted(BuildContext context, {required Offset origin}) =>
      calls.add('uncompleted');

  @override
  void listCleared(
    BuildContext context, {
    required String listName,
    required Color color,
  }) => calls.add('cleared $listName');
}

/// The app at phone size (412 x 915) on a fake clock, with the starter lists unless a
/// [repository] is given, and a [RecordingCelebrations].
class Harness {
  Harness(this.tester, {TadaRepository? repository})
    : clock = FakeClock(testNow),
      celebrations = RecordingCelebrations() {
    this.repository = repository ?? TadaRepository.inMemory(clock: clock);
  }

  final WidgetTester tester;
  final FakeClock clock;
  final RecordingCelebrations celebrations;
  late final TadaRepository repository;

  Future<void> pump({Brightness brightness = Brightness.light}) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.platformBrightnessTestValue = brightness;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(clock),
          repositoryProvider.overrideWithValue(repository),
          celebrationsProvider.overrideWithValue(celebrations),
        ],
        child: const TadaApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  TadaData get data => repository.data;

  /// The first list (✨ My Tasks in the starter data).
  TaskList get firstList => data.lists.first;

  /// Lets holds, snackbars and animations run out.
  Future<void> settle([Duration time = const Duration(seconds: 5)]) async {
    await tester.pump(time);
    await tester.pumpAndSettle();
  }
}
