import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/data/cache/asset_disk_cache.dart';
import 'package:memoswish/domain/domain.dart';

class ScriptAdapter implements HttpClientAdapter {
  ScriptAdapter(this.respond);
  final ResponseBody Function(RequestOptions) respond;
  final requests = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? stream, Future<void>? cancel) async {
    requests.add(options);
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

class BytesApi extends MemoswishApi {
  BytesApi() : super(baseUrl: 'https://learn.example');
  List<int> bytes = [1, 2, 3];
  int calls = 0;
  Completer<void>? barrier;
  bool fail = false;
  @override
  Future<void> download(Uri url, String savePath, {int? expectedBytes}) async {
    calls++;
    if (barrier != null) await barrier!.future;
    await File(savePath).writeAsBytes(bytes);
    if (fail) throw const FormatException('Injected download failure');
  }
}

AssetRef reference({String? digest, String key = 'tenants/t/image.png', int bytes = 3}) => AssetRef(
  key: key,
  url: '/assets/$key',
  mime: 'image/png',
  bytes: bytes,
  sha256: digest ?? sha256.convert([1, 2, 3]).toString(),
);

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ltk-asset-security-');
  });
  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('exact origin and API base path are required for credentials', () {
    final api = MemoswishApi(baseUrl: 'https://api.example/prefix', accessToken: 'APP_SENTINEL');
    expect(api.resolve('/assets/a').toString(), 'https://api.example/prefix/assets/a');
    for (final url in [
      'https://foreign.example/prefix/assets/a',
      'https://sub.api.example/prefix/assets/a',
      'https://api.example:444/prefix/assets/a',
      'http://api.example/prefix/assets/a',
      'https://api.example/assets/a',
      'https://api.example/prefix/v1/me',
    ]) {
      expect(api.assetHeaders(Uri.parse(url)), isEmpty, reason: url);
    }
    expect(
      api.assetHeaders(Uri.parse('https://API.example:443/prefix/assets/a'))['Authorization'],
      'Bearer APP_SENTINEL',
    );
    for (final bad in [
      '//evil.example/a',
      'https://user:pass@api.example/a',
      'file:///etc/passwd',
      'https://api.example/a%2fb',
      '/assets/../secret',
      '/a\\b',
    ]) {
      expect(() => api.resolve(bad), throwsFormatException, reason: bad);
    }
  });

  test('server speech cache follows the advertised configuration online and remembers it offline', () async {
    final firstConfiguration = 'a' * 64;
    final secondConfiguration = 'b' * 64;
    String? identity = firstConfiguration;
    DioExceptionType? discoveryError;
    var discoveryStatus = 200;
    final path = '/v1/cards/example/pronunciation/1/${'c' * 64}';
    AssetRef audioRef(int byte) {
      final digest = sha256.convert(List<int>.filled(48, byte)).toString();
      return AssetRef(key: '$digest.wav', url: '$path/$digest.wav', mime: 'audio/wav', bytes: 48, sha256: digest);
    }

    final first = audioRef(0);
    final second = audioRef(1);
    final jsonAdapter = ScriptAdapter((options) {
      if (options.uri.path == '/study/v1/server-info') {
        if (discoveryError != null) throw DioException(requestOptions: options, type: discoveryError);
        if (discoveryStatus != 200) return ResponseBody.fromString('Temporary failure', discoveryStatus);
        return ResponseBody.fromString(
          jsonEncode({
            'name': 'Memoswish',
            'version': '1',
            'protocol_version': '2.33.0',
            'mode': 'multi_tenant',
            'registration_open': true,
            'tts_engines': [],
            'features': [
              if (identity != null) ...[serverPronunciationCapability, 'server-pronunciation-config-v1:$identity'],
            ],
          }),
          200,
        );
      }
      expect(options.method, 'POST');
      expect(options.uri.path, '/study$path');
      expect(options.headers['x-memoswish-speech-config'], identity);
      return ResponseBody.fromString(
        jsonEncode({'audio': (identity == firstConfiguration ? first : second).toJson()}),
        200,
      );
    });
    final audioAdapter = ScriptAdapter((options) {
      final original = options.uri.path == '/study${first.url}';
      expect(options.uri.path, '/study${(original ? first : second).url}');
      expect(options.headers['Authorization'], 'Bearer TEST_TOKEN');
      return ResponseBody.fromBytes(List<int>.filled(48, original ? 0 : 1), 200);
    });
    final api = MemoswishApi(
      baseUrl: 'https://example.com/study',
      accessToken: 'TEST_TOKEN',
      dio: Dio()..httpClientAdapter = jsonAdapter,
      assetDio: Dio()..httpClientAdapter = audioAdapter,
    );
    final cache = AssetDiskCache(api: api, directory: dir);
    final (identity: originalIdentity, online: discoveredOnline) = await cache.serverPronunciationConfiguration();
    expect((originalIdentity, discoveredOnline), (firstConfiguration, true));
    final result = await cache.fetchServerPronunciation(
      path,
      configuration: originalIdentity!,
      generate: true,
      cancelled: () => false,
    );
    expect(result?.sha256, first.sha256);
    identity = secondConfiguration;
    final changed = await cache.serverPronunciationConfiguration();
    expect(changed.identity, secondConfiguration);
    expect(await cache.cachedServerPronunciation(path, configuration: changed.identity!), isNull);
    final updated = await cache.fetchServerPronunciation(
      path,
      configuration: changed.identity!,
      generate: true,
      cancelled: () => false,
    );
    expect(updated?.sha256, second.sha256);
    await cache.retire();
    final reopened = AssetDiskCache(api: api, directory: dir);
    for (final failure in [
      503,
      502,
      504,
      500,
      429,
      408,
      DioExceptionType.connectionError,
      DioExceptionType.receiveTimeout,
    ]) {
      discoveryStatus = failure is int ? failure : 200;
      discoveryError = failure is DioExceptionType ? failure : null;
      final lastKnown = await reopened.serverPronunciationConfiguration();
      expect(lastKnown, (identity: secondConfiguration, online: false), reason: failure.toString());
      final cached = await reopened.cachedServerPronunciation(path, configuration: lastKnown.identity!);
      expect(cached?.sha256, second.sha256, reason: failure.toString());
      expect(reopened.cachedPath(second.sha256), isNotNull, reason: failure.toString());
    }
    discoveryStatus = 200;
    discoveryError = null;
    identity = null;
    expect((await reopened.serverPronunciationConfiguration()).identity, isNull);
    discoveryStatus = 503;
    expect(await reopened.serverPronunciationConfiguration(), (identity: null, online: false));
    expect(audioAdapter.requests, hasLength(2));
    await reopened.erase();
    api.close();
  });

  for (final suffix in ['', '/']) {
    test('server discovery and relative Location preserve mount (trailing slash: ${suffix.isNotEmpty})', () async {
      const base = 'https://learn.example.com/team/memoswish';
      final apiAdapter = ScriptAdapter(
        (_) => ResponseBody.fromString(
          '{"name":"Memoswish","version":"1","protocol_version":"2.0","mode":"multi_tenant","registration_open":true,"features":[],"tts_engines":[]}',
          200,
        ),
      );
      final assetAdapter = ScriptAdapter((request) {
        if (request.uri.path.endsWith('/start')) {
          return ResponseBody.fromString(
            '',
            302,
            headers: {
              'location': ['next.wav'],
            },
          );
        }
        if (request.uri.path.endsWith('/next.wav')) {
          return ResponseBody.fromString(
            '',
            302,
            headers: {
              'location': ['/assets/sibling.wav'],
            },
          );
        }
        return ResponseBody.fromString('abc', 200);
      });
      final api = MemoswishApi(
        baseUrl: '$base$suffix',
        accessToken: 'test-token',
        dio: Dio()..httpClientAdapter = apiAdapter,
        assetDio: Dio()..httpClientAdapter = assetAdapter,
      );
      addTearDown(api.close);
      await api.serverInfo();
      expect(api.baseUrl, base);
      expect(apiAdapter.requests.single.uri.toString(), '$base/v1/server-info');
      await api.download(api.resolve('/assets/start'), '${dir.path}/mounted', expectedBytes: 3);
      expect(assetAdapter.requests.map((r) => r.uri.path), [
        '/team/memoswish/assets/start',
        '/team/memoswish/assets/next.wav',
        '/assets/sibling.wav',
      ]);
      expect(assetAdapter.requests.map((r) => r.headers['Authorization']), [
        'Bearer test-token',
        'Bearer test-token',
        null,
      ]);
    });
  }

  test('real two-origin redirects recompute headers and isolate API defaults', () async {
    final first = await HttpServer.bind('127.0.0.1', 0);
    final foreign = await HttpServer.bind('127.0.0.1', 0);
    addTearDown(() => first.close(force: true));
    addTearDown(() => foreign.close(force: true));
    final seen = <(String, String?, String?)>[];
    first.listen((request) async {
      seen.add((request.uri.path, request.headers.value('authorization'), request.headers.value('cookie')));
      if (request.uri.path.endsWith('/start')) {
        request.response.statusCode = 302;
        request.response.headers.set('location', '/prefix/assets/same');
      } else if (request.uri.path.endsWith('/same')) {
        request.response.statusCode = 302;
        request.response.headers.set('location', 'http://127.0.0.1:${foreign.port}/foreign');
      } else {
        request.response.add([1, 2, 3]);
      }
      await request.response.close();
    });
    foreign.listen((request) async {
      seen.add(('foreign', request.headers.value('authorization'), request.headers.value('cookie')));
      request.response.statusCode = 302;
      request.response.headers.set('location', 'http://127.0.0.1:${first.port}/prefix/assets/end');
      await request.response.close();
    });
    final apiDio = Dio(BaseOptions(headers: {'Cookie': 'PRIVATE_COOKIE', 'Authorization': 'PRIVATE_DEFAULT'}));
    final api = MemoswishApi(
      baseUrl: 'http://127.0.0.1:${first.port}/prefix',
      accessToken: 'APP_SENTINEL',
      dio: apiDio,
    );
    final file = File('${dir.path}/download');
    await api.download(api.resolve('/assets/start'), file.path, expectedBytes: 3);
    expect(await file.readAsBytes(), [1, 2, 3]);
    expect(seen, [
      ('/prefix/assets/start', 'Bearer APP_SENTINEL', null),
      ('/prefix/assets/same', 'Bearer APP_SENTINEL', null),
      ('foreign', null, null),
      ('/prefix/assets/end', 'Bearer APP_SENTINEL', null),
    ]);
  });

  for (final redirect in [false, true]) {
    for (final mixed in [false, true]) {
      test('query tokens are removed from ${redirect ? 'redirect' : 'initial'} foreign URLs (mixed=$mixed)', () async {
        final query = 'access_token=APP_SENTINEL${mixed ? '&keep=one&keep=two' : ''}';
        final foreign = 'https://foreign.example/image?$query';
        final adapter = ScriptAdapter((options) {
          if (options.uri.host == 'api.example') {
            return ResponseBody.fromString(
              '',
              302,
              headers: {
                'location': [foreign],
              },
            );
          }
          expect(options.uri.host, 'foreign.example');
          expect(options.headers['Authorization'], isNull);
          expect(options.uri.queryParameters.containsKey('access_token'), false);
          expect(options.uri.toString(), isNot(contains('APP_SENTINEL')));
          expect(
            options.uri.queryParametersAll,
            mixed
                ? {
                    'keep': ['one', 'two'],
                  }
                : isEmpty,
          );
          return ResponseBody.fromString('abc', 200);
        });
        final api = MemoswishApi(
          baseUrl: 'https://api.example',
          accessToken: 'APP_SENTINEL',
          assetDio: Dio()..httpClientAdapter = adapter,
        );
        await api.download(Uri.parse(redirect ? 'https://api.example/assets/start' : foreign), '${dir.path}/query');
        expect(adapter.requests.length, redirect ? 2 : 1);
      });
    }
  }

  test('redirect loops downgrade missing location and hop exhaustion fail closed', () async {
    for (final scenario in ['loop', 'downgrade', 'missing', 'excess', 'subdomain']) {
      final adapter = ScriptAdapter((options) {
        if (scenario == 'subdomain' && options.uri.host.startsWith('sub.')) {
          expect(options.headers['Authorization'], isNull);
          return ResponseBody.fromString('abc', 200);
        }
        final location = switch (scenario) {
          'loop' => options.uri.toString(),
          'downgrade' => 'http://api.example/assets/a',
          'missing' => null,
          'subdomain' => 'https://sub.api.example/assets/a',
          _ => 'https://api.example/assets/${options.uri.pathSegments.last}x',
        };
        return ResponseBody.fromString(
          '',
          302,
          headers: {
            if (location != null) 'location': [location],
          },
        );
      });
      final dio = Dio()..httpClientAdapter = adapter;
      final api = MemoswishApi(baseUrl: 'https://api.example', accessToken: 'APP_SENTINEL', assetDio: dio);
      final downloading = api.download(api.resolve('/assets/a'), '${dir.path}/$scenario', expectedBytes: 3);
      if (scenario == 'subdomain') {
        await downloading;
      } else {
        await expectLater(downloading, throwsFormatException);
      }
      expect(adapter.requests.every((r) => !r.followRedirects), isTrue);
      expect(adapter.requests.length, lessThanOrEqualTo(6));
    }
  });

  test('declared truncated oversized and chunked-over-budget bodies leave no file', () async {
    for (final declared in [null, '2', '4', '100000000']) {
      final dio = Dio()
        ..httpClientAdapter = ScriptAdapter(
          (_) => ResponseBody.fromString(
            'abcd',
            200,
            headers: {
              if (declared != null) 'content-length': [declared],
            },
          ),
        );
      final api = MemoswishApi(baseUrl: 'https://api.example', assetDio: dio);
      final file = File('${dir.path}/part');
      await expectLater(api.download(api.resolve('/assets/a'), file.path, expectedBytes: 3), throwsFormatException);
      expect(await file.exists(), false);
    }
    final dio = Dio()..httpClientAdapter = ScriptAdapter((_) => ResponseBody.fromString('ab', 200));
    final api = MemoswishApi(baseUrl: 'https://api.example', assetDio: dio);
    await expectLater(
      api.download(api.resolve('/assets/a'), '${dir.path}/part', expectedBytes: 3),
      throwsFormatException,
    );
  });

  test('invalid identities are rejected before directory or network work', () async {
    final api = BytesApi();
    final subdir = Directory('${dir.path}/uncreated');
    final cache = AssetDiskCache(api: api, directory: subdir);
    for (final asset in [
      reference(digest: 'abc'),
      reference(digest: 'g' * 64),
      reference(digest: 'a' * 65),
      reference(key: '../escape.png'),
      reference(key: 'a%2fb.png'),
      reference(key: 'tenants/t/payload.exe'),
      reference(key: 'a\\b.png'),
      reference(bytes: 64 * 1024 * 1024 + 1),
    ]) {
      await expectLater(cache.fetch(asset), throwsFormatException);
    }
    expect(api.calls, 0);
    expect(await subdir.exists(), false);
  });

  test('digest failure and partial failure permit retry and deduplicate only verified bytes', () async {
    final api = BytesApi()..bytes = [3, 2, 1];
    final cache = AssetDiskCache(api: api, directory: dir);
    final asset = reference();
    await expectLater(cache.fetch(asset), throwsFormatException);
    expect(cache.cachedPath(asset.sha256), isNull);
    expect(await dir.list().toList(), isEmpty);
    api
      ..bytes = [1, 2, 3]
      ..fail = true;
    await expectLater(cache.fetch(asset), throwsFormatException);
    expect(await dir.list().toList(), isEmpty);
    api
      ..fail = false
      ..barrier = Completer<void>();
    final one = cache.fetch(asset);
    final two = cache.fetch(asset);
    await expectLater(cache.fetch(reference(bytes: 4)), throwsFormatException);
    api.barrier!.complete();
    expect(await one, await two);
    expect(api.calls, 3);
    expect(cache.cachedCount, 1);
  });

  test('restored files are hashed and symlinks arbitrary names and stale parts are excluded', () async {
    final good = reference();
    final corrupt = 'a' * 64;
    await File('${dir.path}/${good.sha256}.png').writeAsBytes([1, 2, 3]);
    await File('${dir.path}/$corrupt.png').writeAsBytes([3, 2, 1]);
    await File('${dir.path}/$corrupt.png.part').writeAsBytes([1]);
    await File('${dir.path}/arbitrary.png').writeAsBytes([1]);
    await Link('${dir.path}/${'b' * 64}.png').create('${dir.path}/${good.sha256}.png');
    final api = BytesApi();
    final cache = AssetDiskCache(api: api, directory: dir);
    await cache.init();
    expect(cache.cachedCount, 1);
    expect(await cache.fetch(good), '${dir.path}/${good.sha256}.png');
    expect(api.calls, 0);
    expect(cache.cachedPath(corrupt), isNull);
    expect(await File('${dir.path}/$corrupt.png.part').exists(), false);
    expect(await File('${dir.path}/${good.sha256}.png').readAsBytes(), [1, 2, 3]);
  });

  test('expired private snapshot URLs resolve through the configured proxy', () {
    final cache = AssetDiskCache(
      api: MemoswishApi(baseUrl: 'https://api.example/prefix'),
      directory: dir,
    );
    final asset = reference();
    final expired = AssetRef(
      key: asset.key,
      url: 'https://old-s3.example/expired?signature=SECRET_SENTINEL',
      mime: asset.mime,
      bytes: asset.bytes,
      sha256: asset.sha256,
    );
    expect(cache.resolveUrl(expired).toString(), 'https://api.example/prefix/assets/${asset.key}');
  });

  test('rename failure removes only the owned temporary file', () async {
    final asset = reference();
    final destination = Directory('${dir.path}/${asset.sha256}.png');
    await destination.create();
    final cache = AssetDiskCache(api: BytesApi(), directory: dir);
    await expectLater(cache.fetch(asset), throwsA(isA<FileSystemException>()));
    expect(cache.cachedPath(asset.sha256), isNull);
    expect(await File('${destination.path}.part').exists(), false);
    expect(await destination.exists(), true);
  });

  test('retired handles cannot initialize or evict a later generation', () async {
    final cache = AssetDiskCache(api: BytesApi(), directory: dir, maxBytes: 1);
    final asset = reference();
    cache.setPinned([asset.sha256]);
    final path = await cache.fetch(asset);
    await cache.retire();
    cache.setPinned([]);
    expect(await File(path).exists(), true);
    await cache.erase();
    await expectLater(cache.init(), throwsStateError);
    expect(await dir.exists(), false);
  });
}
