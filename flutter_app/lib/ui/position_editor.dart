import 'package:material_ui/material_ui.dart';

import '../core/models/player_appearance.dart';
import '../core/store/player_appearance_store.dart';
import '../l10n/strings.dart';

/// A draft subtitle position, saved only on [commit].
class PositionEditorState extends ChangeNotifier {
  PositionEditorState()
    : _x = PlayerAppearanceStore.instance.value.posX,
      _y = PlayerAppearanceStore.instance.value.posY;

  final _initial = PlayerAppearanceStore.instance.value;
  double _x, _y;
  double get x => _x;
  double get y => _y;

  bool get isDirty => (_x - _initial.posX).abs() > 0.001 || (_y - _initial.posY).abs() > 0.001;
  bool get isCentered => (_x - SafeBounds.centerX).abs() < 0.005;
  PlayerAppearance get draft => _initial.copyWith(posX: _x, posY: _y);
  String get summary => 'X: ${(_x * 100).round()}% • Y: ${(_y * 100).round()}%';

  void _set(double x, double y) {
    final (cx, cy) = SafeBounds.clamp(x, y, _initial.size);
    _x = SafeBounds.snapX(cx);
    _y = cy;
    notifyListeners();
  }

  /// A nudge smaller than the snap range would never leave the centre, so
  /// steps start from the edge of it.
  void nudge(double dx, double dy) {
    var x = _x;
    if (dx != 0 && isCentered && dx.abs() <= SafeBounds.snapThreshold) {
      x += dx.sign * SafeBounds.snapThreshold;
    }
    _set(x + dx, _y + dy);
  }

  // Drags accumulate unsnapped, otherwise slow ones stick to the centre.
  double _rawX = 0, _rawY = 0;
  void startDrag() {
    _rawX = _x;
    _rawY = _y;
  }

  void drag(Offset delta, Size box) {
    if (box.isEmpty) return;
    _rawX += delta.dx / box.width;
    _rawY += delta.dy / box.height;
    _set(_rawX, _rawY);
  }

  void center() => _set(SafeBounds.centerX, _y);
  void reset() => _set(PlayerAppearance.defaultPosX, PlayerAppearance.defaultPosY);
  void commit() =>
      PlayerAppearanceStore.instance.update((a) => a.copyWith(posX: _x, posY: _y));
}

/// True once the editor may close (saved or discarded).
Future<bool> confirmDiscard(BuildContext context, PositionEditorState state) async {
  if (!state.isDirty) return true;
  final s = S.current;
  final choice = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(s.discardChangesTitle),
      content: Text(s.discardChangesDesc),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: Text(s.keepEditing)),
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.discard)),
        FilledButton(
          autofocus: true, onPressed: () => Navigator.pop(c, true), child: Text(s.save)),
      ],
    ),
  );
  if (choice == true) state.commit();
  return choice != null;
}
