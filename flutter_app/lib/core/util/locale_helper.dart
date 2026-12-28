import 'dart:ui';

abstract final class LocaleHelper {
  /// "id" for Indonesian devices, "en" for everything else.
  static String get preferredLanguage {
    final lang = PlatformDispatcher.instance.locale.languageCode.toLowerCase();
    return lang == 'id' || lang == 'in' ? 'id' : 'en';
  }
}
