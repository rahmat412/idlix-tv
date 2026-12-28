import 'package:material_ui/material_ui.dart';

import '../features/site_home.dart';
import 'net_image.dart';

/// The face of a network or collection tile.
class TileArt extends StatelessWidget {
  const TileArt(this.tile, {super.key, this.fontSize = 14});
  final HomeTile tile;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final color = tile.color ?? Theme.of(context).colorScheme.surfaceContainerHighest;
    return Stack(fit: StackFit.expand, children: [
      if (tile.imageUrl case final url?) ...[
        NetImage(url),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter, end: Alignment.bottomCenter,
              colors: [Color(0x33000000), Color(0xD9000000)]))),
      ] else
        // Darkened, so that white text can be read on every brand's color.
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft, end: Alignment.bottomRight,
              colors: [
                Color.lerp(color, Colors.black, 0.35)!, Color.lerp(color, Colors.black, 0.75)!,
              ]))),
      Padding(
        padding: const EdgeInsets.all(10),
        child: Align(
          alignment: tile.imageUrl == null ? Alignment.center : Alignment.bottomLeft,
          child: Text(tile.listing.title, maxLines: 2, overflow: TextOverflow.ellipsis,
            textAlign: tile.imageUrl == null ? TextAlign.center : TextAlign.start,
            style: TextStyle(
              fontSize: fontSize, height: 1.2, fontWeight: FontWeight.bold,
              color: Colors.white)))),
    ]);
  }
}
