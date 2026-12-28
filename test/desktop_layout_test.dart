import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yasomi_desktop/src/app.dart';
import 'package:yasomi_desktop/src/engine.dart';

import 'library_snapshot_test.dart' as fixture;
import 'widget_test.dart' show FakeEngine;

// Overflow is reported as an exception, so every resize also checks for it.
void main() {
  Future<void> resize(WidgetTester tester, Size size) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpAndSettle();
  }

  testWidgets('the rail shows labels from 1100 px and tooltips below', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await resize(tester, const Size(1100, 700));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [engineProvider.overrideWithValue(FakeEngine())],
        child: const YasomiApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Collections'), findsOneWidget);
    for (final size in const [Size(1099, 700), Size(700, 360)]) {
      await resize(tester, size);
      expect(find.text('Collections'), findsNothing);
      expect(find.byTooltip('Collections'), findsOneWidget);
    }
    await tester.tap(find.byTooltip('Collections'));
    await tester.pumpAndSettle();
    expect(find.text('Your collections'), findsOneWidget);
  });

  testWidgets('viewer details sit beside the picture from 900 px', (
    tester,
  ) async {
    await resize(tester, const Size(900, 600));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [engineProvider.overrideWithValue(FakeEngine())],
        child: MaterialApp(home: MediaViewer(item: fixture.media('layout'))),
      ),
    );
    await tester.pumpAndSettle();
    final action = find.text('Original source');
    expect(tester.getTopLeft(action).dx, greaterThan(560));
    await resize(tester, const Size(899, 600));
    expect(tester.getTopLeft(action).dx, lessThan(560));
    expect(tester.getTopLeft(action).dy, greaterThan(300));
  });
}
