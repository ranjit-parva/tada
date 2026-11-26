import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tada/app.dart';

void main() {
  testWidgets('shows the placeholder home', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: TadaApp()));

    expect(find.text('Tada'), findsOneWidget);
    expect(find.textContaining('Coming soon'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
  });

  testWidgets('builds in dark mode too', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    await tester.pumpWidget(const ProviderScope(child: TadaApp()));

    expect(find.text('Tada'), findsOneWidget);
    expect(
      Theme.of(tester.element(find.text('Tada'))).brightness,
      Brightness.dark,
    );
  });
}
