import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../playback/player_engine.dart';
import '../playback/tv_sender.dart';
import '../ui/app_colors.dart';
import 'player_sheets.dart';

typedef TvSend = Future<TvSendResult> Function({
  required String address,
  required String code,
  required String url,
  required String title,
});

/// Asks for the address and code shown on the TV, sends the video there and
/// pauses it here.
Future<void> showSendToTv(
  BuildContext context,
  PlayerEngine engine, {
  required String title,
  TvSend send = TvSender.send,
}) async {
  final url = engine.session.stream?.hlsMasterUrl;
  if (!TvSender.canSend(url)) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final sent = await showPlayerPanel<bool>(
    context, (_) => _SendToTvForm(url: url!, title: title, send: send));
  if (sent != true) return;
  await engine.pause();
  messenger?.showSnackBar(SnackBar(content: Text(S.current.sentToTv)));
}

class _SendToTvForm extends StatefulWidget {
  const _SendToTvForm({required this.url, required this.title, required this.send});
  final String url, title;
  final TvSend send;

  @override
  State<_SendToTvForm> createState() => _SendToTvFormState();
}

class _SendToTvFormState extends State<_SendToTvForm> {
  final _address = TextEditingController(text: TvSender.lastAddress);
  final _code = TextEditingController();
  String? _addressError, _codeError, _error;
  bool _sending = false;

  @override
  void dispose() {
    _address.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_sending) return;
    final s = S.current;
    setState(() {
      _error = null;
      _addressError = TvSender.parseAddress(_address.text) == null ? s.tvAddressInvalid : null;
      _codeError = TvSender.isCode(_code.text) ? null : s.tvCodeInvalid;
      _sending = _addressError == null && _codeError == null;
    });
    if (!_sending) return;
    final result = await widget.send(
      address: _address.text, code: _code.text, url: widget.url, title: widget.title);
    if (!mounted) return;
    if (result == TvSendResult.sent) return Navigator.pop(context, true);
    setState(() {
      _sending = false;
      switch (result) {
        case TvSendResult.wrongCode:
          _codeError = s.tvCodeWrong;
        case TvSendResult.unreachable:
          _error = s.tvUnreachable;
        case _:
          _error = s.tvRefused;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = S.current;
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: 20),
      children: [
        SheetHeader(s.sendToTv),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [
            Text(s.sendToTvHint, style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
            TextField(
              controller: _address,
              autofocus: _address.text.isEmpty,
              keyboardType: TextInputType.datetime,
              textInputAction: TextInputAction.next,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,:]'))],
              onChanged: (_) => setState(() => _addressError = _error = null),
              decoration: InputDecoration(
                labelText: s.tvAddress, hintText: '192.168.1.20', errorText: _addressError),
            ),
            TextField(
              controller: _code,
              autofocus: _address.text.isNotEmpty,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
              onChanged: (_) => setState(() => _codeError = _error = null),
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(labelText: s.tvCode, errorText: _codeError),
            ),
            if (_error != null)
              Text(_error!, style: const TextStyle(fontSize: 13, color: AppColors.red)),
            FilledButton(
              onPressed: _sending ? null : _submit,
              child: _sending
                  ? const SizedBox.square(
                      dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(s.sendToTv),
            ),
          ]),
        ),
      ],
    );
  }
}
