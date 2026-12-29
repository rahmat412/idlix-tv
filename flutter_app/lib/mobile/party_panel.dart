import 'package:material_ui/material_ui.dart';

import '../core/models/watch_party.dart';
import '../l10n/strings.dart';
import '../playback/party_talk.dart';
import '../ui/app_colors.dart';
import '../ui/avatar.dart';
import '../ui/party_chat.dart';

/// The chat of a room, and the people in it.
class PartyPanel extends StatelessWidget {
  const PartyPanel(this.talk, {
    super.key, required this.room, required this.draft, required this.note,
    this.showTabs = true,
  });
  final PartyTalk talk;
  final PartyRoom? room;

  /// Kept by the page, so that it is still there after a while in fullscreen.
  final TextEditingController draft;

  /// Who decides what is played.
  final String note;
  final bool showTabs;

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: ListenableBuilder(
      listenable: talk,
      builder: (context, _) => Column(children: [
        if (showTabs)
          TabBar(dividerColor: AppColors.surfaceVariant, tabs: [
            Tab(text: S.current.chat, height: 40),
            Tab(text: S.current.peopleIn(talk.count), height: 40),
          ]),
        Expanded(
          key: const ValueKey('pages'),
          child: TabBarView(children: [
            Column(children: [
              Expanded(child: _messages()),
              _Writer(talk, draft),
            ]),
            _people(),
          ])),
      ])));

  bool _isHost(PartyPerson person) => person.id.isNotEmpty && person.id == room?.hostId;

  Widget _messages() {
    const muted = TextStyle(fontSize: 12, color: AppColors.textDim);
    final messages = talk.messages;
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      itemCount: messages.length + 1,
      itemBuilder: (_, i) {
        if (i == messages.length) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(messages.isEmpty ? '$note\n${S.current.noMessages}' : note,
              textAlign: TextAlign.center, style: muted));
        }
        final message = messages[messages.length - 1 - i];
        return PartyMessageView(message,
          key: ValueKey(message.key), byHost: _isHost(message.author),
          onRetry: () => talk.sayAgain(message));
      });
  }

  Widget _people() {
    final s = S.current, people = talk.people;
    final missing = talk.count - people.length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      children: [
        for (final person in people)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(spacing: 10, children: [
              Avatar(person.name, url: person.avatarUrl, size: 28),
              Flexible(
                child: Text(person.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
              if (_isHost(person))
                Text(s.hostLabel, style: const TextStyle(fontSize: 12, color: AppColors.red)),
            ])),
        if (missing > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(s.morePeople(missing),
              style: const TextStyle(fontSize: 13, color: AppColors.textMuted))),
      ]);
  }
}

class _Writer extends StatefulWidget {
  const _Writer(this.talk, this.draft);
  final PartyTalk talk;
  final TextEditingController draft;

  @override
  State<_Writer> createState() => _WriterState();
}

class _WriterState extends State<_Writer> {
  void _send() {
    if (widget.draft.text.trim().isEmpty) return;
    widget.talk.say(widget.draft.text);
    widget.draft.clear();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 8),
      child: Row(children: [
        Expanded(
          child: TextField(
            controller: widget.draft,
            minLines: 1,
            maxLines: 3,
            maxLength: PartyTalk.maxLength,
            keyboardType: TextInputType.text,
            textInputAction: TextInputAction.send,
            textCapitalization: TextCapitalization.sentences,
            // Keeps the keyboard open for the next message.
            onEditingComplete: _send,
            decoration: InputDecoration(
              hintText: S.current.chatHint, counterText: '', isDense: true))),
        ValueListenableBuilder(
          valueListenable: widget.draft,
          builder: (_, value, _) => IconButton(
            tooltip: S.current.send, color: AppColors.red,
            onPressed: value.text.trim().isEmpty ? null : _send,
            icon: const Icon(Icons.send))),
      ])));
}
