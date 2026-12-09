import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yasomi_desktop/src/app.dart';
import 'package:yasomi_desktop/src/engine.dart';
import 'package:yasomi_desktop/src/image_clipboard.dart';
import 'package:yasomi_desktop/src/media.dart';

class ClipboardEngine extends Engine {
  ClipboardEngine(this.bytes, {this.hold = false});
  final Uint8List bytes;
  final bool hold;
  final pending = <String, Completer<Uint8List>>{};
  final cancelled = <String>[];
  int requests = 0;
  String? url;
  @override
  Future<List<Json>> providers() async => [];
  @override
  Future<Json> search(
    String query,
    String provider,
    int page, {
    bool safeOnly = true,
    List<String> excludedTags = const [],
    String? requestId,
  }) async => {};
  @override
  Future<Uint8List> mediaBytes(
    String url, {
    String provider = 'openverse',
    String? requestId,
  }) async {
    requests++;
    this.url = url;
    if (hold) {
      return pending
          .putIfAbsent(requestId ?? url, () => Completer<Uint8List>())
          .future;
    }
    return bytes;
  }

  @override
  Future<void> cancelMedia(String requestId) async {
    cancelled.add(requestId);
  }
}

Json clipboardMedia() => {
  'provider': 'met',
  'id': 'copy',
  'title': 'Museum image',
  'author': 'Reported artist',
  'license': 'CC0-1.0',
  'attribution': 'Museum source credit',
  'source_url': 'https://www.metmuseum.org/art/collection/search/100',
  'original_url': 'https://images.example.org/selected.png',
  'download_allowed': true,
};
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'clipboard policy rejects unknown rights, denied and unsupported providers',
    () {
      final media = clipboardMedia();
      expect(permittedImageCopy(media), isTrue);
      for (final license in [
        'CC BY 4.0',
        'CC BY-SA 3.0',
        'public domain',
        'by-nc',
      ]) {
        expect(permittedImageCopy({...media, 'license': license}), isTrue);
      }
      for (final patch in [
        {'license': 'All rights reserved'},
        {'license': 'cc by 4.0, maybe'},
        {'license': null},
        {'download_allowed': false},
        {'provider': 'nasa'},
        {'provider': 'giphy'},
        {'original_url': 'https://127.0.0.1/private'},
      ]) {
        expect(permittedImageCopy({...media, ...patch}), isFalse);
      }
    },
  );
  test(
    'bounded original pixels and credits reach the native clipboard',
    () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawRect(
        const ui.Rect.fromLTWH(0, 0, 1, 1),
        ui.Paint()..color = const ui.Color(0xffff0000),
      );
      final picture = recorder.endRecording();
      final image = await picture.toImage(1, 1);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      final pixel = png!.buffer.asUint8List();
      image.dispose();
      picture.dispose();
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(imageClipboardChannel, (call) async {
        calls.add(call);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(imageClipboardChannel, null),
      );
      final engine = ClipboardEngine(pixel);
      expect(
        await copyPermittedImage(
          engine,
          clipboardMedia(),
          requestId: 'copy-test',
          isCurrent: () => true,
        ),
        isTrue,
      );
      expect(engine.url, 'https://images.example.org/selected.png');
      expect(calls.single.method, 'writeImage');
      final args = calls.single.arguments as Map;
      expect(args['width'], 1);
      expect(args['height'], 1);
      expect((args['rgba'] as Uint8List).length, 4);
      expect(args['text'], contains('Museum source credit'));
      expect(args['text'], contains('Reported artist'));
      expect(
        args['text'],
        contains('https://www.metmuseum.org/art/collection/search/100'),
      );
      var checks = 0;
      expect(
        await copyPermittedImage(
          engine,
          clipboardMedia(),
          requestId: 'stale-copy',
          isCurrent: () => ++checks < 3,
        ),
        isFalse,
      );
      expect(calls.length, 1);
      await expectLater(
        copyPermittedImage(
          engine,
          {...clipboardMedia(), 'download_allowed': false},
          requestId: 'denied',
          isCurrent: () => true,
        ),
        throwsStateError,
      );
      expect(engine.requests, 2);
      await expectLater(
        copyPermittedImage(
          ClipboardEngine(Uint8List.fromList([1, 2, 3])),
          clipboardMedia(),
          requestId: 'bad-image',
          isCurrent: () => true,
        ),
        throwsA(anything),
      );
      expect(calls.length, 1);
      await expectLater(
        clipboardPixels(Uint8List(12 * 1024 * 1024 + 1)),
        throwsStateError,
      );
      final wideRecorder = ui.PictureRecorder();
      ui.Canvas(wideRecorder)
          .drawColor(const ui.Color(0xffff0000), ui.BlendMode.src);
      final widePicture = wideRecorder.endRecording();
      final wideImage = await widePicture.toImage(4097, 1);
      final widePng = await wideImage.toByteData(
        format: ui.ImageByteFormat.png,
      );
      wideImage.dispose();
      widePicture.dispose();
      await expectLater(
        clipboardPixels(widePng!.buffer.asUint8List()),
        throwsStateError,
      );
    },
  );
  testWidgets(
    'post navigation and disposal cancel pending clipboard publication',
    (tester) async {
      final engine = ClipboardEngine(Uint8List(0), hold: true);
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        imageClipboardChannel,
        (call) async {
          calls.add(call);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          imageClipboardChannel,
          null,
        ),
      );
      final item = {
        ...clipboardMedia(),
        'metadata': {
          'additional_images': ['https://images.example.org/second.png'],
        },
      };
      await tester.pumpWidget(
        ProviderScope(
          overrides: [engineProvider.overrideWithValue(engine)],
          child: MaterialApp(home: MediaViewer(item: item)),
        ),
      );
      await tester.pump();
      await tester.ensureVisible(find.text('Copy image'));
      await tester.tap(find.text('Copy image'));
      await tester.pump();
      final firstJob = engine.pending.keys.singleWhere(
        (key) => key.startsWith('clipboard-'),
      );
      await tester.tap(find.byKey(const ValueKey('next-post-image')));
      await tester.pump();
      expect(engine.cancelled, contains(firstJob));
      engine.pending[firstJob]!.complete(Uint8List.fromList([1, 2, 3]));
      await tester.pump();
      expect(calls, isEmpty);
      await tester.ensureVisible(find.text('Copy image'));
      await tester.tap(find.text('Copy image'));
      await tester.pump();
      final secondJob = engine.pending.keys.singleWhere(
        (key) => key.startsWith('clipboard-') && key != firstJob,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(engine.cancelled, contains(secondJob));
      engine.pending[secondJob]!.complete(Uint8List.fromList([1, 2, 3]));
      await tester.pump();
      expect(calls, isEmpty);
      expect(tester.takeException(), isNull);
    },
    skip: !Platform.isWindows && !Platform.isLinux,
  );
}
