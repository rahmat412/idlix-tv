import 'package:material_ui/material_ui.dart';

import '../core/util/color_math.dart';

/// HSV + alpha state shared by the touch sheet and the TV dialog.
class ColorPickerState extends ChangeNotifier {
  ColorPickerState(int initial) {
    _apply(initial);
  }
  double _h = 0, _s = 0, _v = 0, _a = 1;
  double get hue => _h;
  double get saturation => _s;
  double get value => _v;
  double get alpha => _a;

  int get color => ColorMath.hsvToArgb(_h, _s, _v, _a);
  String get hex => ColorMath.toHex(color, includeAlpha: _a < 1);

  void _apply(int c) {
    final hsv = ColorMath.argbToHsv(c);
    _h = hsv.h;
    _s = hsv.s;
    _v = hsv.v;
    _a = hsv.a;
  }

  void set({double? hue, double? saturation, double? value, double? alpha}) {
    _h = (hue ?? _h).clamp(0, 360);
    _s = (saturation ?? _s).clamp(0, 1);
    _v = (value ?? _v).clamp(0, 1);
    _a = (alpha ?? _a).clamp(0, 1);
    notifyListeners();
  }

  void setColor(int c) {
    _apply(c);
    notifyListeners();
  }

  bool setHex(String hex) {
    final parsed = ColorMath.parseHex(hex);
    if (parsed == null) return false;
    setColor(parsed);
    return true;
  }
}

enum ColorTrack { panel, hue, alpha }

class ColorTrackPainter extends CustomPainter {
  ColorTrackPainter(this.state, this.track) : super(repaint: state);
  final ColorPickerState state;
  final ColorTrack track;

  static const _rainbow = [
    Color(0xFFFF0000), Color(0xFFFFFF00), Color(0xFF00FF00), Color(0xFF00FFFF),
    Color(0xFF0000FF), Color(0xFFFF00FF), Color(0xFFFF0000),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final box = RRect.fromRectAndRadius(rect, const Radius.circular(8));
    void fill(List<Color> colors, {bool vertical = false}) => canvas.drawRRect(
      box,
      Paint()
        ..shader = LinearGradient(
          colors: colors,
          begin: vertical ? Alignment.topCenter : Alignment.centerLeft,
          end: vertical ? Alignment.bottomCenter : Alignment.centerRight,
        ).createShader(rect),
    );
    void ring(Offset c, double r) {
      final p = Paint()..style = PaintingStyle.stroke;
      canvas.drawCircle(c, r + 2, p..color = Colors.black..strokeWidth = 3);
      canvas.drawCircle(c, r, p..color = Colors.white..strokeWidth = 2);
    }

    switch (track) {
      case ColorTrack.panel:
        fill([Colors.white, Color(ColorMath.hsvToArgb(state.hue, 1, 1))]);
        fill([Colors.transparent, Colors.black], vertical: true);
        ring(Offset(state.saturation * size.width, (1 - state.value) * size.height), 9);
      case ColorTrack.hue:
        fill(_rainbow);
        ring(Offset(state.hue / 360 * size.width, size.height / 2), size.height / 2 - 1);
      case ColorTrack.alpha:
        fill([Colors.transparent, Color(state.color | 0xFF000000)]);
        ring(Offset(state.alpha * size.width, size.height / 2), size.height / 2 - 1);
    }
  }

  @override
  bool shouldRepaint(ColorTrackPainter old) => old.state != state || old.track != track;
}
