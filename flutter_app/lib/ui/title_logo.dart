import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../core/models/catalog.dart';

/// The title in its own lettering, or as text when there is no such picture.
class TitleLogo extends StatelessWidget {
  const TitleLogo(this.item, {
    super.key, required this.width, required this.height, required this.fontSize,
    this.alignment = Alignment.bottomLeft,
  });
  final MediaItem item;
  final double width, height, fontSize;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final text = Text(item.title,
      maxLines: 2, overflow: TextOverflow.ellipsis,
      textAlign: alignment.x == 0 ? TextAlign.center : TextAlign.start,
      style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.bold));
    if (item.logoUrl.isEmpty) return text;
    return Semantics(
      label: item.title,
      excludeSemantics: true,
      child: CachedNetworkImage(
        imageUrl: item.logoUrl,
        imageBuilder: (_, image) => SizedBox(
          width: width, height: height,
          child: Image(image: image, fit: BoxFit.contain, alignment: alignment)),
        placeholder: (_, _) => SizedBox(width: width, height: height),
        errorWidget: (_, _, _) => text));
  }
}
