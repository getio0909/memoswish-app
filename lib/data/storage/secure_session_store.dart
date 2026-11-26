import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/edition.dart';
import '../../core/json.dart';
import '../../domain/domain.dart';
import 'prefs_stores.dart';

abstract interface class CredentialVault {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> delete();
}

class PlatformCredentialVault implements CredentialVault {
  PlatformCredentialVault({EditionConfiguration edition = EditionConfiguration.community})
    : _key = edition.credentialKey,
      _storage = FlutterSecureStorage(
        aOptions: AndroidOptions(
          resetOnError: false,
          storageNamespace: edition.namespace.isEmpty ? null : edition.namespace,
        ),
        iOptions: IOSOptions(
          accountName: edition.namespace.isEmpty ? AppleOptions.defaultAccountName : 'learntok.${edition.namespace}',
          accessibility: KeychainAccessibility.unlocked_this_device,
        ),
      );
  final String _key;
  final FlutterSecureStorage _storage;
  @override
  Future<String?> read() => _storage.read(key: _key);
  @override
  Future<void> write(String value) async {
    await _storage.write(key: _key, value: value);
    if (await _storage.read(key: _key) != value) throw StateError('Secure session verification failed');
  }

  @override
  Future<void> delete() => _storage.delete(key: _key);
}

/// 启动前异步加载；写入安全存储成功后才移除旧明文，失败不回退明文登录。
class SecureSessionStore extends PrefsSessionStore {
  SecureSessionStore(this.prefs, this.vault, {super.prefix}) : super(prefs);
  final SharedPreferences prefs;
  final CredentialVault vault;
  Session? _session;
  List<Session> _pending = [];
  Future<void> _writes = Future.value();

  Future<void> initialize() async {
    _session = null;
    _pending = [];
    final secure = await vault.read();
    final legacy = prefs.getString(prefix + PrefsKeys.session);
    final raw = secure ?? legacy;
    Session? restored;
    if (raw != null) {
      // 损坏资料不能进入会话，也不能在日志中暴露凭据。
      try {
        final decoded = asJsonMap(jsonDecode(raw));
        if (decoded['credential_store_version'] == 1) {
          restored = decoded.optObject('session', Session.fromJson);
          _pending = (decoded['pending_revocations'] as List)
              .map((value) => Session.fromJson(asJsonMap(value)))
              .toList();
          if (_pending.any((session) => !session.isOpaque)) {
            throw const FormatException('Opaque cleanup credentials required');
          }
        } else {
          restored = Session.fromJson(decoded);
        }
      } on Object {
        _session = null;
        _pending = [];
        await clearSession();
        return;
      }
      if (secure == null) {
        await vault.write(raw);
        if (await vault.read() != raw) throw StateError('Secure session verification failed');
      }
    }
    if (legacy != null && !await prefs.remove(prefix + PrefsKeys.session)) {
      throw StateError('Could not remove legacy session');
    }
    _session = restored;
  }

  @override
  Session? loadSession() => _session;

  @override
  List<Session> loadPendingRevocations() => List.unmodifiable(_pending);

  // 当前信封与待撤销集合共用一个安全键及写链，防止并发交接覆盖另一次保存。
  Future<void> _replace({Session? session, List<Session>? pending, bool replaceSession = false}) {
    final result = _writes.then((_) async {
      final nextSession = replaceSession ? session : _session;
      final nextPending = pending ?? _pending;
      final clearing = replaceSession && session == null;
      if (clearing && !await prefs.remove(prefix + PrefsKeys.session)) {
        throw StateError('Could not clear legacy session');
      }
      if (nextSession == null && nextPending.isEmpty) {
        await vault.delete();
        if (await vault.read() != null) throw StateError('Secure session deletion verification failed');
      } else {
        final encoded = jsonEncode(
          nextPending.isEmpty
              ? nextSession!.toJson()
              : {
                  'credential_store_version': 1,
                  'session': nextSession?.toJson(),
                  'pending_revocations': nextPending.map((session) => session.toJson()).toList(),
                },
        );
        await vault.write(encoded);
        if (await vault.read() != encoded) throw StateError('Secure session verification failed');
      }
      if (!clearing && !await prefs.remove(prefix + PrefsKeys.session)) {
        throw StateError('Could not remove legacy session');
      }
      _session = nextSession;
      _pending = List.of(nextPending);
    });
    _writes = result.catchError((Object _) {});
    return result;
  }

  @override
  Future<void> savePendingRevocations(List<Session> sessions) => _replace(pending: List.of(sessions));

  @override
  Future<void> saveSession(Session session) => _replace(session: session, replaceSession: true);

  @override
  Future<void> clearSession() => _replace(replaceSession: true);
}
