import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:yasomi_desktop/src/app.dart';
import 'package:yasomi_desktop/src/engine.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Openverse moon native bridge and thumbnail workload', (
    tester,
  ) async {
    final initialize = Stopwatch()..start();
    await NativeEngine.initialize();
    initialize.stop();
    final engine = NativeEngine();
    final search = Stopwatch()..start();
    final response = await engine.search('moon', 'openverse', 1);
    search.stop();
    expect(response['errors'], isEmpty);
    final results = (response['results'] as List).cast<Json>();
    expect(results, isNotEmpty);
    final first = results.firstWhere(
      (m) => publicHttps(m['preview_url'] as String?) != null,
    );
    final thumbnail = Stopwatch()..start();
    final bytes = await engine.mediaBytes(first['preview_url'] as String);
    thumbnail.stop();
    expect(bytes, isNotEmpty);
    // Print measurements from the actual Rust bridge and provider, not fixtures.
    // ignore: avoid_print
    print(
      'YASOMI_PERFORMANCE ${jsonEncode({'client': 'flutter-desktop', 'workload': 'Openverse moon page1 safeOnly=true', 'engine_initialize_ms': initialize.elapsedMilliseconds, 'provider_response_ms': search.elapsedMilliseconds, 'first_thumbnail_ms': thumbnail.elapsedMilliseconds, 'query_to_first_thumbnail_ms': search.elapsedMilliseconds + thumbnail.elapsedMilliseconds, 'results': results.length, 'thumbnail_bytes': bytes.length})}',
    );
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: MediaGrid(items: results, favorite: (_) {}, saved: const {}),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(find.text(first['title'] as String), findsWidgets);
  }, skip: !const bool.fromEnvironment('YASOMI_LIVE_TESTS'));
}
