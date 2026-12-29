import 'package:material_ui/material_ui.dart';

import '../ui/app_colors.dart';

class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key, required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(title, style: const TextStyle(
            fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.textMuted))),
        ...children,
      ])));
}

/// A setting on one line: its name and what it is set to.
class SettingRow extends StatelessWidget {
  const SettingRow(this.title, {super.key, this.detail, this.good, required this.control});
  final String title;
  final String? detail;

  /// Colours [detail] as a result.
  final bool? good;
  final Widget control;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 42),
    child: LayoutBuilder(builder: (_, box) => Row(spacing: 12, children: [
      Expanded(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (detail != null) const SizedBox(height: 4),
            Text(title, style: const TextStyle(fontSize: 14)),
            if (detail != null)
              Text(detail!, style: TextStyle(
                fontSize: 11,
                color: switch (good) {
                  null => AppColors.textDim,
                  true => AppColors.green,
                  false => AppColors.red,
                })),
            if (detail != null) const SizedBox(height: 4),
          ])),
      ConstrainedBox(
        constraints: BoxConstraints(maxWidth: box.maxWidth * 0.62), child: control),
    ])));
}

class SwitchRow extends StatelessWidget {
  const SwitchRow(this.title, this.detail, this.value, this.onChanged, {super.key});
  final String title, detail;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: InkWell(
      onTap: () => onChanged(!value),
      child: SettingRow(title, detail: detail,
        control: Transform.scale(
          scale: 0.8,
          alignment: Alignment.centerRight,
          child: Switch(
            value: value, onChanged: onChanged, activeTrackColor: AppColors.red,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap)))));
}

/// Shows the choice that is set and opens the others.
class ChoiceButton<T> extends StatelessWidget {
  const ChoiceButton(this.value, this.options, this.onSelected, {
    super.key, required this.label, this.current});
  final T value;
  final List<T> options;
  final ValueChanged<T> onSelected;
  final String Function(T) label;

  /// Shown in place of the label, for a value that is not among [options].
  final String? current;

  @override
  Widget build(BuildContext context) => PopupMenuButton<T>(
    initialValue: value,
    onSelected: onSelected,
    tooltip: '',
    itemBuilder: (_) => [
      for (final option in options)
        PopupMenuItem(value: option, height: 40, child: Text(label(option))),
    ],
    child: Container(
      constraints: const BoxConstraints(maxWidth: 170),
      padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant, borderRadius: BorderRadius.circular(8)),
      child: Row(mainAxisSize: MainAxisSize.min, spacing: 2, children: [
        Flexible(
          child: Text(current ?? label(value), maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13))),
        const Icon(Icons.arrow_drop_down, size: 18, color: AppColors.textMuted),
      ])));
}

class SmallButton extends StatelessWidget {
  const SmallButton(this.label, this.onPressed, {super.key, this.primary = false, this.busy = false});
  final String label;
  final VoidCallback? onPressed;
  final bool primary, busy;

  @override
  Widget build(BuildContext context) => FilledButton(
    style: FilledButton.styleFrom(
      backgroundColor: primary ? AppColors.red : AppColors.surfaceVariant,
      foregroundColor: Colors.white,
      minimumSize: const Size(0, 32),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: const TextStyle(fontSize: 13)),
    onPressed: busy ? null : onPressed,
    child: busy
        ? const SizedBox.square(
            dimension: 14, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.red))
        : Text(label));
}
