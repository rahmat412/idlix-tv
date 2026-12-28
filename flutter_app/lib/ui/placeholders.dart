import 'package:material_ui/material_ui.dart';

/// Fades its grey shapes in and out while something loads.
class Pulse extends StatefulWidget {
  const Pulse({super.key, required this.child});
  final Widget child;

  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> with SingleTickerProviderStateMixin {
  late final _fade = AnimationController(
    vsync: this, value: 1, lowerBound: 0.45, duration: const Duration(milliseconds: 900));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _fade.value = 1;
    } else if (!_fade.isAnimating) {
      _fade.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ExcludeSemantics(child: FadeTransition(opacity: _fade, child: widget.child));
}

/// A grey shape where a picture, text or button will be.
class Bone extends StatelessWidget {
  const Bone({super.key, this.width, this.height, this.radius = 8});
  final double? width, height;
  final double radius;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width, height: height,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(radius))));
}
