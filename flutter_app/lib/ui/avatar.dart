import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// Someone's picture, or the first letter of the name.
class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.url, this.size = 30});
  final String name;
  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final letter = ColoredBox(
      color: AppColors.redDark,
      child: Center(
        child: Text(name.characters.firstOrNull?.toUpperCase() ?? '?',
          textScaler: TextScaler.noScaling,
          style: TextStyle(fontSize: size * 0.42, fontWeight: FontWeight.bold))));
    return ExcludeSemantics(
      child: ClipOval(
        child: SizedBox.square(
          dimension: size,
          child: switch (url) {
            null => letter,
            final url => CachedNetworkImage(
              imageUrl: url, fit: BoxFit.cover,
              placeholder: (_, _) => letter, errorWidget: (_, _, _) => letter),
          })));
  }
}
