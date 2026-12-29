import 'package:material_ui/material_ui.dart';

import '../core/update/release_ini.dart';
import '../core/update/update_manager.dart';
import '../features/settings_controller.dart';
import '../l10n/strings.dart';
import 'app_colors.dart';

/// A button for a phone or for a remote.
typedef UpdateButton =
    Widget Function(String label, VoidCallback onPressed, {required bool primary});

/// Offers the update that was found and follows it until it is installed.
Future<void> showUpdate(BuildContext context, UpdateButton button) => showDialog<void>(
  context: context, builder: (_) => _UpdateDialog(button));

class _UpdateDialog extends StatelessWidget {
  const _UpdateDialog(this.button);
  final UpdateButton button;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: UpdateManager.instance,
    builder: (context, state, _) {
      final s = S.current, m = UpdateManager.instance;
      final version = switch (state) {
        UpdateAvailable(:final release) || UpdateDownloading(:final release) ||
        UpdateInstalling(:final release) => release.version,
        UpdateFailed(:final release) => release?.version,
        _ => null,
      };
      final failed = state is UpdateFailed;
      return AlertDialog(
        constraints: const BoxConstraints(maxWidth: 480),
        title: Text(s.updateTitle(version ?? '')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: switch (state) {
            UpdateDownloading(:final percent, :final total) => [
              Text(s.updateDownloading(percent)),
              LinearProgressIndicator(
                value: total > 0 ? percent / 100 : null,
                color: AppColors.red, backgroundColor: AppColors.surfaceVariant),
            ],
            UpdateInstalling() => [Text(s.updateInstalling)],
            UpdateFailed() => [
              Text(updateErrorText(state), style: const TextStyle(color: AppColors.red)),
            ],
            _ => [Text(_info(s, m.platform))],
          }),
        actions: [
          // Goes on by itself; the settings show how far it is.
          if (state is UpdateDownloading)
            button(s.hide, () => Navigator.pop(context), primary: true)
          else
            button(s.updateLater, () => Navigator.pop(context), primary: false),
          if (failed && m.platform != AppPlatform.tv)
            button(s.downloadPage, m.openDownloadPage, primary: false),
          if (state is! UpdateDownloading)
            button(
              failed || state is UpdateInstalling
                  ? s.retry
                  : m.canInstall ? s.updateNow : s.downloadPage,
              m.install, primary: true),
        ]);
    });

  static String _info(S s, AppPlatform platform) => switch (platform) {
    AppPlatform.windows || AppPlatform.linux => s.updateInfoRestart,
    AppPlatform.macos => s.updateInfoMac,
    AppPlatform.ios => s.updateInfoPage,
    AppPlatform.tv || AppPlatform.mobile => s.updateInfo,
  };
}
