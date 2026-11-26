import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tada/fun/fun_settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<FunSettings> loaded(ProviderContainer container) async {
    container.read(funSettingsProvider);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    return container.read(funSettingsProvider);
  }

  test('defaults: sound and haptics on, calm follows the platform', () async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(await loaded(container), const FunSettings());
    expect(const FunSettings().calm, isNull);
  });

  test('changes are saved and come back', () async {
    SharedPreferences.setMockInitialValues({});
    final first = ProviderContainer();
    await loaded(first);
    final notifier = first.read(funSettingsProvider.notifier);
    await notifier.setSound(false);
    await notifier.setHaptics(false);
    await notifier.setCalm(true);
    expect(
      first.read(funSettingsProvider),
      const FunSettings(sound: false, haptics: false, calm: true),
    );
    first.dispose();

    final second = ProviderContainer();
    addTearDown(second.dispose);
    expect(
      await loaded(second),
      const FunSettings(sound: false, haptics: false, calm: true),
    );

    await second.read(funSettingsProvider.notifier).setCalm(null);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('fun.calm'), isFalse);
    expect(second.read(funSettingsProvider).calm, isNull);
  });

  test('a change made before the saved values arrive wins', () async {
    SharedPreferences.setMockInitialValues({'fun.sound': true});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(funSettingsProvider);
    await container.read(funSettingsProvider.notifier).setSound(false);
    expect((await loaded(container)).sound, isFalse);
  });

  testWidgets(
    'calmIn: the user\'s choice, else the platform\'s reduce motion',
    (tester) async {
      late BuildContext context;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Builder(
            builder: (c) {
              context = c;
              return const SizedBox();
            },
          ),
        ),
      );
      expect(const FunSettings().calmIn(context), isTrue);
      expect(const FunSettings(calm: false).calmIn(context), isFalse);
      expect(const FunSettings(calm: true).calmIn(context), isTrue);
    },
  );
}
