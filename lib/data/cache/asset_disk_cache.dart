/// 资产磁盘缓存（以 sha256 为键，带容量上限 LRU 淘汰与窗口钉住保护）。
///
/// 文件布局：`<cacheDir>/<sha256><ext>`；下载先写 `.part` 临时文件再原子重命名，
/// 避免半截文件被误判为命中。同一 sha256 并发请求只下载一次。
/// 当缓存总字节数超过 [maxBytes] 时，按最近最少使用（LRU）顺序自动驱逐未钉住（unpinned）的文件。
library;

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;

import '../../core/errors.dart';
import '../../core/json.dart';
import '../../core/logging.dart';
import '../../domain/domain.dart';
import '../api/memoswish_api.dart';

class _CacheEntry {
  _CacheEntry({required this.path, required this.bytes});

  final String path;
  final int bytes;
}

/// 资产磁盘缓存。
class AssetDiskCache implements AssetRepository, AssetReadinessSource {
  /// 构造缓存；调用 [init] 后才会识别已有文件。
  AssetDiskCache({
    required MemoswishApi api,
    required Directory directory,
    this.maxBytes = defaultMaxBytes,
    this.registerOwnership,
    Set<String>? pinnedSha256s,
  }) : _api = api,
       _dir = directory,
       _pinned = {...?pinnedSha256s};

  /// 默认磁盘缓存上限：256 MiB。
  static const int defaultMaxBytes = 256 * 1024 * 1024;

  static const _log = Logger('assets');

  /// 缓存容量上限（字节）。超出时自动按 LRU 淘汰未钉住的文件。
  final int maxBytes;
  final Future<void> Function()? registerOwnership;

  final MemoswishApi _api;
  final Directory _dir;
  final LinkedHashMap<String, _CacheEntry> _entries = LinkedHashMap<String, _CacheEntry>();
  final Map<String, Future<String>> _inFlight = {};
  final Map<String, int> _inFlightSizes = {};
  Set<String> _pinned;
  int _totalBytes = 0;
  Future<void>? _init;
  bool _erased = false;
  final Set<String> _downloaded = {};
  final _speechAliases = <String, AssetRef>{};
  String? _speechConfiguration;
  Future<({String? identity, bool online})>? _speechDiscovery;
  Future<void> _speechWrites = Future.value();
  File get _speechIndex => File('${_dir.path}/pronunciation.json');
  final _invalidations = StreamController<String>.broadcast(sync: true);
  @override
  Stream<String> get invalidatedAssets => _invalidations.stream;
  @override
  AudioReadiness? assetStage(String digest) => _erased
      ? AudioReadiness.retired
      : _entries.containsKey(digest)
      ? AudioReadiness.verified
      : _downloaded.contains(digest)
      ? AudioReadiness.downloaded
      : null;

  /// 禁止新下载，等待已取消的在途下载退出后清除本机资产。
  Future<void> retire() async {
    if (!_erased) {
      _erased = true;
      for (final digest in _entries.keys) {
        _invalidations.add(digest);
      }
    }
    await Future.wait(
      _inFlight.values.toList().map((future) async {
        try {
          await future;
        } catch (_) {
          // 失败的下载不影响其余缓存清理。
        }
      }),
    );
    if (_init != null) await _init;
    await _speechWrites;
  }

  /// 所有世代排空后删除共享目录。
  Future<void> erase() async {
    await retire();
    if (await _dir.exists()) await _dir.delete(recursive: true);
    _entries.clear();
    _totalBytes = 0;
  }

  /// 当前钉住（禁止被 LRU 淘汰）的资产 sha256 集合。
  Set<String> get pinnedSha256s => Set.unmodifiable(_pinned);

  /// 更新钉住的资产 sha256 集合，并在超限时立即执行淘汰。
  set pinnedSha256s(Set<String> value) => setPinned(value);

  /// 当前已缓存文件的总字节数。
  int get totalBytes => _totalBytes;

  /// 当前已缓存文件数量。
  int get cachedCount => _entries.length;

  @override
  void setPinned(Iterable<String> sha256s) {
    if (_erased) return;
    _pinned = {...sha256s};
    _evictIfNeeded();
  }

  /// 扫描缓存目录建立内存索引（幂等，可重复调用）。
  Future<void> init() {
    if (_erased) return Future.error(StateError('Account cache retired'));
    return _init ??= _scan();
  }

  Future<void> _scan() async {
    await registerOwnership?.call();
    if (!await _dir.exists()) {
      await _dir.create(recursive: true);
      return;
    }
    final found = <({String sha, String path, int bytes, DateTime modified})>[];
    await for (final entity in _dir.list(followLinks: false)) {
      if (entity is! File) continue;
      final filename = entity.uri.pathSegments.last;
      if (RegExp(r'^[a-f0-9]{64}\.(wav|mp3|ogg|m4a|png|jpg|webp|gif|bin)\.part$').hasMatch(filename)) {
        await entity.delete();
        continue;
      }
      if (!RegExp(r'^[a-f0-9]{64}\.(wav|mp3|ogg|m4a|png|jpg|webp|gif|bin)$').hasMatch(filename)) continue;
      final name = entity.uri.pathSegments.last;
      final dot = name.indexOf('.');
      final sha = dot < 0 ? name : name.substring(0, dot);
      try {
        final stat = await entity.stat();
        if (stat.size > 64 * 1024 * 1024 || (await crypto.sha256.bind(entity.openRead()).first).toString() != sha) {
          await entity.delete();
          continue;
        }
        found.add((sha: sha, path: entity.path, bytes: stat.size, modified: stat.modified));
      } on FileSystemException {
        continue;
      }
    }
    // 按修改时间从早到晚插入 LinkedHashMap，保证最旧的文件排在 LRU 队首
    found.sort((a, b) => a.modified.compareTo(b.modified));
    for (final f in found) {
      _putEntry(f.sha, _CacheEntry(path: f.path, bytes: f.bytes));
    }
    _evictIfNeeded();
    await _loadSpeechAliases();
    _log.info('Asset cache ready with ${_entries.length} files ($_totalBytes bytes) at ${_dir.path}');
  }

  @override
  String? cachedPath(String sha256) {
    if (_erased) return null;
    final entry = _touch(sha256);
    return entry?.path;
  }

  @override
  Uri resolveUrl(AssetRef asset) {
    if (asset.key.startsWith('tenants/') || asset.key.startsWith('shared/')) {
      final proxy = _api.resolve('/assets/${asset.key}');
      final stored = Uri.tryParse(asset.url);
      // 旧快照中的 S3 签名已经过期也可按身份走 bridge；不复用其 query 凭据。
      if (stored != null &&
          !stored.hasScheme &&
          !stored.hasAuthority &&
          stored.path == '/assets/${asset.key}' &&
          stored.queryParameters['delivery'] == '1' &&
          !stored.queryParameters.containsKey('access_token')) {
        return _api.resolve(asset.url);
      }
      return proxy;
    }
    return _api.resolve(asset.url);
  }

  @override
  Future<String> fetch(AssetRef asset) {
    if (_erased) return Future.error(StateError('Account cache erased'));
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(asset.sha256) ||
        asset.bytes < 0 ||
        asset.bytes > 64 * 1024 * 1024 ||
        asset.key.length > 512 ||
        (asset.key.split('/').last.contains('.') &&
            !{
              'wav',
              'mp3',
              'ogg',
              'oga',
              'm4a',
              'aac',
              'png',
              'jpg',
              'jpeg',
              'webp',
              'gif',
              'bin',
            }.contains(asset.key.split('.').last)) ||
        asset.key.contains('\\') ||
        !RegExp(r'^[A-Za-z0-9._/-]+$').hasMatch(asset.key) ||
        asset.key.split('/').any((part) => part.isEmpty || part == '.' || part == '..')) {
      return Future.error(const FormatException('Invalid asset cache key'));
    }
    final cached = _touch(asset.sha256);
    if (cached != null) {
      if (cached.bytes != asset.bytes) return Future.error(const FormatException('Asset size mismatch'));
      return Future.value(cached.path);
    }
    if (_inFlightSizes.containsKey(asset.sha256) && _inFlightSizes[asset.sha256] != asset.bytes) {
      return Future.error(const FormatException('Conflicting asset size'));
    }
    _inFlightSizes[asset.sha256] = asset.bytes;
    return _inFlight.putIfAbsent(
      asset.sha256,
      () => _fetchAfterInit(asset).whenComplete(() {
        _inFlight.remove(asset.sha256);
        _inFlightSizes.remove(asset.sha256);
      }),
    );
  }

  Future<String> _fetchAfterInit(AssetRef asset) async {
    // 首次扫描完成前不下载，避免重复下载磁盘上已有的文件
    await init();
    if (_erased) throw StateError('Account cache retired');
    final existing = _touch(asset.sha256);
    if (existing != null) {
      if (existing.bytes != asset.bytes) throw const FormatException('Asset size mismatch');
      return existing.path;
    }
    return _download(asset);
  }

  Future<String> _download(AssetRef asset) async {
    final target = File('${_dir.path}/${asset.sha256}${_extensionFor(asset)}');
    final part = File('${target.path}.part');
    try {
      // 不跟随上次崩溃留下的临时符号链接。
      if (await FileSystemEntity.type(part.path, followLinks: false) != FileSystemEntityType.notFound) {
        await FileSystemEntity.isLink(part.path) ? await Link(part.path).delete() : await part.delete();
      }
      await _api.download(resolveUrl(asset), part.path, expectedBytes: asset.bytes);
      _downloaded.add(asset.sha256);
      final digest = await crypto.sha256.bind(part.openRead()).first;
      if (await part.length() != asset.bytes || digest.toString() != asset.sha256) {
        throw const FormatException('Asset integrity verification failed');
      }
      if (_erased) throw StateError('Account cache retired');
      await part.rename(target.path);
      _putEntry(asset.sha256, _CacheEntry(path: target.path, bytes: asset.bytes));
      _evictIfNeeded();
      if (!_entries.containsKey(asset.sha256)) throw StateError('Asset exceeds available cache budget');
      return target.path;
    } finally {
      _downloaded.remove(asset.sha256);
      if (await part.exists()) await part.delete();
    }
  }

  Future<void> _loadSpeechAliases() async {
    final index = _speechIndex;
    try {
      if (await FileSystemEntity.type(index.path, followLinks: false) != FileSystemEntityType.file ||
          await index.length() > 256 * 1024) {
        return;
      }
      final saved = asJsonMap(jsonDecode(await index.readAsString()));
      final aliases = asJsonMap(saved['aliases']);
      _speechConfiguration = saved['configuration'] as String?;
      for (final entry in aliases.entries.take(256)) {
        final asset = AssetRef.fromJson(asJsonMap(entry.value));
        if (_entries.containsKey(asset.sha256)) _speechAliases[entry.key] = asset;
      }
    } catch (_) {
      _speechConfiguration = null;
      _speechAliases.clear();
    }
  }

  Future<({String? identity, bool online})> serverPronunciationConfiguration() =>
      _speechDiscovery ??= _discoverSpeechConfiguration().whenComplete(() => _speechDiscovery = null);

  Future<({String? identity, bool online})> _discoverSpeechConfiguration() async {
    await init();
    try {
      final identity = await _api.serverPronunciationConfiguration();
      if (identity != _speechConfiguration && !_erased) {
        _speechConfiguration = identity;
        await _saveSpeechAliases();
      }
      return (identity: identity, online: true);
    } on NetworkException {
      return (identity: _speechConfiguration, online: false);
    } on ApiException catch (error) {
      if (!error.isRetryable && error.statusCode != 408) rethrow;
      return (identity: _speechConfiguration, online: false);
    }
  }

  String _speechAliasKey(String path, String configuration) =>
      crypto.sha256.convert(utf8.encode(jsonEncode([configuration, path]))).toString();

  Future<AssetRef?> cachedServerPronunciation(String path, {required String configuration}) async {
    await init();
    final key = _speechAliasKey(path, configuration);
    final cached = _speechAliases.remove(key);
    if (cached == null || cachedPath(cached.sha256) == null) return null;
    return _speechAliases[key] = cached;
  }

  Future<AssetRef?> fetchServerPronunciation(
    String path, {
    required String configuration,
    required bool generate,
    required bool Function() cancelled,
  }) async {
    await init();
    if (_erased) throw StateError('Account cache retired');
    if (cancelled()) return null;
    final asset = await _api.serverPronunciation(path, configuration: configuration, generate: generate);
    await fetch(asset);
    if (_erased) throw StateError('Account cache retired');
    final key = _speechAliasKey(path, configuration);
    _speechAliases.remove(key);
    _speechAliases[key] = asset;
    _speechAliases.removeWhere((_, asset) => !_entries.containsKey(asset.sha256));
    while (_speechAliases.length > 256) {
      _speechAliases.remove(_speechAliases.keys.first);
    }
    await _saveSpeechAliases();
    return asset;
  }

  Future<void> _saveSpeechAliases() {
    final body = jsonEncode({
      'configuration': _speechConfiguration,
      'aliases': _speechAliases.map((key, asset) => MapEntry(key, asset.toJson())),
    });
    return _speechWrites = _speechWrites.then((_) async {
      if (_erased) return;
      try {
        final temp = File('${_speechIndex.path}.part');
        if (await FileSystemEntity.type(temp.path, followLinks: false) == FileSystemEntityType.link) {
          await Link(temp.path).delete();
        }
        await temp.writeAsString(body, flush: true);
        await temp.rename(_speechIndex.path);
      } on FileSystemException {
        // 缓存索引写入失败时仍可播放已校验的音频。
      }
    });
  }

  _CacheEntry? _touch(String sha256) {
    final existing = _entries.remove(sha256);
    if (existing != null) {
      _entries[sha256] = existing;
    }
    return existing;
  }

  void _putEntry(String sha256, _CacheEntry entry) {
    final old = _entries.remove(sha256);
    if (old != null) {
      _totalBytes -= old.bytes;
    }
    _entries[sha256] = entry;
    _totalBytes += entry.bytes;
  }

  void _evictIfNeeded() {
    if (maxBytes <= 0 || _totalBytes <= maxBytes) {
      return;
    }
    final victims = <String>[];
    var projectedBytes = _totalBytes;
    for (final entry in _entries.entries) {
      if (projectedBytes <= maxBytes) {
        break;
      }
      if (_pinned.contains(entry.key)) {
        continue;
      }
      victims.add(entry.key);
      projectedBytes -= entry.value.bytes;
    }
    for (final sha in victims) {
      final removed = _entries.remove(sha);
      if (removed == null) {
        continue;
      }
      _totalBytes -= removed.bytes;
      _invalidations.add(sha);
      try {
        final f = File(removed.path);
        if (f.existsSync()) {
          f.deleteSync();
        }
      } on FileSystemException catch (e) {
        _log.warning('Failed to delete evicted asset ${removed.path}: $e');
      }
    }
  }

  static String _extensionFor(AssetRef asset) {
    return switch (asset.mime) {
      'audio/wav' || 'audio/x-wav' => '.wav',
      'audio/mpeg' => '.mp3',
      'audio/ogg' => '.ogg',
      'audio/mp4' || 'audio/aac' => '.m4a',
      'image/png' => '.png',
      'image/jpeg' => '.jpg',
      'image/webp' => '.webp',
      'image/gif' => '.gif',
      _ => '.bin',
    };
  }
}
