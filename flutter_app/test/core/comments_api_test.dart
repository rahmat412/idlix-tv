import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/models/auth.dart';
import 'package:idlix/core/models/comment.dart';
import 'package:idlix/core/net/api_client.dart';
import 'package:idlix/core/repository/idlix_repository.dart';
import 'package:idlix/core/store/auth_session_store.dart';

import '../local_server.dart';
import '../support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('comments are written as the website does it', () async {
    await resetStores();
    AuthSessionStore.instance.setAuthenticated(
      const IdlixUser(id: 'me', username: 'me', displayName: 'Me'));
    addTearDown(AuthSessionStore.instance.setGuest);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final requests = <String>[];
    final answers = <(int, Object)>[
      (200, <String, Object>{}),
      (201, {'comment': {'id': 'n1', 'isHeld': true, 'rating': null}}),
      (201, {'id': 'n2', 'parentId': 'r'}),
      (200, <String, Object>{}),
      (200, <String, Object>{}),
      (429, {'error': 'Too fast'}),
    ];
    server.listen((r) async {
      requests.add('${r.method} ${r.uri} ${await utf8.decodeStream(r)}'.trim());
      final (status, body) = answers.removeAt(0);
      r.response
        ..statusCode = status
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(body));
      await r.response.close();
    });
    final before = HttpOverrides.current;
    HttpOverrides.global = ToLocalServer(server.port);
    addTearDown(() {
      HttpOverrides.global = before;
      return server.close(force: true);
    });
    await ApiClient.instance.init(userAgent: 'test');

    final repo = IdlixRepository.instance;
    await repo.likeComment('c', liked: false);
    final held = await repo.postComment(type: 'movie', id: 'm', text: 'Hi', rating: 7);
    expect((held.id, held.author, held.userId, held.text, held.rating, held.waiting),
      ('n1', 'Me', 'me', 'Hi', 7, true));
    final answer = await repo.postComment(
      type: 'movie', id: 'm', text: 'Yes', replyTo: const Comment(id: 'r', author: 'Bob'),
      nested: true);
    expect((answer.id, answer.replyTo), ('n2', 'Bob'));
    await repo.editComment('n1', 'Hey');
    await repo.deleteComment('n1');
    await expectLater(repo.likeComment('c', liked: true), throwsA(
      isA<HttpStatusException>().having((e) => e.context, 'context', 'Too fast')));
    expect(requests, [
      'POST /api/comments/c/vote {"value":0}',
      'POST /api/comments {"targetType":"movie","targetId":"m","content":"Hi","rating":7}',
      'POST /api/comments {"targetType":"movie","targetId":"m","parentId":"r",'
          '"content":"Yes","replyToName":"Bob"}',
      'PATCH /api/comments/n1 {"content":"Hey"}',
      'DELETE /api/comments/n1',
      'POST /api/comments/c/vote {"value":1}',
    ]);
  });
}
