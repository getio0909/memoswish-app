import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/data/storage/prefs_stores.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('only validated same-server account scopes become cleanup targets, including old envelopes', () async {
    final a = AccountScope(server: 'https://learn.example', tenantId: 'a', userId: 'u');
    final b = AccountScope(server: 'https://learn.example/', tenantId: 'b', userId: 'u');
    final foreign = AccountScope(server: 'https://other.example', tenantId: 'a', userId: 'u');
    final peer = AccountScope(server: 'https://learn.example', tenantId: 'a', userId: 'peer');
    SharedPreferences.setMockInitialValues({
      'ltk.feedback_queue.v2.${scopeKey(b)}': jsonEncode({'scope': b.encoding, 'items': []}),
      'ltk.scope.v1.${scopeKey(foreign)}': foreign.encoding,
      'ltk.scope.v1.${scopeKey(peer)}': peer.encoding,
      'ltk.scope.v1.fake': a.encoding,
      'ltk.feed_snapshot.v2.invalid.x': jsonEncode({'scope': a.encoding}),
      'ltk.scope.v1.corrupt': 'not JSON',
    });
    final registry = PrefsScopeRegistry(await SharedPreferences.getInstance());
    expect(registry.knownScopes(a), {a, b});
    await registry.remember(a);
    expect(registry.knownScopes(a), {a, b});
    await registry.forget(a);
    expect(() => AccountScope.fromEncoding('[2,"account","https://learn.example/","a","u"]'), throwsFormatException);
    expect(() => AccountScope.fromEncoding('[2,"account","https://learn.example","","u"]'), throwsFormatException);
  });
}
