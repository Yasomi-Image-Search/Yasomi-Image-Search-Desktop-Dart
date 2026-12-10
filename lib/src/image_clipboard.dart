import 'package:flutter/services.dart';

import 'engine.dart';
import 'media.dart';

const imageClipboardChannel = MethodChannel('yasomi/image_clipboard');

// Match the pinned engine's conservative download policy; unknown rights fail closed.
bool permittedImageCopy(Json media) {
  if (!permittedLibraryMedia(media) ||
      media['download_allowed'] != true ||
      !const {
        'openverse',
        'wikimedia',
        'artic',
        'met',
      }.contains(media['provider']) ||
      media['original_url'] is! String ||
      (media['original_url'] as String).length > 4096 ||
      publicHttps(media['original_url'] as String) == null ||
      media['license'] is! String) {
    return false;
  }
  final license = (media['license'] as String).trim().toLowerCase();
  return const {
        'cc0',
        'cc0-1.0',
        'pd',
        'pdm',
        'public domain',
        'by',
        'by-sa',
        'by-nc',
        'by-nc-sa',
        'by-nd',
        'by-nc-nd',
      }.contains(license) ||
      RegExp(
        r'^(cc by |cc by-sa |cc by-nc |cc by-nc-sa |cc by-nd |cc by-nc-nd |gfdl )(1\.0|1\.1|1\.2|1\.3|2\.0|2\.1|2\.5|3\.0|4\.0)$',
      ).hasMatch(license);
}

/// Clipboard publication follows decoding and the caller's final generation check.
Future<bool> copyPermittedImage(
  Engine engine,
  Json media, {
  required String requestId,
  required bool Function() isCurrent,
}) async {
  if (!permittedImageCopy(media)) {
    throw StateError('Image copying is not permitted');
  }
  final provider = media['provider'] as String;
  final url = media['original_url'] as String;
  final text =
      '${media['title']}\n${media['author'] ?? 'Unknown creator'}\n'
      '${media['license']}\n${media['attribution'] ?? ''}\n${media['source_url']}';
  if (text.length > 8192 || text.contains('\u0000')) {
    throw StateError('Image attribution exceeds clipboard limits');
  }
  if (!isCurrent()) return false;
  final bytes = await engine.mediaBytes(
    url,
    provider: provider,
    requestId: requestId,
  );
  if (!isCurrent()) return false;
  final (width, height, rgba) = await clipboardPixels(bytes);
  if (!isCurrent()) return false;
  await imageClipboardChannel.invokeMethod<void>('writeImage', {
    'width': width,
    'height': height,
    'rgba': rgba,
    'text': text,
  });
  return true;
}
