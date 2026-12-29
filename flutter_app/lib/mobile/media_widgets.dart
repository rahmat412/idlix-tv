import 'package:material_ui/material_ui.dart';

import '../core/models/catalog.dart';
import '../core/models/watch_history_item.dart';
import '../core/repository/my_list.dart';
import '../core/repository/watch_history_sync.dart';
import '../core/util/text.dart';
import '../features/site_home.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import '../ui/net_image.dart';
import '../ui/placeholders.dart';
import '../ui/ranked.dart';
import '../ui/saved_titles_look.dart';
import '../ui/tile_art.dart';
import 'card_row.dart';
import 'detail_controller.dart';
import 'detail_page.dart';
import 'hover_preview.dart';
import 'listing_page.dart';

void openDetail(BuildContext context, DetailArgs args) =>
    Navigator.of(context, rootNavigator: true).push(DetailPage.route(args));

Future<void> toggleSaved(BuildContext context, SavedTitles list, MediaItem title) async {
  final failure = await list.toggle(title);
  if (failure == null || !context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(list.notChanged(failure))));
}

class PosterCard extends StatelessWidget {
  const PosterCard(this.item, {super.key, this.width, this.onLeave});
  final MediaItem item;

  /// Called before the title opens.
  final VoidCallback? onLeave;
  final double? width;

  @override
  Widget build(BuildContext context) {
    void open(DetailArgs args) {
      onLeave?.call();
      openDetail(context, args);
    }
    return HoverPreview(item, onOpen: open, child: _card(() => open(DetailArgs.media(item))));
  }

  Widget _card(VoidCallback onTap) => SizedBox(
    width: width,
    child: InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
        AspectRatio(
          aspectRatio: 2 / 3,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Stack(fit: StackFit.expand, children: [
              NetImage(item.posterUrl),
              if (item.badge case final badge?)
                Positioned(
                  top: 6, right: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.red.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(4)),
                    child: Text(badge.toUpperCase(),
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)))),
              if ((double.tryParse(item.rating) ?? 0) > 0)
                Positioned(
                  left: 0, right: 0, bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(6, 16, 6, 6),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter, end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Color(0xD9000000)])),
                    child: Row(spacing: 3, children: [
                      const Icon(Icons.star, size: 12, color: AppColors.gold),
                      Text(item.rating,
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                    ]))),
            ]),
          ),
        ),
        Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12)),
      ]),
    ),
  );
}

/// Three across on a phone, more on a tablet.
class PosterGrid extends StatelessWidget {
  const PosterGrid(this.items, {super.key, this.controller, this.footer, this.onLeave});
  final List<MediaItem> items;
  final ScrollController? controller;
  final Widget? footer;

  /// Called before a title opens.
  final VoidCallback? onLeave;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    controller: controller,
    physics: const AlwaysScrollableScrollPhysics(),
    slivers: [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        sliver: SliverLayoutBuilder(builder: (context, box) {
          final columns = (box.crossAxisExtent / 130).round().clamp(3, 9);
          const gap = 10.0;
          final width = (box.crossAxisExtent - gap * (columns - 1)) / columns;
          return SliverGrid.builder(
            itemCount: items.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns, crossAxisSpacing: gap, mainAxisSpacing: 14,
              mainAxisExtent:
                  width * 1.5 + 8 + MediaQuery.textScalerOf(context).scale(12) * 1.5),
            itemBuilder: (_, i) => PosterCard(items[i], onLeave: onLeave));
        }),
      ),
      if (footer != null) SliverToBoxAdapter(child: footer),
    ],
  );
}

class RowTitle extends StatelessWidget {
  const RowTitle(this.text, {super.key, this.more, this.margin = 16});
  final String text;
  final double margin;
  final Listing? more;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: more == null ? null : () => openListing(context, more!),
    child: Padding(
      padding: EdgeInsets.fromLTRB(margin, 20, margin, 10),
      child: Row(children: [
        Expanded(
          child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
        if (more != null) ...[
          const SizedBox(width: 12),
          Text(S.current.seeAll,
            style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
          const Icon(Icons.chevron_right, size: 16, color: AppColors.textMuted),
        ],
      ])));
}

class TileRow extends StatelessWidget {
  const TileRow(this.title, this.tiles, {super.key, this.margin = 16});
  final String title;
  final double margin;
  final List<HomeTile> tiles;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      RowTitle(title, margin: margin),
      CardRow(
        count: tiles.length, width: 160, wideWidth: 230, margin: margin,
        height: (width) => width * 9 / 16,
        builder: (i, width) => SizedBox(
          width: width,
          child: Material(
            clipBehavior: Clip.antiAlias,
            borderRadius: BorderRadius.circular(8),
            child: Stack(fit: StackFit.expand, children: [
              TileArt(tiles[i]),
              Material(
                type: MaterialType.transparency,
                child: InkWell(onTap: () => openListing(context, tiles[i].listing))),
            ])))),
    ]);
}

class PosterRow extends StatelessWidget {
  const PosterRow(
    this.title, this.items, {
    super.key, this.ranked = false, this.more, this.onLeave, this.margin = 16,
  });
  final String title;
  final double margin;
  final Listing? more;

  /// Null while loading.
  final List<MediaItem>? items;
  final bool ranked;
  final VoidCallback? onLeave;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      RowTitle(title, more: more, margin: margin),
      CardRow(
        count: items?.length ?? 10, width: 120, wideWidth: 170, margin: margin,
        height: (width) => width * 1.5 + 8 + MediaQuery.textScalerOf(context).scale(12) * 1.5,
        builder: (i, width) {
          final card = items == null
              ? _placeholder(width)
              : PosterCard(items![i], width: width, onLeave: onLeave);
          return ranked ? Ranked(i + 1, posterHeight: width * 1.5, child: card) : card;
        }),
    ],
  );
}

Widget _placeholder(double width) => Pulse(
  child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
    Bone(width: width, height: width * 1.5),
    Bone(width: width * 2 / 3, height: 10, radius: 4),
  ]));

/// Second line of a history card: episode name, else the time left.
String historySubtitle(WatchHistoryItem i) {
  if (i.episodeTitle.isNotBlank) return i.episodeTitle!;
  return i.durationMs <= i.positionMs ? '' : S.current.remainingMinutes(i.minutesLeft);
}

Future<void> showHistoryOptions(BuildContext context, WatchHistoryItem item) async {
  final s = S.current;
  final sync = WatchHistorySync.instance;
  // The card is gone by the time removing can fail.
  final messenger = ScaffoldMessenger.of(context);
  final remove = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (c) => SafeArea(
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              item.episodeTitle.isBlank ? item.title : '${item.title}: ${item.episodeTitle}',
              maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
          ListTile(
            leading: const Icon(Icons.delete_outline),
            title: Text(s.removeTitle),
            subtitle: Text(sync.isActive ? s.removeAccountTitleMessage : s.removeTitleMessage),
            onTap: () => Navigator.pop(c, true)),
          const SizedBox(height: 8),
        ]))));
  if (remove != true || await sync.remove(item)) return;
  messenger.showSnackBar(SnackBar(content: Text(s.historyNotChanged)));
}

class HistoryCard extends StatelessWidget {
  const HistoryCard(this.item, {super.key, this.width});
  final WatchHistoryItem item;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final subtitle = historySubtitle(item);
    return SizedBox(
      width: width,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => openDetail(context, DetailArgs.history(item)),
        onLongPress: () => showHistoryOptions(context, item),
        onSecondaryTap: () => showHistoryOptions(context, item),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Stack(fit: StackFit.expand, children: [
                NetImage(item.thumbnailUrl),
                Align(
                  alignment: Alignment.topRight,
                  child: IconButton(
                    tooltip: S.current.options,
                    onPressed: () => showHistoryOptions(context, item),
                    icon: const CircleAvatar(
                      radius: 13, backgroundColor: Colors.black54,
                      child: Icon(Icons.more_vert, size: 18, color: Colors.white)))),
                const Center(
                  child: CircleAvatar(
                    radius: 17, backgroundColor: Colors.black54,
                    child: Icon(Icons.play_arrow, color: Colors.white))),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: LinearProgressIndicator(
                    value: item.progress, minHeight: 3,
                    color: AppColors.red, backgroundColor: Colors.white24)),
              ]),
            ),
          ),
          const SizedBox(height: 6),
          Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          if (subtitle.isNotEmpty)
            Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10, color: AppColors.textDim)),
        ]),
      ),
    );
  }
}

class Spinner extends StatelessWidget {
  const Spinner({super.key});
  @override
  Widget build(BuildContext context) =>
      const Center(child: CircularProgressIndicator(color: AppColors.red));
}

class MessageView extends StatelessWidget {
  const MessageView({super.key, required this.title, this.detail, this.icon, this.actions = const []});
  final String title;
  final String? detail;
  final IconData? icon;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(mainAxisSize: MainAxisSize.min, spacing: 12, children: [
        if (icon != null)
          CircleAvatar(
            radius: 36, backgroundColor: AppColors.surface,
            child: Icon(icon, size: 34, color: AppColors.textDim)),
        Text(title, textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        if (detail.isNotBlank)
          Text(detail!, textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: AppColors.textDim)),
        ...actions,
      ]),
    ),
  );
}
