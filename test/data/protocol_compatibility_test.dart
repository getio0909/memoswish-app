import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/api_repositories.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';

import '../support/fakes.dart';

class _ProtocolApi extends MemoswishApi {
  _ProtocolApi(this.version) : super(baseUrl: 'http://127.0.0.1:8787');

  final String version;

  @override
  Future<ServerInfo> serverInfo() async {
    final json = loadFixture('server-info.json');
    json['protocol_version'] = version;
    return ServerInfo.fromJson(json);
  }
}

void main() {
  test('access inventory requires the integrated CP3 minor', () {
    for (final version in ['2.16.0', '2.17.0', '2.18.0', '2.19.0', '2.20.0', '3.0.0']) {
      final info = ServerInfo.fromJson({...loadFixture('server-info.json'), 'protocol_version': version});
      expect(info.supportsAccessInventory, version == '2.19.0' || version == '2.20.0', reason: version);
    }
  });
  test('password lifecycle capability starts at integrated minor 2.15', () {
    for (final version in ['2.13.0', '2.14.0', '2.15.0', '2.16.0', '3.0.0']) {
      final info = ServerInfo.fromJson({...loadFixture('server-info.json'), 'protocol_version': version});
      expect(info.supportsPasswordLifecycle, version == '2.15.0' || version == '2.16.0', reason: version);
    }
  });

  test('accepts protocol 2 and rejects legacy or future major versions', () async {
    for (final version in ['1.1.0', '2.0.0', '2.1.0', '2.2.0', '2.3.0', '3.0.0']) {
      final repo = ApiAuthRepository(
        factory: (url, {accessToken, mode = ConnectionMode.selfHosted}) => _ProtocolApi(version),
      );
      if (version.startsWith('2.')) {
        expect((await repo.fetchServerInfo('http://127.0.0.1:8787')).protocolMajor, 2);
      } else {
        await expectLater(repo.fetchServerInfo('http://127.0.0.1:8787'), throwsA(isA<IncompatibleServerException>()));
      }
    }
  });
}
