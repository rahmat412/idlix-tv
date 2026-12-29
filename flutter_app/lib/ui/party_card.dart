import 'package:material_ui/material_ui.dart';

import '../core/models/watch_party.dart';
import '../l10n/strings.dart';
import 'app_colors.dart';
import 'net_image.dart';

/// What a room shows, who opened it and how many are in it.
class PartyCard extends StatelessWidget {
  const PartyCard(this.room, {super.key});
  final PartyRoom room;

  /// Of the text below a picture of 16:9.
  static double textHeight(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(52) + 14;

  @override
  Widget build(BuildContext context) {
    final s = S.current, r = room;
    final time = r.isScheduled ? r.startsAt : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      AspectRatio(
        aspectRatio: 16 / 9,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Stack(fit: StackFit.expand, children: [
            NetImage(r.backdropUrl),
            if (!r.isScheduled)
              Positioned(
                left: 8, bottom: 8,
                child: Semantics(
                  label: s.watchingOf(r.people, r.capacity),
                  excludeSemantics: true,
                  child: _badge(Icons.group, '${r.people}/${r.capacity}'))),
          ]))),
      const SizedBox(height: 8),
      Text(partyTitle(r), maxLines: 1, overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      Text(s.hostedBy(r.host), maxLines: 1, overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
      if (time != null || r.isFull || !r.hostPresent)
        Text(time != null ? s.startsAt(time) : r.isFull ? s.roomFull : s.hostAway,
          maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11, color: AppColors.textDim)),
    ]);
  }

  static Widget _badge(IconData icon, String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: Colors.black87, borderRadius: BorderRadius.circular(4)),
    child: Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
      Icon(icon, size: 13),
      Text(text, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
    ]));
}

/// "Show • S1E2", or the plain title of a film.
String partyTitle(PartyRoom r) => r.season == null || r.episode == null
    ? r.title
    : '${r.title} • S${r.season}E${r.episode}';
