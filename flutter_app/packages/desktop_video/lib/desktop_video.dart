import 'package:fvp/fvp.dart' as fvp;

/// Registered by Flutter when the Linux app starts. Windows needs no settings.
abstract final class DesktopVideo {
  /// Decodes on the processor. The plugin tries graphics cards first, and that
  /// crashes the app on a computer without a suitable one.
  static void registerWith() =>
      fvp.registerWith(options: {'video.decoders': ['FFmpeg', 'dav1d']});
}
