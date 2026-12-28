import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:webview_windows/webview_windows.dart';

/// Linux has no embedded view here, so it keeps using the default browser.
final bool showsWebsitesInApp = Platform.isWindows;

Future<bool> canShowWebsite() async {
  if (!showsWebsitesInApp) return false;
  try {
    return await WebviewController.getWebViewVersion() != null;
  } on PlatformException {
    return false;
  }
}

/// Shows a provider's own page. Cookies and cache are cleared when it closes.
class WebsitePage extends StatefulWidget {
  const WebsitePage({required this.title, required this.uri, super.key});
  final String title;
  final Uri uri;

  @override
  State<WebsitePage> createState() => _WebsitePageState();
}

class _WebsitePageState extends State<WebsitePage> {
  // The native environment can be created only once per process.
  static bool environmentReady = false;

  final controller = WebviewController();
  final subscriptions = <StreamSubscription<Object?>>[];
  late String host = widget.uri.host;
  bool started = false;
  bool ready = false;
  bool canGoBack = false;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(start());
  }

  Future<void> start() async {
    try {
      if (!environmentReady) {
        final root = await getApplicationSupportDirectory();
        await WebviewController.initializeEnvironment(
          userDataPath: '${root.path}${Platform.pathSeparator}webview',
        );
        environmentReady = true;
      }
      if (!mounted) return;
      await controller.initialize();
      started = true;
      if (!mounted) {
        await controller.dispose();
        return;
      }
      subscriptions
        ..add(
          controller.url.listen((url) {
            if (mounted) setState(() => host = Uri.tryParse(url)?.host ?? '');
          }),
        )
        ..add(
          controller.historyChanged.listen((history) {
            if (mounted) setState(() => canGoBack = history.canGoBack);
          }),
        )
        ..add(
          controller.onLoadError.listen((_) {
            if (mounted && !ready) setState(() => failed = true);
          }),
        )
        ..add(
          controller.loadingState.listen((state) {
            if (mounted && state == LoadingState.navigationCompleted) {
              setState(() {
                ready = true;
                failed = false;
              });
            }
          }),
        );
      await controller.setPopupWindowPolicy(
        WebviewPopupWindowPolicy.sameWindow,
      );
      await controller.loadUrl(widget.uri.toString());
      if (mounted) setState(() {});
    } on PlatformException {
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> stop() async {
    for (final subscription in subscriptions) {
      await subscription.cancel();
    }
    if (!started) return;
    try {
      await controller.clearCookies();
      await controller.clearCache();
    } finally {
      await controller.dispose();
    }
  }

  @override
  void dispose() {
    unawaited(stop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !canGoBack,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) unawaited(controller.goBack());
    },
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          '${widget.title} · $host',
          key: ready ? const Key('website-ready') : null,
        ),
        actions: [
          IconButton(
            tooltip: 'Close ${widget.title}',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      body: failed
          ? Center(child: Text('${widget.title} could not be loaded.'))
          : started
          ? Webview(
              controller,
              permissionRequested: (_, _, _) => WebviewPermissionDecision.deny,
            )
          : const Center(child: CircularProgressIndicator()),
    ),
  );
}
