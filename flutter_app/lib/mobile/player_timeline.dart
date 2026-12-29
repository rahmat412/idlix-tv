import 'package:material_ui/material_ui.dart';

import '../core/player/player_helpers.dart';
import '../playback/player_engine.dart';
import '../ui/app_colors.dart';

/// Where the video is. Grows under a mouse, which also shows the time it points at.
class PlayerTimeline extends StatefulWidget {
  const PlayerTimeline(this.engine, {
    super.key, required this.shownMs, required this.onDrag, required this.onDragEnd,
  });
  final PlayerEngine engine;
  final int shownMs;
  final ValueChanged<int> onDrag, onDragEnd;

  static const height = 28.0;

  @override
  State<PlayerTimeline> createState() => _PlayerTimelineState();
}

class _PlayerTimelineState extends State<PlayerTimeline> {
  double? _pointer;

  @override
  Widget build(BuildContext context) {
    final duration = widget.engine.durationMs;
    final active = _pointer != null;
    return SizedBox(
      height: PlayerTimeline.height,
      child: MouseRegion(
        onHover: (e) => setState(() => _pointer = e.localPosition.dx),
        onExit: (_) => setState(() => _pointer = null),
        child: LayoutBuilder(builder: (context, box) => Stack(
          clipBehavior: Clip.none,
          children: [
            SliderTheme(
              data: SliderThemeData(
                padding: EdgeInsets.zero,
                trackHeight: active ? 6 : 3,
                trackShape: const RectangularSliderTrackShape(),
                activeTrackColor: AppColors.red,
                secondaryActiveTrackColor: Colors.white54,
                inactiveTrackColor: Colors.white24,
                thumbColor: AppColors.red,
                thumbShape: RoundSliderThumbShape(enabledThumbRadius: active ? 9 : 7),
                overlayShape: SliderComponentShape.noOverlay),
              // The arrow keys belong to the player.
              child: ExcludeFocus(
                child: Slider(
                  max: duration <= 0 ? 1 : duration.toDouble(),
                  value: widget.shownMs.toDouble(),
                  secondaryTrackValue: widget.engine.bufferedMs.clamp(0, duration).toDouble(),
                  semanticFormatterCallback: (v) => formatClock(v.round()),
                  onChanged: (v) => widget.onDrag(v.round()),
                  onChangeEnd: (v) => widget.onDragEnd(v.round())))),
            if (_pointer case final x? when duration > 0)
              Positioned(
                left: x.clamp(30, box.maxWidth - 30) - 30, bottom: PlayerTimeline.height,
                width: 60,
                child: Text(
                  formatClock((x / box.maxWidth * duration).round().clamp(0, duration)),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.bold,
                    shadows: [Shadow(blurRadius: 6)]))),
          ]))));
  }
}
