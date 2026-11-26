import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/entities/server.dart';
import 'package:memoswish/domain/ports/account.dart';
import 'package:memoswish/engine/auth/account_actions.dart';

class FakeAccount implements AccountRepository {
  int status = 204;
  bool fail = false;
  int deletions = 0;
  @override
  Future<List<LinkedIdentity>> identities() async => [
    const LinkedIdentity(provider: 'google', subject: 'person', issuer: 'https://accounts.google.com'),
  ];
  @override
  Future<void> unlink(String provider) async {}
  @override
  Future<Map<String, Object?>> export() async => {
    'assets': [
      {'data': '00ff', 'encoding': 'hex'},
    ],
    'unknown_future_field': 42,
  };
  @override
  Future<int> erase() async {
    deletions++;
    if (fail) throw StateError('Request failed');
    return status;
  }
}

class FakeExport implements AccountExportDestination {
  Map<String, Object?>? saved;
  @override
  Future<void> save(Map<String, Object?> data) async {
    saved = data;
  }
}

void main() {
  for (final status in [202, 204]) {
    test('erasure $status clears local session and preserves completion distinction', () async {
      final repo = FakeAccount()..status = status;
      var cleared = 0;
      final actions = AccountActions(
        repository: repo,
        clearLocal: () async {
          cleared++;
        },
        destination: FakeExport(),
      );
      final result = await actions.erase();
      expect(result.status, status);
      expect(result.localCleanupFailed, false);
      expect(cleared, 1);
    });
  }
  test('failed or invalid erasure never discards working local session', () async {
    final repo = FakeAccount()..fail = true;
    var cleared = false;
    final actions = AccountActions(
      repository: repo,
      clearLocal: () async {
        cleared = true;
      },
      destination: FakeExport(),
    );
    await expectLater(actions.erase(), throwsStateError);
    expect(cleared, false);
    repo.fail = false;
    repo.status = 200;
    await expectLater(actions.erase(), throwsStateError);
    expect(cleared, false);
  });
  test('local cleanup failure preserves committed server erasure result', () async {
    final actions = AccountActions(
      repository: FakeAccount()..status = 202,
      clearLocal: () async {
        throw StateError('Disk unavailable');
      },
      destination: FakeExport(),
    );
    final result = await actions.erase();
    expect(result.status, 202);
    expect(result.localCleanupFailed, true);
  });
  test('complete export retains binary assets and unknown fields', () async {
    final repo = FakeAccount();
    final destination = FakeExport();
    await AccountActions(repository: repo, clearLocal: () async {}, destination: destination).export();
    expect(destination.saved, await repo.export());
  });
}
