import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

/// The title in its own lettering, or as text when there is no such picture.
class TitleLogo extends StatelessWidget {
  const TitleLogo(this.title, this.logoUrl, {
    super.key, required this.width, required this.height, required this.fontSize,
    this.alignment = Alignment.bottomLeft, this.snug = false,
  });
  final String title, logoUrl;
  final double width, height, fontSize;
  final Alignment alignment;

  /// Leaves no space around the lettering.
  final bool snug;

  @override
  Widget build(BuildContext context) {
    final text = Text(title,
      maxLines: 2, overflow: TextOverflow.ellipsis,
      textAlign: alignment.x == 0 ? TextAlign.center : TextAlign.start,
      style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.bold));
    if (logoUrl.isEmpty) return text;
    return Semantics(
      label: title,
      excludeSemantics: true,
      child: CachedNetworkImage(
        imageUrl: logoUrl,
        imageBuilder: (_, image) => ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: snug ? 0 : width, maxWidth: width,
            minHeight: snug ? 0 : height, maxHeight: height),
          child: Image(image: image, fit: BoxFit.contain, alignment: alignment)),
        placeholder: (_, _) => SizedBox(width: width, height: height),
        errorWidget: (_, _, _) => text));
  }
}
