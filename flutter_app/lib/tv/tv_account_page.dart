import 'package:material_ui/material_ui.dart';

import '../core/models/auth.dart';
import '../core/repository/notifications.dart';
import '../core/util/text.dart';
import '../features/account_controller.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import 'tv_notifications_page.dart';
import 'tv_widgets.dart';

class TvAccountPage extends StatefulWidget {
  const TvAccountPage({super.key});

  @override
  State<TvAccountPage> createState() => _TvAccountPageState();
}

class _TvAccountPageState extends State<TvAccountPage> {
  final _c = AccountController();
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  bool _showPassword = false, _asking = false;

  @override
  void initState() {
    super.initState();
    _c.addListener(_askAboutDevices);
  }

  @override
  void dispose() {
    _c.dispose();
    _identifier.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn({bool replace = false}) async {
    if (await _c.signIn(_identifier.text, _password.text, replace: replace) && mounted) {
      _password.clear();
    }
  }

  Future<void> _askAboutDevices() async {
    final limit = _c.deviceLimit;
    if (limit == null || _asking) return;
    _asking = true;
    final s = S.current;
    final replace = await showTvDialog<bool>(context,
      title: s.accountDeviceLimitTitle,
      message: s.accountDeviceLimitDesc(limit.currentCount, limit.limit),
      actions: [(s.cancel, false), (s.accountDeviceLimitConfirm, true)]);
    _asking = false;
    if (!mounted) return;
    replace == true ? await _signIn(replace: true) : _c.dismissDeviceLimit();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _c,
    builder: (context, _) {
      final s = S.current;
      final user = _c.user;
      return SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.accountHeader,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            if (_c.message != null || _c.error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: TvStatus(_c.error ?? _c.message!, ok: _c.error == null)),
            if (user == null) _form(s) else ...[_profile(s, user), _sessions(s)],
          ])));
    });

  Widget _form(S s) => TvPanel(
    title: s.accountSignInTitle, detail: s.accountSignInSubtitle, icon: Icons.person,
    children: [
      Text(s.accountGuestDesc,
        style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
      TvTextField(
        controller: _identifier, hint: s.accountIdentifierHint, icon: Icons.email,
        keyboardType: TextInputType.emailAddress, action: TextInputAction.next,
        autofillHints: const [AutofillHints.username], onChanged: (_) => _c.clearMessages()),
      Row(spacing: 10, children: [
        Expanded(
          child: TvTextField(
            controller: _password, hint: s.accountPasswordHint, icon: Icons.lock,
            obscure: !_showPassword, autofillHints: const [AutofillHints.password],
            onChanged: (_) => _c.clearMessages(), onSubmitted: (_) => _signIn())),
        TvButton(
          label: _showPassword ? s.accountHidePasswordTv : s.accountShowPasswordTv,
          onPressed: () => setState(() => _showPassword = !_showPassword)),
      ]),
      TvButton(
        label: _c.signingIn ? s.accountSigningIn : s.accountSignInBtn,
        style: TvButtonStyle.primary, onPressed: _c.signingIn ? null : _signIn),
    ]);

  Widget _profile(S s, IdlixUser user) => TvPanel(
    title: user.effectiveName, detail: user.email, icon: Icons.account_circle,
    children: [
      Text(
        user.planDisplayLabel ??
            (user.isSubscriberOrPremium ? s.accountTierPremium : s.accountTierFree),
        style: const TextStyle(fontSize: 13, color: AppColors.green)),
      Wrap(spacing: 12, runSpacing: 10, children: [
        ValueListenableBuilder(
          valueListenable: Notifications.instance,
          builder: (context, unread, _) => TvButton(
            label: unread > 0 ? '${s.notifications} ($unread)' : s.notifications,
            icon: Icons.notifications,
            onPressed: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute<void>(builder: (_) => const TvNotificationsPage())))),
        TvButton(
          label: s.accountRefreshBtn, icon: Icons.refresh,
          onPressed: _c.refreshing ? null : _c.refresh),
        TvButton(
          label: s.accountSignOut, icon: Icons.logout, style: TvButtonStyle.primary,
          onPressed: _c.signingOut ? null : _c.signOut),
        TvButton(
          label: s.accountSignOutEverywhere,
          onPressed: _c.signingOut ? null : () => _c.signOut(everywhere: true)),
      ]),
    ]);

  Widget _sessions(S s) => TvPanel(
    title: s.accountActiveSessions, icon: Icons.devices,
    children: [
      Wrap(spacing: 12, runSpacing: 10, children: [
        TvButton(
          label: s.accountLoadSessionsTv, icon: Icons.refresh,
          onPressed: _c.loadingSessions ? null : _c.loadSessions),
        if (_c.sessions.length > 1)
          TvButton(label: s.accountLogoutOthers, onPressed: _c.logoutOthers),
      ]),
      for (final session in _c.sessions)
        Row(spacing: 12, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(session.displayLabel, style: const TextStyle(fontSize: 13)),
              if (session.isCurrent)
                Text(s.accountCurrentDevice,
                  style: const TextStyle(fontSize: 11, color: AppColors.green)),
            ])),
          if (!session.isCurrent && session.sessionHandle.isNotBlank)
            TvButton(
              label: s.accountRevokeSession, compact: true,
              onPressed: () => _c.revoke(session)),
        ]),
    ]);
}
