import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../core/config.dart';
import '../core/models/subdl.dart';
import '../core/net/api_client.dart';
import '../core/net/dns.dart';
import '../core/repository/subdl_repository.dart';
import '../core/update/update_manager.dart';
import '../l10n/strings.dart';

typedef Outcome = ({bool ok, String text});

/// Drafts and test results for the settings screens.
class SettingsController extends ChangeNotifier {
  final _subdl = SubdlRepository.instance;
  final _dns = ApiClient.instance.dns;

  late bool useDefaultKey = _subdl.usesDefaultKey;
  late bool activeDefaultKey = _subdl.usesDefaultKey;
  late String subdlKey = _subdl.customApiKey;
  Outcome? subdlResult;
  bool testingSubdl = false;

  late DnsProvider dnsProvider = _dns.provider;
  Outcome? dnsResult;
  bool testingDns = false;

  bool cacheCleared = false;
  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void selectKeyMode({required bool useDefault}) {
    useDefaultKey = useDefault;
    subdlResult = null;
    notifyListeners();
  }

  void setSubdlKey(String v) {
    subdlKey = v;
    subdlResult = null;
    notifyListeners();
  }

  void saveSubdl() {
    final s = S.current;
    if (!useDefaultKey && subdlKey.trim().isEmpty) {
      subdlResult = (ok: false, text: s.subdlKeyEmptyError);
    } else {
      _subdl.setConfig(useDefault: useDefaultKey, customKey: subdlKey);
      activeDefaultKey = _subdl.usesDefaultKey;
      subdlResult =
          (ok: true, text: useDefaultKey ? s.subdlDefaultSavedSuccess : s.subdlKeySavedSuccess);
    }
    notifyListeners();
  }

  Future<void> testSubdl() async {
    if (testingSubdl) return;
    testingSubdl = true;
    subdlResult = null;
    notifyListeners();
    final s = S.current;
    final r = await _subdl.test(useDefault: useDefaultKey, customKey: subdlKey);
    subdlResult = switch (r) {
      SubdlTestOk() => (ok: true, text: s.subdlValid),
      SubdlTestQuota() => (ok: false, text: s.subdlQuotaError),
      SubdlTestHttp(:final code) => (ok: false, text: s.subdlInvalidHttp(code)),
      SubdlTestEmptyKey() => (ok: false, text: s.subdlKeyEmptyError),
      SubdlTestNetwork(:final message) =>
        (ok: false, text: s.subdlFailedError(message ?? s.unableToConnect)),
    };
    testingSubdl = false;
    notifyListeners();
  }

  void selectDns(DnsProvider p) {
    dnsProvider = p;
    dnsResult = null;
    notifyListeners();
  }

  void saveDns() {
    _dns.setProvider(dnsProvider);
    dnsResult = (ok: true, text: S.current.dnsSavedSuccess);
    notifyListeners();
  }

  void resetDns() {
    dnsProvider = DnsProvider.google;
    saveDns();
  }

  Future<void> testDns() async {
    if (testingDns) return;
    testingDns = true;
    dnsResult = null;
    notifyListeners();
    final host = AppConfig.backendUri.host;
    try {
      final (:ms, :ip) = await _dns.test(dnsProvider, host);
      dnsResult = (ok: true, text: '$host → $ip ($ms ms)');
    } catch (_) {
      dnsResult = (ok: false, text: S.current.unableToConnect);
    }
    testingDns = false;
    notifyListeners();
  }

  Future<void> clearImageCache() async {
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    await CachedNetworkImageProvider.defaultCacheManager.emptyCache();
    cacheCleared = true;
    notifyListeners();
  }
}

String dnsTitle(DnsProvider p, {bool tv = false}) => switch (p) {
  DnsProvider.google => S.current.dnsGoogle,
  DnsProvider.cloudflare => S.current.dnsCloudflare,
  DnsProvider.adguard => S.current.dnsAdguard,
  DnsProvider.system => tv ? S.current.dnsSystemTv : S.current.dnsSystem,
};

String dnsDescription(DnsProvider p) => switch (p) {
  DnsProvider.google => S.current.dnsGoogleDesc,
  DnsProvider.cloudflare => S.current.dnsCloudflareDesc,
  DnsProvider.adguard => S.current.dnsAdguardDesc,
  DnsProvider.system => S.current.dnsSystemDesc,
};

String updateErrorText(UpdateFailed f) => switch (f.error) {
  UpdateError.network => S.current.updateErrorNetwork,
  UpdateError.http => S.current.updateErrorHttp(f.httpCode ?? 0),
  UpdateError.invalidResponse => S.current.updateErrorInvalidResponse,
  UpdateError.download => S.current.updateErrorDownloadFailed,
  UpdateError.invalidFile => S.current.updateErrorInvalidFile,
  UpdateError.install => S.current.updateErrorInstallFailed,
};

/// What to say about updates; null when nobody asked yet.
String? updateStatus(UpdateState state) => switch (state) {
  UpdateIdle() => null,
  UpdateChecking() => S.current.updateChecking,
  UpToDate(:final version) => '$version • ${S.current.updateUpToDate}',
  UpdateAvailable(:final release) => S.current.updateAvailable(release.version),
  UpdateDownloading(:final percent) => S.current.updateDownloading(percent),
  UpdateInstalling() => S.current.updateInstalling,
  UpdateFailed() => updateErrorText(state),
};

/// Whether there is something to install.
bool updateFound(UpdateState state) => switch (state) {
  UpdateAvailable() || UpdateDownloading() || UpdateInstalling() => true,
  UpdateFailed(:final release) => release != null,
  _ => false,
};
