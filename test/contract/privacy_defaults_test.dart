import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';

void main() {
  test('absent privacy evidence never becomes an affirmative record', () {
    final state = PrivacyState.fromJson({'future': true});
    expect(state.revision, 0);
    expect(state.accountRecords, isEmpty);
    expect(state.purposeRecords, isEmpty);
    final policy = PrivacyPolicy.fromJson({});
    expect(policy.allowedRegions, isEmpty);
    expect(policy.purposeVersions, isEmpty);
  });
  test('unknown purpose and denied decision survive the wire unchanged', () {
    final raw = <String, dynamic>{
      'kind': 'future_purpose',
      'version': 'v2',
      'decision': false,
      'value': '',
      'recorded_at': 1,
      'evidence': 'future_method',
    };
    expect(PrivacyRecord.fromJson(raw).toJson(), raw);
  });
}
