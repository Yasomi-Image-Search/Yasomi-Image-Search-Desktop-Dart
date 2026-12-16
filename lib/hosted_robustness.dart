// Hosted release proof entrypoint. Normal application startup never imports this.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'src/accounts.dart';
import 'src/credentials.dart';
import 'src/app.dart';
import 'src/engine.dart';
import 'src/media.dart';
import 'src/result_window.dart';

void require(bool condition, String message) {
  if (!condition) throw StateError(message);
}

Future<void> until(bool Function() ready, String description) async {
  final deadline = DateTime.now().add(const Duration(seconds: 30));
  while (!ready()) {
    if (DateTime.now().isAfter(deadline)) {
      throw TimeoutException(description);
    }
    await Future<void>.delayed(const Duration(milliseconds: 25));
  }
}

Iterable<Element> elements(Element root) sync* {
  yield root;
  final children = <Element>[];
  root.visitChildren(children.add);
  for (final child in children) {
    yield* elements(child);
  }
}

dynamic stateNamed(GlobalKey key, String name) =>
    elements(key.currentContext! as Element)
        .whereType<StatefulElement>()
        .firstWhere((element) => element.state.runtimeType.toString() == name)
        .state;

Future<void> capture(GlobalKey key, Directory root, String name) async {
  await Future<void>.delayed(const Duration(milliseconds: 350));
  await WidgetsBinding.instance.endOfFrame;
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: 1);
  try {
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('${root.path}/$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
  } finally {
    image.dispose();
  }
}

class FixtureMediaEngine extends NativeEngine {
  FixtureMediaEngine(this.bytes);
  final Uint8List bytes;
  int fetched = 0;
  int cancelled = 0;
  @override
  Future<Uint8List> mediaBytes(
    String url, {
    String provider = 'openverse',
    String? requestId,
  }) async {
    fetched++;
    await Future<void>.delayed(const Duration(milliseconds: 12));
    return bytes;
  }

  @override
  Future<void> cancelMedia(String requestId) async {
    cancelled++;
  }
}

Future<void> main(List<String> arguments) async {
  // Refuse ordinary desktop execution or accidental access to user preferences.
  require(
    Platform.isLinux &&
        Platform.environment['GITHUB_ACTIONS'] == 'true' &&
        arguments.contains('--hosted-proof'),
    'Hosted Linux proof only',
  );
  final output = Platform.environment['YASOMI_PROOF_OUTPUT'];
  final fixture = Platform.environment['YASOMI_PROOF_FIXTURE'];
  require(output != null && fixture != null, 'Explicit proof paths required');
  for (final variable in [
    'XDG_CONFIG_HOME',
    'XDG_DATA_HOME',
    'XDG_CACHE_HOME',
  ]) {
    final path = Platform.environment[variable];
    require(
      path != null &&
          path.startsWith('${Platform.environment['RUNNER_TEMP']}/'),
      'Isolated runner XDG directory required',
    );
  }
  final root = Directory(output!);
  require(!await root.exists(), 'Proof output must be exclusively created');
  await root.create();
  final report = <String, dynamic>{
    'schema_version': 3,
    'workload_id': 'yasomi-flutter-animated-scroll-v3',
    'scope': 'Linux release; native preferences and offline search; synthetic GIF transport and real grid/codec',
    'source_sha': Platform.environment['GITHUB_SHA'],
    'renderer_requested': Platform.environment['LIBGL_ALWAYS_SOFTWARE'] == '1'
        ? 'software Mesa'
        : 'default',
    'gpu_usage': null,
    'gpu_usage_reason': 'Not measured on hosted virtual display',
  };
  Timer? watchdog;
  var success = false;
  try {
    watchdog = Timer(const Duration(minutes: 6), () {
      stderr.writeln('Hosted proof watchdog expired');
      exit(2);
    });
    final cgroup = (await File(
      '/proc/self/cgroup',
    ).readAsLines()).singleWhere((line) => line.startsWith('0::')).substring(3);
    final memoryMax = int.parse(
      await File('/sys/fs/cgroup$cgroup/memory.max').readAsString(),
    );
    final swapMax = int.parse(
      await File('/sys/fs/cgroup$cgroup/memory.swap.max').readAsString(),
    );
    require(
      memoryMax == 512 * 1024 * 1024 && swapMax == 0,
      'Actual cgroup limits',
    );
    report['memory_max_bytes'] = memoryMax;
    report['swap_max_bytes'] = swapMax;
    WidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setPrefix(
      'yasomi_hosted_proof_${DateTime.now().microsecondsSinceEpoch}.',
    );
    await NativeEngine.initialize();
    final native = NativeEngine();
    final preferences = await SharedPreferences.getInstance();
    final favorite = <String, dynamic>{
      'id': 'hosted-preservation',
      'provider': 'artic',
      'title': 'Owned metadata fixture',
      'source_url': 'https://www.artic.edu/artworks/1',
      'download_allowed': false,
    };
    final saved = jsonEncode(favorite);
    const corrupt = '{deliberately malformed collection metadata';
    require(
      await preferences.setStringList('favorites', [saved]),
      'Fixture favorite write',
    );
    require(
      await preferences.setString('collections', corrupt),
      'Fixture corrupt write',
    );
    require(
      await preferences.setBool('privateSearch', true),
      'Fixture privacy write',
    );
    final app = GlobalKey();
    final boundary = GlobalKey();
    runApp(
      RepaintBoundary(
        key: boundary,
        child: ProviderScope(child: YasomiApp(key: app)),
      ),
    );
    await until(
      () =>
          app.currentState != null &&
          (app.currentState as dynamic).storageError != null,
      'Corrupt storage must fail closed',
    );
    final dynamic state = app.currentState;
    require(
      state.prefs == null,
      'Malformed metadata must not enable storage writes',
    );
    await state.save();
    await preferences.reload();
    require(
      preferences.getString('collections') == corrupt,
      'Corrupt bytes overwritten',
    );
    require(
      preferences.getStringList('favorites')!.single == saved,
      'Valid favorite overwritten',
    );
    require(
      preferences.getBool('privateSearch') == true,
      'Privacy overwritten',
    );
    await capture(boundary, root, 'corrupt-storage');
    require(
      await preferences.setString('collections', '{}'),
      'Owned fixture repair',
    );
    await state.load();
    await until(() => state.prefs != null, 'Owned storage recovery');
    require(
      state.favorites['artic:hosted-preservation']['title'] ==
          favorite['title'],
      'Recovery lost valid favorite',
    );
    require(state.privateSearch == true, 'Recovery lost private setting');
    require(await state.save() == true, 'Repaired storage must accept a save');
    require(
      state.persistenceError == null,
      'Successful save must clear warning',
    );
    report['corrupt_metadata_preserved'] = true;
    report['native_storage_recovered'] = true;
    report['recovered_storage_save_acknowledged'] = true;
    await capture(boundary, root, 'recovered-home');

    // This workflow runs in a network namespace with only loopback available.
    state.searchTimeoutSeconds = 5;
    final providers = await native.providers();
    await until(
      () => elements(app.currentContext! as Element)
          .whereType<StatefulElement>()
          .any(
            (element) => element.state.runtimeType.toString() == '_HomeState',
          ),
      'Home controller',
    );
    final dynamic home = stateNamed(app, '_HomeState');
    home.open(
      providers.where((p) => p['id'] == 'openverse').toList(),
      'Openverse',
    );
    await until(
      () => elements(app.currentContext! as Element)
          .whereType<StatefulElement>()
          .any(
            (element) =>
                element.state.runtimeType.toString() == '_SearchPageState',
          ),
      'Search controller',
    );
    final dynamic search = stateNamed(app, '_SearchPageState');
    search.query.text = 'moon';
    await search.search();
    require(
      search.loading == false &&
          search.errors['openverse'] != null &&
          search.failedPages['openverse'] == 1,
      'Offline page1 must expose independent retry',
    );
    await Future<void>.delayed(const Duration(milliseconds: 350));
    await WidgetsBinding.instance.endOfFrame;
    final retry = elements(app.currentContext! as Element)
        .map((element) => element.widget)
        .whereType<TextButton>()
        .singleWhere(
          (button) =>
              button.child is Text && (button.child as Text).data == 'Retry',
        );
    require(retry.onPressed != null, 'Rendered offline Retry must be enabled');
    final generation = search.generation as int;
    retry.onPressed!();
    await until(
      () => search.generation > generation && search.loading == false,
      'Rendered offline Retry controller completion',
    );
    report['offline_rendered_retry_enabled'] = true;
    require(
      search.loading == false &&
          search.errors['openverse'] != null &&
          search.failedPages['openverse'] == 1,
      'Offline retry must retain failed page1',
    );
    require(
      state.queryHistory.isEmpty,
      'Private offline query must not enter history',
    );
    report['offline_native_controller_retry_page'] = 1;
    await capture(boundary, root, 'offline-retry');

    final bytes = await File(fixture!).readAsBytes();
    require(
      bytes.length <= 1024 * 1024 && bytes.length > 10,
      'Bounded recorded GIF fixture',
    );
    final avatarPath = Platform.environment['YASOMI_ACCOUNT_IMAGE'];
    require(avatarPath != null, 'Explicit original avatar fixture required');
    final avatar = File(avatarPath!);
    require(await avatar.length() <= 2 * 1024 * 1024, 'Avatar fixture budget');
    report['injected_account_presentation'] = await accountScreenshots(
      root,
      await avatar.readAsBytes(),
    );
    final engine = FixtureMediaEngine(bytes);
    final gridBoundary = GlobalKey();
    var rows = <Json>[];
    for (var page = 0; page < 20; page++) {
      rows = resultWindow(
        rows,
        List<Json>.generate(100, (index) {
          final id = page * 100 + index;
          return {
            'provider': 'artic',
            'id': '$id',
            'title': 'Recorded preview $id',
            'source_url': 'https://www.artic.edu/artworks/$id',
            'preview_url': 'https://images.example.org/fixture-$id.gif',
            'width': 256,
            'height': 256,
            'media_type': 'gif',
            'format': 'gif',
            'author': 'Synthetic fixture',
            'download_allowed': false,
          };
        }),
        {'artic'},
      );
    }
    require(
      rows.length == 600,
      'Production metadata window must remain bounded',
    );
    runApp(
      ProviderScope(
        overrides: [engineProvider.overrideWithValue(engine)],
        child: MaterialApp(
          home: RepaintBoundary(
            key: gridBoundary,
            child: Scaffold(
              body: MediaGrid(
                items: rows,
                favorite: (_) {},
                saved: const {},
                animatePreviews: true,
              ),
            ),
          ),
        ),
      ),
    );
    await until(
      () =>
          gridBoundary.currentContext != null &&
          elements(gridBoundary.currentContext! as Element)
              .whereType<StatefulElement>()
              .any((element) => element.state is ScrollableState),
      'Real masonry scrollable',
    );
    final scroll = elements(gridBoundary.currentContext! as Element)
        .whereType<StatefulElement>()
        .map((element) => element.state)
        .whereType<ScrollableState>()
        .first
        .position;
    await until(
      () => scroll.hasContentDimensions && scroll.maxScrollExtent > 0,
      'Grid dimensions',
    );
    await until(
      () => elements(gridBoundary.currentContext! as Element).any(
        (element) =>
            element.widget is RawImage &&
            (element.widget as RawImage).image != null,
      ),
      'Actual recorded GIF decode',
    );
    await until(
      () => previewPlaybackBudget.active == 2,
      'Two visible recorded GIF players must start',
    );
    final visibleColors = <int>{};
    final frameWatch = Stopwatch()..start();
    while (visibleColors.length < 2 && frameWatch.elapsedMilliseconds < 2500) {
      final images = elements(gridBoundary.currentContext! as Element)
          .map((element) => element.widget)
          .whereType<RawImage>()
          .map((widget) => widget.image)
          .whereType<ui.Image>()
          .where((image) => image.width == 16 && image.height == 16)
          .map((image) => image.clone())
          .toList();
      try {
        for (final image in images) {
          final pixels = await image.toByteData();
          final rgba = pixels?.getUint32(0);
          if (rgba != null && (rgba == 0x8b5cf6ff || rgba == 0x14b8a6ff)) {
            visibleColors.add(rgba);
          }
        }
      } finally {
        for (final image in images) {
          image.dispose();
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 45));
    }
    require(
      visibleColors.length == 2,
      'Both opaque GIF frame colors must be displayed',
    );
    report['opaque_gif_colors_observed'] = visibleColors.length;
    final timings = <int>[];
    var totalTimings = 0;
    void recordTimings(List<ui.FrameTiming> batch) {
      totalTimings += batch.length;
      for (final timing in batch) {
        if (timings.length < 8192) timings.add(timing.totalSpan.inMicroseconds);
      }
    }

    WidgetsBinding.instance.addTimingsCallback(recordTimings);
    final samples = <Json>[];
    var peakVisible = 0;
    var peakDecodes = 0;
    var peakWaiting = 0;
    var peakPlayers = 0;
    var playableTicks = 0;
    final watch = Stopwatch()..start();
    for (var tick = 0; tick < 360; tick++) {
      final fraction = (tick % 40) / 39;
      final direction = (tick ~/ 40).isEven ? fraction : 1 - fraction;
      await scroll.animateTo(
        scroll.maxScrollExtent * direction,
        duration: const Duration(milliseconds: 150),
        curve: Curves.linear,
      );
      await Future<void>.delayed(const Duration(milliseconds: 350));
      final mounted = elements(gridBoundary.currentContext! as Element)
          .where((element) => element.widget is NativeMediaImage)
          .length;
      final activeDecodes = decodeBudget.active;
      final queuedDecodes = decodeBudget.waiting;
      final players = previewPlaybackBudget.active;
      peakDecodes = math.max(peakDecodes, activeDecodes);
      peakWaiting = math.max(peakWaiting, queuedDecodes);
      peakPlayers = math.max(peakPlayers, players);
      if (players > 0) playableTicks++;
      require(
        activeDecodes <= 2 && queuedDecodes <= 8 && players <= 2,
        'Actual scrolling exceeded codec/queue/playback budgets',
      );
      peakVisible = math.max(peakVisible, mounted);
      require(
        mounted <= 64,
        'Masonry retained excessive offscreen media widgets',
      );
      if (tick % 20 == 0 || tick == 359) {
        samples.add({
          'tick': tick,
          'elapsed_ms': watch.elapsedMilliseconds,
          'rss_bytes': ProcessInfo.currentRss,
          'mounted_media': mounted,
          'active_decodes': activeDecodes,
          'queued_decodes': queuedDecodes,
          'playing_previews': players,
          'fetched_previews': engine.fetched,
          'cancelled_previews': engine.cancelled,
        });
      }
      if (tick == 20) await capture(gridBoundary, root, 'browsing-warm');
    }
    WidgetsBinding.instance.removeTimingsCallback(recordTimings);
    require(
      watch.elapsedMilliseconds >= 170000,
      'Sustained browsing duration too short',
    );
    require(
      engine.fetched > 100 && engine.cancelled > 50,
      'Viewport lifecycle not exercised',
    );
    require(
      samples.last['rss_bytes'] - samples[2]['rss_bytes'] < 128 * 1024 * 1024,
      'Post-warm RSS growth exceeded128MiB',
    );
    require(
      peakPlayers == 2 && playableTicks >= 180,
      'GIF playback stalled through most real viewport changes',
    );
    require(timings.isNotEmpty, 'No renderer frame timing samples');
    timings.sort();
    report.addAll({
      'scroll_steps': 360,
      'browsing_ms': watch.elapsedMilliseconds,
      'peak_mounted_media': peakVisible,
      'animated_grid_previews': true,
      'peak_active_decodes': peakDecodes,
      'peak_queued_decodes': peakWaiting,
      'peak_playing_previews': peakPlayers,
      'playable_scroll_ticks': playableTicks,
      'rss_samples': samples,
      'frame_timing_samples': totalTimings,
      'retained_frame_samples': timings.length,
      'frame_total_span_p50_us': timings[timings.length ~/ 2],
      'frame_total_span_p95_us': timings[(timings.length * .95).floor()],
      'frame_timing_definition': 'Flutter FrameTiming.totalSpan, vsync-start through raster-finish; not GPU usage, display presentation, or physical-device FPS',
      'metadata_window_records': rows.length,
      'fixture_encoded_bytes': bytes.length,
    });
    await capture(gridBoundary, root, 'browsing-final');
    runApp(const SizedBox.shrink());
    await until(
      () =>
          decodeBudget.active == 0 &&
          decodeBudget.waiting == 0 &&
          previewPlaybackBudget.active == 0,
      'Unmount must drain real native codec callbacks and preview leases',
    );
    report['disposed_decode_and_playback_leases'] = true;
    success = true;
  } catch (error, stack) {
    report['error'] = error.toString();
    report['stack'] = stack.toString();
    stderr.writeln(error);
    stderr.writeln(stack);
  } finally {
    report['success'] = success;
    await File('${root.path}/report.json')
        .writeAsString(const JsonEncoder.withIndent('  ').convert(report));
    watchdog?.cancel();
  }
  exit(success ? 0 : 1);
}

class FixtureVault extends CredentialStore {
  FixtureVault(this.values);
  final Map<String, String> values;
  int writes = 0;
  @override
  Future<String?> read({required String key}) async => values[key];
  @override
  Future<void> write({required String key, required String value}) async {
    values[key] = value;
    writes++;
  }

  @override
  Future<void> delete({required String key}) async {
    values.remove(key);
  }
}

class FixtureAccountImages implements AccountImageTransport {
  FixtureAccountImages(this.image);
  final Uint8List image;
  final active = <String>{};
  final cancelled = <String>{};
  int fetched = 0;
  @override
  void register(String job) {
    active.add(job);
  }

  @override
  void cancel(String job) {
    cancelled.add(job);
  }

  @override
  void discard(String job) {
    active.remove(job);
  }

  @override
  Future<Uint8List> bytes(String url, String job) async {
    require(Uri.parse(url).host == 'i.pinimg.com', 'Fixture image allowlist');
    fetched++;
    await Future<void>.delayed(const Duration(milliseconds: 12));
    require(!cancelled.contains(job), 'Cancelled fixture image');
    return image;
  }
}

Future<Json> accountScreenshots(Directory root, Uint8List avatar) async {
  final account = <String, dynamic>{
    'id': 'a' * 64,
    'username': 'Injected account fixture · no live OAuth',
    'avatar_url': 'https://i.pinimg.com/fixture-yasomi-avatar.png',
  };
  final session = jsonEncode({'profile': account, 'fixture_only': true});
  final vault = FixtureVault({'pinterest:${account['id']}': session});
  final images = FixtureAccountImages(avatar);
  final calls = <String>[];
  final backend = NativeAccountBackend(
    vault: vault,
    imageTransport: images,
    pageRequest: ({required session, required kind, board, bookmark}) async {
      require(
        session == vault.values['pinterest:${account['id']}'],
        'Fixture session isolation',
      );
      calls.add(kind);
      return jsonEncode({
        'session': session,
        'page': {
          'items': List<Json>.generate(
            4,
            (index) => {
              'id': '${index + 1}',
              if (kind == 'boards') 'name': 'Fixture board ${index + 1}',
              if (kind == 'pins') 'title': 'Fixture Pin ${index + 1}',
              'description':
                  'Injected read-only fixture; no live Pinterest content.',
              'media': {
                'image_cover_url':
                    'https://i.pinimg.com/fixture-yasomi-$index.png',
              },
              'owner': {'username': 'Injected fixture owner'},
              'privacy': 'PRIVATE',
            },
          ),
          'bookmark': null,
        },
      });
    },
  );
  final preferences = await SharedPreferences.getInstance();
  require(
    await preferences.setStringList('pinterestAccounts', [jsonEncode(account)]),
    'Fixture public identity',
  );
  final app = GlobalKey();
  final boundary = GlobalKey();
  runApp(
    RepaintBoundary(
      key: boundary,
      child: ProviderScope(
        overrides: [accountBackendProvider.overrideWithValue(backend)],
        child: YasomiApp(key: app),
      ),
    ),
  );
  await until(
    () =>
        app.currentState != null && (app.currentState as dynamic).prefs != null,
    'Fixture account application ready',
  );
  await until(
    () => elements(app.currentContext! as Element)
        .whereType<StatefulElement>()
        .any((element) => element.state.runtimeType.toString() == '_HomeState'),
    'Fixture account home mounted',
  );
  final dynamic home = stateNamed(app, '_HomeState');
  unawaited(
    Navigator.of(home.context as BuildContext).push<void>(
      MaterialPageRoute<void>(builder: (_) => const AccountManager()),
    ),
  );
  await until(
    () => elements(app.currentContext! as Element)
        .map((e) => e.widget)
        .whereType<ListTile>()
        .any(
          (tile) =>
              tile.title is Text &&
              (tile.title as Text).data == account['username'],
        ),
    'Fixture account manager row',
  );
  await capture(boundary, root, 'account-manager-fixture');
  final accountTile = elements(app.currentContext! as Element)
      .map((e) => e.widget)
      .whereType<ListTile>()
      .singleWhere(
        (tile) =>
            tile.title is Text &&
            (tile.title as Text).data == account['username'],
      );
  require(accountTile.onTap != null, 'Account row navigation');
  accountTile.onTap!();
  await until(
    () => elements(app.currentContext! as Element)
        .whereType<StatefulElement>()
        .any(
          (element) =>
              element.state.runtimeType.toString() == '_AccountContentState',
        ),
    'Production account content controller',
  );
  final dynamic content = stateNamed(app, '_AccountContentState');
  await until(
    () => content.loading == false && content.items.length == 4,
    'Injected native backend board projection',
  );
  await until(
    () =>
        elements(content.context as Element)
            .map((e) => e.widget)
            .whereType<RawImage>()
            .where((image) => image.image != null)
            .length >=
        2,
    'Actual avatar and board image decode',
  );
  await capture(boundary, root, 'account-boards-fixture');
  final pins = elements(content.context as Element)
      .map((e) => e.widget)
      .whereType<ChoiceChip>()
      .singleWhere(
        (chip) =>
            chip.label is Text && (chip.label as Text).data == 'Saved Pins',
      );
  pins.onSelected!(true);
  await until(
    () =>
        calls.contains('pins') &&
        content.loading == false &&
        content.items.length == 4,
    'Saved Pins rendered selection',
  );
  await capture(boundary, root, 'account-pins-fixture');
  final field = elements(content.context as Element)
      .map((e) => e.widget)
      .whereType<TextField>()
      .single;
  field.controller!.text = 'Fixture Pin 2';
  field.onChanged!('Fixture Pin 2');
  await WidgetsBinding.instance.endOfFrame;
  final visible = elements(content.context as Element)
      .map((e) => e.widget)
      .whereType<Text>()
      .map((text) => text.data)
      .toList();
  require(
    visible.contains('Fixture Pin 2') && !visible.contains('Fixture Pin 1'),
    'Private loaded-content filter',
  );
  await capture(boundary, root, 'account-filter-fixture');
  require(
    vault.writes >= 2 && images.fetched >= 2,
    'Production private transport exercised',
  );
  return {
    'fixture_only': true,
    'approved_live_oauth': false,
    'backend': 'NativeAccountBackend with injected vault/page/image transports',
    'boards': 4,
    'pins': 4,
    'local_filter': true,
    'image_fetches': images.fetched,
    'session_replacements': vault.writes,
    'avatar_asset': 'original assets/yasomi-mark.png',
  };
}
