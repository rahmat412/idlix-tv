import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/models/playback.dart';
import '../core/net/api_client.dart';
import '../l10n/strings.dart';
import '../playback/playback_session.dart';
import '../platform/linux_check_window.dart';
import 'app_colors.dart';

/// Shows the server's Cloudflare Turnstile widget. The viewer completes the
/// check themselves; its token then unlocks playback. While a video is already
/// playing it is a small card in the corner instead of covering everything.
class VerificationOverlay extends StatefulWidget {
  const VerificationOverlay(this.session, {super.key});
  final PlaybackSession session;

  @override
  State<VerificationOverlay> createState() => _VerificationOverlayState();
}

class _VerificationOverlayState extends State<VerificationOverlay> {
  late final VerificationChallenge _challenge = widget.session.challenge!;
  /// Null on Linux, which shows the check in a window of its own.
  WebViewController? _web;
  late final bool _small = widget.session.renewing;
  String? _error;
  bool _placed = false;

  @override
  void initState() {
    super.initState();
    if (!Platform.isLinux) _web = _createWebView();
    _load();
  }

  @override
  void dispose() {
    if (Platform.isLinux) LinuxCheckWindow.close();
    super.dispose();
  }

  WebViewController _createWebView() {
    final web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel('IdlixTurnstile', onMessageReceived: (m) => _onMessage(m.message))
      ..setNavigationDelegate(NavigationDelegate(
        onPageFinished: (_) => _placeWidget(),
        onHttpError: (_) {}, // Must be set: the Windows web view calls it blindly.
        onWebResourceError: (e) {
          if (e.isForMainFrame ?? Platform.isWindows) _fail('webview_error_${e.errorCode}');
        },
      ));
    // Not available on macOS; the page paints the same colour itself.
    if (!Platform.isMacOS) web.setBackgroundColor(const Color(0xFF1A1A1A));
    return web;
  }

  Future<void> _load() async {
    final page = Uri.parse(_challenge.originUrl).resolve('/__idlix_verify');
    final web = _web;
    if (web == null) {
      return LinuxCheckWindow.open(
        title: S.current.securityVerification,
        html: _page(_challenge.siteKey, _challenge.action),
        baseUrl: page,
        deviceId: ApiClient.instance.deviceId,
        onMessage: _onMessage,
        onClosed: () => widget.session.answerChallenge(null),
      );
    }
    if (Platform.isWindows) {
      // Its web view cannot show our HTML under the site's address, so it opens
      // the address itself and [_placeWidget] puts the same HTML there.
      _placed = false;
      return web.loadRequest(page);
    }
    await WebViewCookieManager().setCookie(WebViewCookie(
      name: 'did', value: ApiClient.instance.deviceId, domain: page.host));
    await web.loadHtmlString(
      _page(_challenge.siteKey, _challenge.action),
      baseUrl: '$page',
    );
  }

  Future<void> _placeWidget() async {
    if (!Platform.isWindows || _placed) return;
    _placed = true;
    final did = jsonEncode('did=${ApiClient.instance.deviceId};path=/;secure');
    final html = jsonEncode(_page(_challenge.siteKey, _challenge.action));
    await _web!.runJavaScript('document.cookie=$did;'
        'document.open();document.write($html);document.close();');
  }

  void _onMessage(String message) {
    if (!mounted) return;
    final data = jsonDecode(message) as Map<String, Object?>;
    final token = (data['token'] as String?)?.trim() ?? '';
    if (token.isNotEmpty) {
      widget.session.answerChallenge(token);
    } else {
      _fail('${data['error'] ?? 'verification_error'}');
    }
  }

  void _fail(String code) {
    if (mounted) setState(() => _error = code);
  }

  void _retry() {
    setState(() => _error = null);
    _load();
  }

  static String _page(String siteKey, String action) => '''
<!DOCTYPE html>
<html>
<head>
<meta name="viewport" content="width=device-width, initial-scale=1.0" />
<style>
html, body { margin: 0; background: #1A1A1A; display: flex; align-items: center;
  justify-content: center; min-height: 100%; overflow: hidden; }
</style>
<script>
function send(data) { IdlixTurnstile.postMessage(JSON.stringify(data)); }
window.onTurnstileReady = function () {
  try {
    turnstile.render('#turnstile-container', {
      sitekey: ${jsonEncode(siteKey)},
      action: ${jsonEncode(action.isEmpty ? 'play' : action)},
      theme: 'dark',
      appearance: 'always',
      callback: function (token) { send({ token: token }); },
      'error-callback': function (code) { send({ error: String(code || 'turnstile_error') }); },
      'expired-callback': function () { send({ error: 'token_expired' }); }
    });
  } catch (e) { send({ error: String((e && e.message) || 'render_error') }); }
};
</script>
<script src="https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit&onload=onTurnstileReady"
  async defer onerror="send({ error: 'script_load_failed' })"></script>
</head>
<body><div id="turnstile-container"></div></body>
</html>
''';

  Widget _check(S s, double width, double height) => SizedBox(
    width: width,
    height: height,
    child: _web == null
        ? Center(child: Text(s.checkInOtherWindow, textAlign: TextAlign.center))
        : WebViewWidget(controller: _web!));

  Widget _card(S s) => Align(
    alignment: Alignment.bottomRight,
    child: SafeArea(
      minimum: const EdgeInsets.all(12),
      child: SingleChildScrollView(
        child: Container(
          width: 324,
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
          decoration: BoxDecoration(
            color: const Color(0xFF1A1A1A),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF333333)),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Expanded(
                child: Text(
                  _error == null ? s.keepingVideoGoing : s.verificationFailed(_error!),
                  maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: AppColors.textMuted))),
              if (_error != null)
                IconButton(
                  tooltip: s.tryAgain, onPressed: _retry,
                  icon: const Icon(Icons.refresh, size: 18)),
              IconButton(
                tooltip: s.cancel,
                onPressed: () => widget.session.answerChallenge(null),
                icon: const Icon(Icons.close, size: 18)),
            ]),
            _check(s, 300, 66),
          ]),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = S.current;
    if (_small) return _card(s);
    return ColoredBox(
      color: const Color(0xD2000000),
      child: Center(
        child: SingleChildScrollView(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 400),
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1A1A),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF333333)),
            ),
            child: Column(mainAxisSize: MainAxisSize.min, spacing: 12, children: [
              Text(s.securityVerification,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              Text(s.securityVerificationDesc,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
              _check(s, 340, 96),
              if (_error != null)
                Text(s.verificationFailed(_error!),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12, color: AppColors.red)),
              Row(mainAxisAlignment: MainAxisAlignment.center, spacing: 12, children: [
                if (_error != null)
                  FilledButton(onPressed: _retry, child: Text(s.tryAgain)),
                OutlinedButton(
                  autofocus: true,
                  onPressed: () => widget.session.answerChallenge(null),
                  child: Text(s.cancel),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}
