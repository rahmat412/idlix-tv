import 'package:material_ui/material_ui.dart';

import '../core/models/watch_party.dart';
import '../l10n/strings.dart';
import 'app_colors.dart';
import 'avatar.dart';

/// One message, with the name of its author in front of it.
class PartyMessageView extends StatelessWidget {
  const PartyMessageView(this.message, {
    super.key, this.byHost = false, this.lines, this.onRetry});
  final PartyMessage message;
  final bool byHost;
  final int? lines;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final author = message.author, failed = message.state == PartyMessageState.failed;
    return InkWell(
      onTap: failed ? onRetry : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
          Avatar(author.name, url: author.avatarUrl, size: 22),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.rich(
                TextSpan(children: [
                  TextSpan(
                    text: '${author.name}  ',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: byHost ? AppColors.red : AppColors.textMuted)),
                  TextSpan(text: message.text),
                ]),
                maxLines: lines,
                overflow: lines == null ? null : TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13, height: 1.35,
                  color: message.state == PartyMessageState.sending
                      ? AppColors.textDim
                      : AppColors.text)),
              if (failed)
                Text(S.current.messageNotSent,
                  style: const TextStyle(fontSize: 11, color: AppColors.red)),
            ])),
        ])));
  }
}
