import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';

import '../support/fakes.dart';

void main() {
  AccountScope scope(String server, {String tenant = 'tenant', String user = 'user'}) =>
      AccountScope(server: server, tenantId: tenant, userId: user);

  test('canonical endpoint identity preserves scheme, port and deployment path', () {
    expect(scope(' HTTPS://EXAMPLE.COM:443/api/// '), scope('https://example.com/api'));
    expect(scope('EXAMPLE.COM:80/'), scope('https://example.com:80'));
    for (final server in [
      'http://example.com/api',
      'https://example.com:8443/api',
      'https://example.com/API',
      'https://example.com/other',
      'https://alias.example/api',
    ]) {
      expect(scope(server), isNot(scope('https://example.com/api')));
    }
    expect(scope('http://[::1]:80/'), scope('http://[::1]'));
  });

  test('infers schemes from local address ranges and literal host names without lookup', () {
    for (final host in [
      '127.255.1.2',
      '${10}.0.2.2:8787',
      '${172}.16.0.0',
      '${172}.31.255.255',
      '${192}.168.255.1',
      '169.254.0.1',
      '100.64.0.0',
      '100.127.255.255:443',
      'LOCALHOST.:8787',
      ['Desk', 'LOCAL', ''].join('.'),
      '[::1]:8787',
      '0:0:0:0:0:0:0:1',
      ['FE80', '', 'abcd'].join(':'),
      ['[FEBF', '', '1]', '443'].join(':'),
      ['FC00', '', '1'].join(':'),
      ['[fdff', '', '1]'].join(':'),
    ]) {
      final uri = Uri.parse(AccountScope.canonicalServer(host));
      expect(uri.scheme, 'http', reason: host);
      expect(AccountScope.allowsCredentialTransport(uri.replace(scheme: 'http')), true, reason: host);
    }
    for (final host in [
      'example.org:80',
      'localhost.example',
      ['desk', 'local', 'example', ''].join('.'),
      'printer',
      'local',
      '172.15.255.255',
      '172.32.0.0',
      '100.63.255.255',
      '100.128.0.0',
      '169.255.0.1',
      '192.169.0.1',
      '128.0.0.1',
      '[2001:db8::1]:80',
      '2001:db8::1',
      'fec0::1',
      '::',
    ]) {
      final uri = Uri.parse(AccountScope.canonicalServer(host));
      expect(uri.scheme, 'https', reason: host);
      expect(AccountScope.allowsCredentialTransport(uri.replace(scheme: 'http')), false, reason: host);
    }
    expect(AccountScope.canonicalServer('127.0.0.1.:8787'), 'https://127.0.0.1.:8787');
    expect(AccountScope.canonicalServer('::1/api'), 'http://[::1]/api');
    expect(AccountScope.canonicalServer('[2001:db8::1]:80/api'), 'https://[2001:db8::1]:80/api');
    expect(AccountScope.canonicalServer('http://REMOTE.example/'), 'http://remote.example');
    expect(AccountScope.canonicalServer('https://LOCALHOST/'), 'https://localhost');
  });

  test('rejects credentials, queries, fragments and ambiguous endpoints', () {
    for (final server in [
      '',
      'https://u:p@example.com',
      'u:p@localhost:8787',
      'u@[::1]:8787',
      'https://example.com?q=1',
      'https://example.com#secret',
      Uri.file('/tmp').toString(),
      'https:///path',
      r'https://example.com\private',
      'https://example.com/a%2fb',
      'https://example.com/a/../b',
    ]) {
      expect(() => scope(server), throwsFormatException, reason: server);
    }
    expect(() => scope('https://example.com', tenant: ' '), throwsFormatException);
    expect(() => scope('https://example.com', user: ''), throwsFormatException);
  });

  test('identity is structured, tenant-aware and excludes mutable session metadata', () {
    expect(
      scope('https://example.com', tenant: 'a:b', user: 'c'),
      isNot(scope('https://example.com', tenant: 'a', user: 'b:c')),
    );
    expect(scope('https://example.com', tenant: 't2'), isNot(scope('https://example.com')));
    final info = ServerInfo.fromJson({...loadFixture('server-info.json'), 'mode': 'multi_tenant'});
    Session session(String token, {UserProfile? user}) => Session(
      mode: ConnectionMode.selfHosted,
      baseUrl: 'https://example.com',
      serverInfo: info,
      accessToken: token,
      user: user ?? const UserProfile(userId: 'u', tenantId: 't', displayName: 'name', role: 'owner'),
    );
    expect(AccountScope.fromSession(session('old')), AccountScope.fromSession(session('new')));
    expect(
      AccountScope.fromSession(
        session(
          'new',
          user: const UserProfile(userId: 'u', tenantId: 'other', displayName: 'new name', role: 'member'),
        ),
      ),
      isNot(AccountScope.fromSession(session('old'))),
    );
    expect(
      () => AccountScope.fromSession(
        Session(mode: ConnectionMode.cloud, baseUrl: 'https://example.com', serverInfo: info),
      ),
      throwsFormatException,
    );
    expect(() => AccountScope.fromSession(session('')), throwsFormatException);
  });

  test('single-user, authenticated, demo and disconnected have explicit separate identities', () {
    final info = ServerInfo.fromJson(loadFixture('server-info.json'));
    final local = AccountScope.fromSession(
      Session(mode: ConnectionMode.selfHosted, baseUrl: 'https://example.com', serverInfo: info),
    );
    expect(local.kind, 'single-user');
    expect(local, isNot(scope('https://example.com', tenant: 'local', user: 'local')));
    expect(
      AccountScope.fromSession(Session(mode: ConnectionMode.demo, baseUrl: '', serverInfo: info)),
      const AccountScope.demo(),
    );
    expect(local, isNot(const AccountScope.demo()));
  });
}
