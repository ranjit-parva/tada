import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'ui/harness.dart';

void main() {
  testWidgets('opens on the first list with its starter tasks', (tester) async {
    final app = Harness(tester);
    await app.pump();

    expect(find.byKey(const ValueKey('header-title')), findsOneWidget);
    expect(find.text('My Tasks'), findsOneWidget);
    expect(find.text('Tap the circle to finish me 🎉'), findsOneWidget);
    expect(find.byKey(const ValueKey('quick-add')), findsOneWidget);
  });

  testWidgets('builds in dark mode too', (tester) async {
    final app = Harness(tester);
    await app.pump(brightness: Brightness.dark);

    final title = find.byKey(const ValueKey('header-title'));
    expect(title, findsOneWidget);
    expect(Theme.of(tester.element(title)).brightness, Brightness.dark);
  });
}
