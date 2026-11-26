import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/domain/ports/account.dart';
import 'package:memoswish/engine/auth/account_actions.dart';

import '../support/fakes.dart';
import 'account_actions_test.dart';

class FakeLifecycleAccount extends FakeAccount implements LifecycleAccountRepository {
  final commands = <Object>[];
  bool conflict = false;
  @override
  Future<Map<String, Object?>> exportData({bool workspace = false}) async => {
    ...loadFixture(workspace ? 'workspace-export.json' : 'personal-account-export.json'),
    'future_section': {'retained': true},
  };
  @override
  Future<PersonalAccountExport> exportPersonal() async =>
      PersonalAccountExport.fromJson(loadFixture('personal-account-export.json'));
  @override
  Future<WorkspaceExport> exportWorkspace() async => WorkspaceExport.fromJson(loadFixture('workspace-export.json'));
  Future<int> command(Object request) async {
    commands.add(request);
    if (conflict) {
      throw const ApiException(statusCode: 409, code: 'use_explicit_command', message: 'Use explicit command');
    }
    return status;
  }

  @override
  Future<int> closeAccount(CloseAccountRequest request) => command(request);
  @override
  Future<int> deleteWorkspace(WorkspaceConfirmation request) => command(request);
  @override
  Future<int> leaveWorkspace(WorkspaceConfirmation request) => command(request);
  @override
  Future<int> transferOwnership(TransferOwnershipRequest request) => command(request);
}

void main() {
  test('explicit commands clean their captured scope and never downgrade or retry conflicts', () async {
    final repository = FakeLifecycleAccount();
    var workspaceCleanups = 0;
    var accountCleanups = 0;
    final actions = AccountActions(
      repository: repository,
      supportsLifecycle: true,
      clearLocal: () async {
        workspaceCleanups++;
      },
      clearAccountLocal: () async {
        accountCleanups++;
      },
      destination: FakeExport(),
    );
    const workspace = WorkspaceConfirmation(confirmedTenantId: 'a');
    await actions.leave(workspace);
    await actions.deleteWorkspace(workspace);
    final preview = await actions.closurePreview();
    final closure = CloseAccountRequest(
      confirmedUserId: preview.account.userId,
      confirmedExclusiveWorkspaces: preview.workspaces.where((w) => w.exclusive).map((w) => w.tenantId).toList(),
    );
    await actions.closeAccount(closure);
    expect(workspaceCleanups, 2);
    expect(accountCleanups, 1);
    expect(repository.deletions, 0);
    repository.conflict = true;
    await expectLater(
      actions.closeAccount(closure),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'use_explicit_command')),
    );
    expect(accountCleanups, 1);
    expect(repository.commands.length, 4);
    expect(repository.deletions, 0);
  });

  test('older server keeps the legacy path and new export separates global and workspace data', () async {
    final repository = FakeLifecycleAccount();
    final destination = FakeExport();
    final old = AccountActions(repository: repository, clearLocal: () async {}, destination: destination);
    await old.export();
    expect(destination.saved, await repository.export());
    await old.erase();
    expect(repository.deletions, 1);
    expect(old.closurePreview, throwsStateError);
    final current = AccountActions(
      repository: repository,
      supportsLifecycle: true,
      clearLocal: () async {},
      destination: destination,
    );
    await current.export();
    expect(destination.saved!['workspaces'], isNotNull);
    expect(destination.saved!['future_section'], {'retained': true});
    expect(destination.saved!.containsKey('assets'), false);
    await current.exportWorkspace();
    expect(destination.saved!['assets'], isNotEmpty);
  });

  test('lifecycle capability is bounded to the negotiated 2.x minor', () {
    for (final version in ['2.5.99', '2.6.0', '2.7.0', '2.8.0', '2.9.99', '2.invalid.0', '1.6.0', '3.0.0']) {
      expect(
        ServerInfo.fromJson({...loadFixture('server-info.json'), 'protocol_version': version}).supportsLifecycle,
        false,
      );
    }
    expect(ServerInfo.fromJson(loadFixture('server-info.json')).supportsLifecycle, true);
  });
}
