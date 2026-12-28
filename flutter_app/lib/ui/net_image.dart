import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../core/util/text.dart';
import 'app_colors.dart';

/// Poster, backdrop or still. Handles remote and downloaded (`file://`) art.
class NetImage extends StatelessWidget {
  const NetImage(this.url, {super.key, this.fit = BoxFit.cover, this.alignment = Alignment.center});
  final String? url;
  final BoxFit fit;
  final Alignment alignment;

  static const _placeholder = ColoredBox(
    color: AppColors.surfaceVariant,
    child: Center(child: Icon(Icons.movie_outlined, color: AppColors.textDim, size: 28)),
  );

  @override
  Widget build(BuildContext context) {
    final u = url.orNull;
    if (u == null) return _placeholder;
    if (u.startsWith('file:')) {
      return Image.file(
        File.fromUri(Uri.parse(u)),
        fit: fit,
        alignment: alignment,
        errorBuilder: (_, _, _) => _placeholder,
      );
    }
    return CachedNetworkImage(
      imageUrl: u,
      fit: fit,
      alignment: alignment,
      fadeInDuration: const Duration(milliseconds: 200),
      placeholder: (_, _) => const ColoredBox(color: AppColors.surfaceVariant),
      errorWidget: (_, _, _) => _placeholder,
    );
  }
}
