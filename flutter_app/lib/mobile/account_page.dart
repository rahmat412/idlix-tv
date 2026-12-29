import 'package:material_ui/material_ui.dart';

import '../core/models/auth.dart';
import '../core/store/auth_session_store.dart';
import '../core/util/text.dart';
import '../features/account_controller.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';

/// Offers to sign in when there is no account yet.
Future<bool> signedIn(
  BuildContext context, {required String title, required String message}) async {
  if (AuthSessionStore.instance.isAuthenticated) return true;
  final s = S.current;
  final signIn = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: Text(s.cancel)),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(s.accountSignInBtn)),
      ]));
  if (signIn != true || !context.mounted) return false;
  await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const AccountPage()));
  return AuthSessionStore.instance.isAuthenticated;
}

class AccountPage extends StatefulWidget {
  const AccountPage({super.key});

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  final _c = AccountController();
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  bool _showPassword = false;
  bool _asking = false;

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
    FocusScope.of(context).unfocus();
    if (await _c.signIn(_identifier.text, _password.text, replace: replace) && mounted) {
      _password.clear();
    }
  }

  Future<void> _askAboutDevices() async {
    final limit = _c.deviceLimit;
    if (limit == null || _asking) return;
    _asking = true;
    final s = S.current;
    final replace = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(s.accountDeviceLimitTitle),
        content: Text(s.accountDeviceLimitDesc(limit.currentCount, limit.limit)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(s.cancel)),
          FilledButton(
            onPressed: () => Navigator.pop(c, true), child: Text(s.accountDeviceLimitConfirm)),
        ]));
    _asking = false;
    if (!mounted) return;
    replace == true ? await _signIn(replace: true) : _c.dismissDeviceLimit();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(S.current.accountHeader)),
    body: ListenableBuilder(
      listenable: _c,
      builder: (context, _) {
        final user = _c.user;
        return ListView(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom),
          children: [
            if (_c.message != null) _banner(_c.message!, ok: true),
            if (_c.error != null) _banner(_c.error!, ok: false),
            if (user == null)
              _form()
            else ...[
              _profile(user),
              const SizedBox(height: 16),
              _sessions(),
            ],
          ]);
      }));

  Widget _banner(String text, {required bool ok}) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: ok ? const Color(0xFF1B3A20) : const Color(0xFF3E1418),
      borderRadius: BorderRadius.circular(10)),
    child: Row(spacing: 10, children: [
      Icon(ok ? Icons.check_circle : Icons.error,
        color: ok ? AppColors.green : AppColors.red, size: 20),
      Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
    ]));

  Widget _form() {
    final s = S.current;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Text(s.accountSignInTitle,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              Text(s.accountGuestDesc,
                style: const TextStyle(fontSize: 12, color: AppColors.textDim)),
              TextField(
                controller: _identifier,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                autofillHints: const [AutofillHints.username],
                onChanged: (_) => _c.clearMessages(),
                decoration: InputDecoration(labelText: s.accountIdentifierLabel)),
              TextField(
                controller: _password,
                obscureText: !_showPassword,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.password],
                onChanged: (_) => _c.clearMessages(),
                onSubmitted: (_) => _signIn(),
                decoration: InputDecoration(
                  labelText: s.accountPasswordLabel,
                  suffixIcon: IconButton(
                    tooltip: _showPassword ? s.accountHidePassword : s.accountShowPassword,
                    onPressed: () => setState(() => _showPassword = !_showPassword),
                    icon: Icon(_showPassword ? Icons.visibility_off : Icons.visibility)))),
              FilledButton(
                onPressed: _c.signingIn ? null : _signIn,
                child: Text(_c.signingIn ? s.accountSigningIn : s.accountSignInBtn)),
            ]))));
  }

  Widget _profile(IdlixUser user) {
    final s = S.current;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(spacing: 14, children: [
          Row(spacing: 14, children: [
            CircleAvatar(
              radius: 24, backgroundColor: AppColors.red,
              child: Text(user.effectiveName.characters.first.toUpperCase(),
                style: const TextStyle(
                  fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white))),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(user.effectiveName,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                if (user.email.isNotBlank)
                  Text(user.email!,
                    style: const TextStyle(fontSize: 12, color: AppColors.textDim)),
                Text(
                  user.planDisplayLabel ??
                      (user.isSubscriberOrPremium ? s.accountTierPremium : s.accountTierFree),
                  style: const TextStyle(fontSize: 12, color: AppColors.green)),
              ])),
          ]),
          Row(spacing: 8, children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _c.refreshing ? null : _c.refresh,
                child: Text(s.accountRefreshBtn, maxLines: 1, overflow: TextOverflow.ellipsis))),
            Expanded(
              child: FilledButton(
                onPressed: _c.signingOut ? null : _c.signOut,
                child: Text(s.accountSignOut, maxLines: 1, overflow: TextOverflow.ellipsis))),
          ]),
          TextButton(
            onPressed: _c.signingOut ? null : () => _c.signOut(everywhere: true),
            child: Text(s.accountSignOutEverywhere, style: const TextStyle(fontSize: 12))),
        ])));
  }

  Widget _sessions() {
    final s = S.current;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Text(s.accountActiveSessions,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold))),
            TextButton(
              onPressed: _c.loadingSessions ? null : _c.loadSessions,
              child: Text(s.accountLoadSessions,
                style: const TextStyle(fontSize: 12, color: AppColors.red))),
          ]),
          for (final session in _c.sessions)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(session.displayLabel, style: const TextStyle(fontSize: 13)),
              subtitle: session.isCurrent
                  ? Text(s.accountCurrentDevice,
                      style: const TextStyle(fontSize: 11, color: AppColors.green))
                  : null,
              trailing: session.isCurrent || session.sessionHandle.isBlank
                  ? null
                  : TextButton(
                      onPressed: () => _c.revoke(session),
                      child: Text(s.accountRevokeSession,
                        style: const TextStyle(fontSize: 12, color: AppColors.red)))),
          if (_c.sessions.length > 1)
            OutlinedButton(onPressed: _c.logoutOthers, child: Text(s.accountLogoutOthers)),
        ])));
  }
}
