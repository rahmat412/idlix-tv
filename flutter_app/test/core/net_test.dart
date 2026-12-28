import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/net/cookie_jar.dart';
import 'package:idlix/core/net/dns.dart';

void main() {
  final url = Uri.parse('https://z4.example.com/api/auth/login');

  group('cookies', () {
    test('auth cookies are cleared, the device cookie stays', () {
      final jar = PersistentCookieJar(persist: false)
        ..saveFromResponse(url, [
          'access_token=a; Path=/; HttpOnly; Secure',
          'refresh_token=r; Path=/; Max-Age=3600',
          'did=device; Path=/',
        ]);
      expect(jar.cookiesFor(url), hasLength(3));
      expect(jar.hasAuthCookies(url), isTrue);
      jar.clearAuthCookies();
      expect(jar.headerFor(url), 'did=device');
    });

    test('scoping by domain, path, scheme and expiry', () {
      final jar = PersistentCookieJar(persist: false)
        ..saveFromResponse(url, [
          'parent=1; Domain=.example.com; Path=/',
          'host=1; Path=/',
          'scoped=1; Path=/api',
          'secure=1; Path=/; Secure',
          'gone=1; Path=/; Max-Age=0',
          'evil=1; Domain=other.com; Path=/',
          'tld=1; Domain=com; Path=/',
        ]);
      Set<String> names(String u) =>
          {for (final c in jar.cookiesFor(Uri.parse(u))) c.name};
      expect(names('https://z4.example.com/'), {'parent', 'host', 'secure'});
      expect(names('https://z4.example.com/api/x'), {'parent', 'host', 'secure', 'scoped'});
      expect(names('https://z4.example.com/apix'), isNot(contains('scoped')));
      expect(names('http://z4.example.com/'), {'parent', 'host'});
      expect(names('https://z2.example.com/'), {'parent'});
      expect(names('https://notexample.com/'), isEmpty);
    });

    test('expires dates in both common formats', () {
      final now = DateTime.utc(2026);
      for (final d in ['Wed, 01 Jan 2031 00:00:00 GMT', 'Wed, 01-Jan-2031 00:00:00 GMT']) {
        final c = StoredCookie.parse(url, 'a=b; Expires=$d', now: now)!;
        expect(DateTime.fromMillisecondsSinceEpoch(c.expiresAt).toUtc().year, 2031);
      }
    });
  });

  group('dns', () {
    final a = InternetAddress('1.2.3.4'), b = InternetAddress('5.6.7.8');

    test('codec encodes a query and follows compressed answers', () {
      final q = DnsMessage.encodeQuery('ab.cd');
      expect(q.sublist(12), [2, 97, 98, 2, 99, 100, 0, 0, 1, 0, 1]);
      final reply = Uint8List.fromList([
        0, 0, 0x81, 0x80, 0, 1, 0, 2, 0, 0, 0, 0, ...q.sublist(12),
        0xC0, 12, 0, 5, 0, 1, 0, 0, 0, 60, 0, 2, 0xC0, 12, // CNAME is skipped
        0xC0, 12, 0, 1, 0, 1, 0, 0, 0, 60, 0, 4, 1, 2, 3, 4,
      ]);
      expect(DnsMessage.decodeAddresses(reply), [a]);
      expect(DnsMessage.decodeAddresses(reply.sublist(0, 40)), isEmpty);
      reply[3] = 0x83; // NXDOMAIN
      expect(DnsMessage.decodeAddresses(reply), isEmpty);
    });

    test('caches for ten minutes', () async {
      var calls = 0;
      var now = DateTime(2026);
      final dns = DnsResolver(
        doh: (_, _) async => [if (++calls > 0) a], system: (_) async => [b], clock: () => now);
      await dns.lookup('h');
      expect(await dns.lookup('h'), [a]);
      expect(calls, 1);
      now = now.add(const Duration(minutes: 11));
      await dns.lookup('h');
      expect(calls, 2);
    });

    test('two failures switch to system DNS for two minutes', () async {
      var calls = 0;
      var now = DateTime(2026);
      final dns = DnsResolver(
        doh: (_, _) async {
          calls++;
          throw const SocketException('blocked');
        },
        system: (_) async => [b], clock: () => now);
      expect(await dns.lookup('h1'), [b]);
      await dns.lookup('h2');
      await dns.lookup('h3');
      expect(calls, 2);
      now = now.add(const Duration(minutes: 3));
      await dns.lookup('h4');
      expect(calls, 3);
    });

    test('literals and localhost skip DNS', () async {
      final dns = DnsResolver(doh: (_, _) => fail('no'), system: (_) => fail('no'));
      expect(await dns.lookup('1.2.3.4'), [a]);
      expect((await dns.lookup('localhost')).single.isLoopback, isTrue);
    });
  });
}
