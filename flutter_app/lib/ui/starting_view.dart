import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../playback/playback_session.dart';
import 'app_colors.dart';
import 'net_image.dart';
import 'title_logo.dart';

/// Shows the title while its video is being prepared.
class StartingView extends StatelessWidget {
  const StartingView(this.session, {
    super.key, required this.title, this.logoUrl = '', this.note, this.pictureUrl,
  });
  final PlaybackSession session;
  final String title, logoUrl;
  final String? note, pictureUrl;

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
    Opacity(opacity: 0.45, child: NetImage(pictureUrl)),
    const DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          radius: 1, colors: [Color(0x66000000), Color(0xE6000000)]))),
    LayoutBuilder(builder: (context, box) {
      final roomy = box.maxHeight >= 320;
      final seconds = session.stream == null ? session.countdown : 0;
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 48),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(mainAxisSize: MainAxisSize.min, spacing: roomy ? 20 : 8, children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: roomy ? 560 : 280),
                child: TitleLogo(title, logoUrl,
                  width: roomy ? 360 : 200, height: roomy ? 120 : 48, fontSize: roomy ? 28 : 16,
                  alignment: Alignment.center)),
              if (note case final note?)
                Text(note, style: const TextStyle(fontSize: 14, color: AppColors.textMuted)),
              SizedBox.square(dimension: roomy ? 52 : 32, child: _ring(seconds)),
              Text(
                seconds > 0
                    ? S.current.startingInSeconds(seconds)
                    : S.current.loadingSecureStream,
                style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
            ]))));
    }),
  ]);

  Widget _ring(int seconds) {
    if (seconds == 0) return const CircularProgressIndicator(color: AppColors.red);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1 - (seconds - 1) / session.countdownFrom),
      duration: const Duration(seconds: 1),
      builder: (_, done, _) => CircularProgressIndicator(
        value: done, color: AppColors.red, backgroundColor: Colors.white24));
  }
}
