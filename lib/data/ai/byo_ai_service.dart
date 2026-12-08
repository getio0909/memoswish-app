import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/clock.dart';
import '../storage/secure_session_store.dart';
import 'byo_ai_client.dart';

class ByoAiSettings {
  const ByoAiSettings({
    this.baseUrl = '',
    this.model = '',
    this.dailyCap = 50,
    this.enabled = false,
    this.consented = false,
    this.hasKey = false,
  });

  final String baseUrl, model;
  final int dailyCap;
  final bool enabled, consented, hasKey;

  bool get ready => enabled && consented && hasKey && model.isNotEmpty;
}

typedef _Profile = ({ByoAiSettings settings, String key});

final class ByoAiService {
  ByoAiService(this._vault, this._prefs, this._clock, this._client);

  final CredentialVault _vault;
  final SharedPreferences _prefs;
  final Clock _clock;
  final ByoAiClient _client;
  static const _usageKey = 'ltk.byo_ai.usage.v1';
  Future<void> _queue = Future.value();
  int _revision = 0;

  Future<T> _serial<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<_Profile> _read() async {
    try {
      final raw = await _vault.read();
      if (raw == null) return (settings: const ByoAiSettings(), key: '');
      final values = jsonDecode(raw) as Map<String, dynamic>;
      final endpoint = ByoAiEndpoint.parse(values['base'] as String);
      final model = values['model'] as String;
      final dailyCap = values['cap'] as int;
      final key = values['key'] as String;
      if (!validByoModel(model) || !_validCap(dailyCap) || !_validKey(key)) throw ByoAiFailure.storage;
      return (
        settings: ByoAiSettings(
          baseUrl: endpoint.base.toString(),
          model: model,
          dailyCap: dailyCap,
          enabled: values['enabled'] == true,
          consented: values['consent_v1'] == endpoint.origin,
          hasKey: true,
        ),
        key: key,
      );
    } on Object {
      throw ByoAiFailure.storage;
    }
  }

  Future<ByoAiSettings> settings() => _serial(() async => (await _read()).settings);

  static bool _validCap(int cap) => cap >= 1 && cap <= 200;
  static bool _validKey(String key) => key.isNotEmpty && key.length <= 4096 && !key.contains(RegExp(r'[^\x21-\x7e]'));

  // 已存在的凭据只可用于原协议、主机和端口。
  String _keyFor(ByoAiEndpoint endpoint, String entered, _Profile saved) {
    if (entered.isEmpty &&
        saved.settings.hasKey &&
        endpoint.origin == ByoAiEndpoint.parse(saved.settings.baseUrl).origin) {
      return saved.key;
    }
    if (!_validKey(entered)) throw ByoAiFailure.invalidSettings;
    return entered;
  }

  /// 每次变更先阻止旧请求交付，再持久写入整份配置与同意记录。
  Future<void> save(
    ByoAiEndpoint endpoint, {
    required String newKey,
    required String model,
    required int dailyCap,
    required bool enabled,
    required bool approved,
  }) {
    if (!validByoModel(model) || !_validCap(dailyCap)) throw ByoAiFailure.invalidSettings;
    _revision++;
    return _serial(() async {
      final previous = await _read();
      final key = _keyFor(endpoint, newKey, previous);
      if (model.contains(key)) throw ByoAiFailure.invalidSettings;
      final consented = approved || _hasConsent(endpoint, previous.settings);
      if (enabled && !consented) throw ByoAiFailure.consentRequired;
      await _write(endpoint, key, model, dailyCap, enabled, consented);
    });
  }

  bool _hasConsent(ByoAiEndpoint endpoint, ByoAiSettings settings) =>
      settings.consented && endpoint.origin == ByoAiEndpoint.parse(settings.baseUrl).origin;

  Future<void> _write(ByoAiEndpoint endpoint, String key, String model, int cap, bool enabled, bool consented) async {
    try {
      final encoded = jsonEncode({
        'base': endpoint.base.toString(),
        'key': key,
        'model': model,
        'cap': cap,
        'enabled': enabled,
        if (consented) 'consent_v1': endpoint.origin,
      });
      await _vault.write(encoded);
      if (await _vault.read() != encoded) throw ByoAiFailure.storage;
    } on Object {
      throw ByoAiFailure.storage;
    }
  }

  Future<void> withdraw() {
    _revision++;
    return _serial(() async {
      final previous = await _read();
      final settings = previous.settings;
      if (!settings.hasKey) return;
      await _write(
        ByoAiEndpoint.parse(settings.baseUrl),
        previous.key,
        settings.model,
        settings.dailyCap,
        false,
        false,
      );
    });
  }

  Future<void> delete() {
    _revision++;
    return _serial(() async {
      try {
        await _vault.delete();
        if (await _vault.read() != null) throw ByoAiFailure.storage;
      } on Object {
        throw ByoAiFailure.storage;
      }
    });
  }

  Future<void> _debit(int cap) async {
    try {
      final today = _clock.nowUtc().millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
      final raw = _prefs.getString(_usageKey);
      final previous = raw?.split(':').map(int.parse).toList();
      final day = previous == null || previous[0] < today ? today : previous[0];
      final used = previous == null || previous[0] < today ? 0 : previous[1];
      if (used < 0) throw ByoAiFailure.storage;
      if (used >= cap) throw ByoAiFailure.dailyLimit;
      if (!await _prefs.setString(_usageKey, '$day:${used + 1}')) throw ByoAiFailure.storage;
    } on ByoAiFailure {
      rethrow;
    } on Object {
      throw ByoAiFailure.storage;
    }
  }

  void _requireCurrent(int revision, bool Function() current) {
    if (_revision != revision || !current()) throw ByoAiFailure.retired;
  }

  Future<List<String>> models(
    ByoAiEndpoint endpoint, {
    required String newKey,
    required int dailyCap,
    required bool approved,
    required bool Function() current,
  }) => _probe(endpoint, newKey, dailyCap, approved, current, (key) => _client.models(endpoint, key));

  Future<void> testConnection(
    ByoAiEndpoint endpoint, {
    required String newKey,
    required int dailyCap,
    required bool approved,
    required bool Function() current,
    required String model,
  }) async {
    if (!validByoModel(model)) throw ByoAiFailure.invalidSettings;
    await _probe(endpoint, newKey, dailyCap, approved, current, (key) {
      if (model.contains(key)) throw ByoAiFailure.invalidSettings;
      return _client.complete(endpoint, key, model, const [
        {'role': 'user', 'content': 'Reply OK.'},
      ], maxTokens: 12);
    });
  }

  Future<T> _probe<T>(
    ByoAiEndpoint endpoint,
    String newKey,
    int dailyCap,
    bool approved,
    bool Function() current,
    Future<T> Function(String) send,
  ) async {
    if (!_validCap(dailyCap)) throw ByoAiFailure.invalidSettings;
    final revision = _revision;
    final key = await _serial(() async {
      final saved = await _read();
      if (!approved && !_hasConsent(endpoint, saved.settings)) throw ByoAiFailure.consentRequired;
      final key = _keyFor(endpoint, newKey, saved);
      _requireCurrent(revision, current);
      // 未保存的表单不能提高正在生效的限额。
      await _debit(dailyCap < saved.settings.dailyCap ? dailyCap : saved.settings.dailyCap);
      return key;
    });
    _requireCurrent(revision, current);
    final result = await send(key);
    _requireCurrent(revision, current);
    return result;
  }

  Future<String> complete(List<Map<String, String>> messages, {required bool Function() current}) async {
    final revision = _revision;
    final profile = await _serial(() async {
      final saved = await _read();
      if (!saved.settings.ready) throw ByoAiFailure.consentRequired;
      _requireCurrent(revision, current);
      await _debit(saved.settings.dailyCap);
      return saved;
    });
    _requireCurrent(revision, current);
    final text = await _client.complete(
      ByoAiEndpoint.parse(profile.settings.baseUrl),
      profile.key,
      profile.settings.model,
      messages,
      maxTokens: 512,
    );
    _requireCurrent(revision, current);
    return text;
  }
}
