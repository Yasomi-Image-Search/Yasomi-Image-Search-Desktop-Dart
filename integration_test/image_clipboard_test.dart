import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:yasomi_desktop/src/engine.dart';
import 'package:yasomi_desktop/src/image_clipboard.dart';

class ClipboardFixtureEngine extends Engine {
  ClipboardFixtureEngine(this.bytes);
  final Uint8List bytes;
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
  }) async => bytes;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'actual image and attribution survive independent OS clipboard reader',
    (tester) async {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawRect(
        const ui.Rect.fromLTWH(0, 0, 1, 1),
        ui.Paint()..color = const ui.Color(0xffff0000),
      );
      canvas.drawRect(
        const ui.Rect.fromLTWH(1, 0, 1, 1),
        ui.Paint()..color = const ui.Color(0xff0000ff),
      );
      final picture = recorder.endRecording();
      final image = await picture.toImage(2, 1);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      picture.dispose();
      final media = <String, dynamic>{
        'provider': 'artic',
        'id': 'fixture',
        'title': 'Clipboard CI fixture',
        'author': 'Yasomi test artist',
        'license': 'CC0',
        'attribution': 'Owned generated red and blue pixels',
        'source_url': 'https://www.artic.edu/artworks/1',
        'original_url': 'https://images.example.org/fixture.png',
        'download_allowed': true,
      };
      expect(
        await copyPermittedImage(
          ClipboardFixtureEngine(png!.buffer.asUint8List()),
          media,
          requestId: 'native-copy',
          isCurrent: () => true,
        ),
        isTrue,
      );
      // Rejected payloads must not erase the existing clipboard selection.
      for (final patch in [
        {'width': 4097},
        {'width': -1},
        {'height': 4097},
        {'width': 4096, 'height': 4096},
        {'rgba': Uint8List(3)},
        {'text': ''},
        {'width': '2'},
      ]) {
        await expectLater(
          imageClipboardChannel.invokeMethod<void>('writeImage', {
            'width': 2,
            'height': 1,
            'rgba': Uint8List(8),
            'text': 'Valid credit',
            ...patch,
          }),
          throwsA(isA<PlatformException>()),
        );
      }
      final result = await tester.runAsync(
        () => Platform.isWindows
            ? Process.run('powershell.exe', [
                '-NoProfile',
                '-STA',
                '-WindowStyle',
                'Hidden',
                '-Command',
                r'''
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$image = [System.Windows.Forms.Clipboard]::GetImage()
if ($null -eq $image) { throw 'No clipboard image' }
try {
  $bitmap = [System.Drawing.Bitmap]::new($image)
  try {
    $first = $bitmap.GetPixel(0, 0)
    $second = $bitmap.GetPixel(1, 0)
    @{width=$bitmap.Width; height=$bitmap.Height; first=@($first.R,$first.G,$first.B); second=@($second.R,$second.G,$second.B); text=[System.Windows.Forms.Clipboard]::GetText()} | ConvertTo-Json -Compress
  } finally { $bitmap.Dispose() }
} finally { $image.Dispose() }
''',
              ])
            : Process.run('/usr/bin/python3', [
                '-c',
                '''
import gi, json
gi.require_version('Gtk', '3.0')
from gi.repository import Gtk, Gdk
clipboard = Gtk.Clipboard.get(Gdk.SELECTION_CLIPBOARD)
image = clipboard.wait_for_image()
if image is None:
    raise RuntimeError('No clipboard image')
pixels = image.get_pixels()
channels = image.get_n_channels()
print(json.dumps(dict(width=image.get_width(), height=image.get_height(), first=list(pixels[:3]), second=list(pixels[channels:channels+3]), text=clipboard.wait_for_text())))
''',
              ]),
      );
      expect(result!.exitCode, 0, reason: result.stderr.toString());
      final actual = jsonDecode(result.stdout.toString()) as Map;
      expect(actual['width'], 2);
      expect(actual['height'], 1);
      expect(actual['first'], [255, 0, 0]);
      expect(actual['second'], [0, 0, 255]);
      expect(actual['text'], contains('Yasomi test artist'));
      expect(actual['text'], contains('Owned generated red and blue pixels'));
      expect(actual['text'], contains('https://www.artic.edu/artworks/1'));
    },
    skip: !Platform.isWindows && !Platform.isLinux,
  );
}
