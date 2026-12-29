import 'dart:io';

/// Sends every request of the app to a server of the test.
class ToLocalServer extends HttpOverrides {
  ToLocalServer(this.port);
  final int port;
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      _LocalClient(super.createHttpClient(context), port);
}

class _LocalClient implements HttpClient {
  _LocalClient(this._real, this._port);
  final HttpClient _real;
  final int _port;
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) =>
      _real.openUrl(method, url.replace(scheme: 'http', host: '127.0.0.1', port: _port));
  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('GET', url);
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
