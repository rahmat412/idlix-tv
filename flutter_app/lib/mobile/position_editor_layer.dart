import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:fullscreen_window/fullscreen_window.dart';
import 'package:material_ui/material_ui.dart';

import '../core/store/player_appearance_store.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import '../ui/position_editor.dart';
import '../ui/subtitle_overlay.dart';
import 'appearance_controls.dart';

/// Drag-to-place subtitle editor. Transparent, so it works over a playing
/// video as well as on [PositionEditorPage].
class PositionEditorLayer extends StatefulWidget {
  const PositionEditorLayer({super.key, required this.onClose});
  final VoidCallback onClose;

  @override
  State<PositionEditorLayer> createState() => _PositionEditorLayerState();
}

class _PositionEditorLayerState extends State<PositionEditorLayer> {
  final _state = PositionEditorState();
  static const _step = 0.01;

  Future<void> _close() async {
    if (await confirmDiscard(context, _state) && mounted) widget.onClose();
  }

  @override
  void dispose() {
    _state.dispose();
    super.dispose();
  }

  Widget _nudge(IconData icon, double dx, double dy) => IconButton(
    visualDensity: VisualDensity.compact,
    onPressed: () => _state.nudge(dx, dy),
    icon: Icon(icon));

  @override
  Widget build(BuildContext context) {
    final s = S.current;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _close();
      },
      child: Material(
        color: Colors.black26,
        child: ListenableBuilder(
          listenable: _state,
          builder: (context, _) => LayoutBuilder(
            builder: (context, box) => Stack(fit: StackFit.expand, children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanStart: (_) => _state.startDrag(),
                onPanUpdate: (d) => _state.drag(d.delta, box.biggest),
                child: SubtitleOverlay(cues: SubtitleOverlay.sample, appearance: _state.draft),
              ),
              Align(
                alignment: Alignment.topCenter,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.surface.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(12)),
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        children: [
                          IconButton(
                            tooltip: s.back,
                            onPressed: _close,
                            icon: const Icon(Icons.arrow_back)),
                          Text(_state.summary,
                            style: TextStyle(
                              fontSize: 12,
                              color: _state.isCentered ? AppColors.green : AppColors.textMuted)),
                          _nudge(Icons.keyboard_arrow_left, -_step, 0),
                          _nudge(Icons.keyboard_arrow_up, 0, -_step),
                          _nudge(Icons.keyboard_arrow_down, 0, _step),
                          _nudge(Icons.keyboard_arrow_right, _step, 0),
                          IconButton(
                            onPressed: _state.center,
                            icon: const Icon(Icons.center_focus_strong)),
                          TextButton(onPressed: _state.reset, child: Text(s.reset)),
                          FilledButton(
                            onPressed: () {
                              _state.commit();
                              widget.onClose();
                            },
                            child: Text(s.save)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The editor opened from Settings, against a sample frame.
class PositionEditorPage extends StatefulWidget {
  const PositionEditorPage({super.key});

  @override
  State<PositionEditorPage> createState() => _PositionEditorPageState();
}

class _PositionEditorPageState extends State<PositionEditorPage> {
  @override
  void initState() {
    super.initState();
    enterFullscreen();
  }

  @override
  void dispose() {
    exitFullscreen();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Color(PlayerAppearanceStore.instance.value.backgroundColor),
    body: Stack(fit: StackFit.expand, children: [
      const VideoFrameHint(),
      Builder(builder: (context) => PositionEditorLayer(onClose: () {
        // The layer's PopScope blocks pop(); removing the route bypasses it.
        Navigator.of(context).removeRoute(ModalRoute.of(context)!);
      })),
    ]),
  );
}

const _window = MethodChannel('idlix/window');

/// Desktops make the window fullscreen; phones hide the bars and turn.
bool _windowFullscreen(bool on) {
  if (Platform.isMacOS) {
    unawaited(_window.invokeMethod('setFullscreen', on));
  } else if (Platform.isWindows || Platform.isLinux) {
    unawaited(FullScreenWindow.setFullScreen(on));
  } else {
    return false;
  }
  return true;
}

void enterFullscreen() {
  if (_windowFullscreen(true)) return;
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  SystemChrome.setPreferredOrientations(
    const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
}

void exitFullscreen() {
  if (_windowFullscreen(false)) return;
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
}
