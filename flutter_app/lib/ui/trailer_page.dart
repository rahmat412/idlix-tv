import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import '../app_info.dart';
import '../l10n/strings.dart';
import 'trailer.dart';

/// Plays a trailer with YouTube's own embedded player and closes at its end.
class TrailerPage extends StatefulWidget {
  const TrailerPage({super.key, required this.title, required this.video});
  final String title;
  final String video;

  @override
  State<TrailerPage> createState() => _TrailerPageState();
}

class _TrailerPageState extends State<TrailerPage> {
  static const _patience = Duration(seconds: 20);

  /// YouTube asks apps to identify themselves with their id as the address.
  Uri _home = Uri.https(AppInfo.id.toLowerCase());
  HttpServer? _server;
  late final WebViewController _web = _createWebView();
  late final Timer _giveUp;
  late final AppLifecycleListener _lifecycle;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _giveUp = Timer(_patience, _fail);
    if (!AppInfo.isTv) SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    _lifecycle = AppLifecycleListener(onHide: () => _web.runJavaScript('pause()'));
    _load();
  }

  @override
  void dispose() {
    _giveUp.cancel();
    _lifecycle.dispose();
    // The system may keep the web view, and its sound, for a while.
    _web.loadRequest(Uri.parse('about:blank'));
    _server?.close(force: true);
    if (!AppInfo.isTv) {
      SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
    }
    super.dispose();
  }

  WebViewController _createWebView() {
    final web = WebViewController.fromPlatformCreationParams(
      WebViewPlatform.instance is WebKitWebViewPlatform
          ? WebKitWebViewControllerCreationParams(
              allowsInlineMediaPlayback: true, mediaTypesRequiringUserAction: const {})
          : const PlatformWebViewControllerCreationParams())
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel('Trailer', onMessageReceived: (m) => _onMessage(m.message))
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: _onNavigation,
        onHttpError: (_) {}, // Must be set: the Windows web view calls it blindly.
        onWebResourceError: (_) {},
      ));
    if (web.platform case final AndroidWebViewController android) {
      android.setMediaPlaybackRequiresUserGesture(false);
    }
    // Not available on macOS; the page paints the same colour itself.
    if (defaultTargetPlatform != TargetPlatform.macOS) web.setBackgroundColor(Colors.black);
    return web;
  }

  Future<void> _load() async {
    try {
      if (defaultTargetPlatform != TargetPlatform.windows) {
        return await _web.loadHtmlString(_page(widget.video), baseUrl: '$_home');
      }
      // Its web view cannot show our HTML under an address, so it is served
      // from this computer.
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      if (!mounted) return unawaited(server.close(force: true));
      _server = server;
      _home = Uri.http('localhost:${server.port}');
      server.listen((request) => request.response
        ..headers.contentType = ContentType.html
        ..write(_page(widget.video))
        ..close());
      await _web.loadRequest(_home);
    } catch (e) {
      debugPrint('Trailer not loaded: ${e.runtimeType}');
      _fail();
    }
  }

  /// Links in the player, such as "Watch on YouTube", leave the app.
  NavigationDecision _onNavigation(NavigationRequest request) {
    final uri = Uri.tryParse(request.url);
    if (!request.isMainFrame || uri == null || !uri.isScheme('https') || uri.host == _home.host) {
      return NavigationDecision.navigate;
    }
    openOutside(request.url);
    return NavigationDecision.prevent;
  }

  void _onMessage(String message) {
    if (!mounted) return;
    switch (message) {
      case 'ready': _giveUp.cancel();
      case 'ended': Navigator.of(context).maybePop();
      default:
        debugPrint('Trailer: $message');
        _fail();
    }
  }

  void _fail() {
    _giveUp.cancel();
    if (mounted) setState(() => _failed = true);
  }

  Future<void> _watchOutside() async {
    if (await openOutside('https://www.youtube.com/watch?v=${widget.video}') && mounted) {
      Navigator.of(context).pop();
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final command = switch (event.logicalKey) {
      LogicalKeyboardKey.select || LogicalKeyboardKey.enter || LogicalKeyboardKey.space ||
      LogicalKeyboardKey.mediaPlayPause => 'toggle()',
      LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.mediaRewind => 'skip(-10)',
      LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.mediaFastForward => 'skip(10)',
      _ => null,
    };
    if (command == null) return KeyEventResult.ignored;
    _web.runJavaScript(command);
    return KeyEventResult.handled;
  }

  static String _page(String video) => '''
<!DOCTYPE html>
<html>
<head>
<meta name="viewport" content="width=device-width, initial-scale=1.0" />
<meta name="referrer" content="strict-origin-when-cross-origin" />
<style>
html, body { margin: 0; height: 100%; background: #000; overflow: hidden; }
#player { width: 100%; height: 100%; border: 0; }
</style>
</head>
<body>
<div id="player"></div>
<script>
var player, ready = false, started = false, stalled, aim, aimed;
function send(text) { Trailer.postMessage(text); }
function pause() { if (ready) player.pauseVideo(); }
function toggle() {
  if (!ready) return;
  if (player.getPlayerState() === YT.PlayerState.PLAYING) player.pauseVideo();
  else player.playVideo();
}
// Quick presses add up: the player reports its old time until a skip is done.
function skip(seconds) {
  if (!ready) return;
  aim = Math.max(0, (aim === undefined ? player.getCurrentTime() : aim) + seconds);
  player.seekTo(aim, true);
  clearTimeout(aimed);
  aimed = setTimeout(function () { aim = undefined; }, 1000);
}
function onState(state) {
  clearTimeout(stalled);
  if (state === YT.PlayerState.PLAYING) started = true;
  if (state === YT.PlayerState.ENDED) send('ended');
  if (state === YT.PlayerState.BUFFERING && !started) {
    stalled = setTimeout(function () { send('error stalled'); }, ${_patience.inMilliseconds});
  }
}
function onYouTubeIframeAPIReady() {
  player = new YT.Player('player', {
    videoId: ${jsonEncode(video)},
    playerVars: { autoplay: 1, playsinline: 1, rel: 0, fs: 0, origin: location.origin },
    events: {
      onReady: function () { ready = true; send('ready'); player.playVideo(); },
      onStateChange: function (e) { onState(e.data); },
      onError: function (e) { send('error ' + e.data); }
    }
  });
}
</script>
<script src="https://www.youtube.com/iframe_api" onerror="send('error script')"></script>
</body>
</html>
''';

  Widget _problem(S s) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, spacing: 16, children: [
        Text(s.trailerNotPlayable, textAlign: TextAlign.center),
        Wrap(alignment: WrapAlignment.center, spacing: 12, runSpacing: 12, children: [
          FilledButton(
            autofocus: true, onPressed: _watchOutside, child: Text(s.openInYouTube)),
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(), child: Text(s.back)),
        ]),
      ]),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = S.current;
    final size = MediaQuery.sizeOf(context);
    final lying = size.width > size.height && size.height < 500;
    // The web view must not take the focus: the TV remote talks to this page.
    final content = _failed
        ? _problem(s)
        : Focus(
            autofocus: true,
            onKeyEvent: _onKey,
            child: ExcludeFocus(child: WebViewWidget(controller: _web)));
    final close = IconButton(
      tooltip: s.back,
      onPressed: () => Navigator.of(context).pop(),
      icon: const Icon(Icons.close));
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.of(context).maybePop(),
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: AppInfo.isTv
            ? content
            : SafeArea(child: Flex(
                direction: lying ? Axis.horizontal : Axis.vertical,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (lying)
                    close
                  else
                    Row(children: [
                      close,
                      Expanded(child: Text(widget.title,
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
                    ]),
                  Expanded(child: Center(child: _failed
                      ? content
                      : AspectRatio(aspectRatio: 16 / 9, child: content))),
                ])),
      ),
    );
  }
}
