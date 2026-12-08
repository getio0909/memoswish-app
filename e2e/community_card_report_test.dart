@Tags(['integration'])
@Timeout(Duration(seconds: 60))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';

import '../test/support/fakes.dart' show loadFixture;
import '../test/support/isolated_learning_daemon.dart';

void main() {
  test('community card reports round-trip through the App repository and a live daemon', () async {
    final url = await startIsolatedLearningDaemon(
      rootConfig: 'mode = "multi_tenant"\nregistration_open = true\ndatabase_url = "sqlite::memory:"',
      extraConfig: '[community]\nenabled = true',
    );
    MemoswishApi client([String? token]) {
      final api = MemoswishApi(baseUrl: url, accessToken: token);
      addTearDown(api.close);
      return api;
    }

    final guest = client();
    expect((await guest.serverInfo()).communityCardReports, isTrue);
    Future<MemoswishApi> register(String name) async {
      final root = await guest.registerSession(
        RegisterRequest(email: '$name@example.invalid', password: 'synthetic-report-password', displayName: name),
      );
      final account = client(root.accessToken);
      final workspace = (await account.memberships()).single;
      return client((await account.selectWorkspace(workspace.tenantId)).accessToken);
    }

    final authorApi = await register('publisher');
    final author = CommunityRepository(authorApi);
    final reporterApi = await register('reader');
    final reporter = CommunityRepository(reporterApi);
    final deck = await authorApi.createContentDeck('Command examples', '', 'en');
    CardDraft draft(String answer, {String? id, int? revision}) => CardDraft(
      id: id,
      expectedRevision: revision,
      deckId: deck.id,
      front: const CardFace(title: 'How do I list files?'),
      back: CardFace(title: answer),
    );
    final original = await authorApi.saveContentCard(CardSave(card: draft('Original example'), publish: true));

    Future<PublicDeckDetail> publish(LearnCard card, PublicationTarget target) async {
      final proposal = await author.propose(
        CommunityProposalRequest.fromJson({
          ...loadFixture('community-proposal-request.json'),
          'target': target.toJson(),
          'source_deck_id': deck.id,
          'source_deck_revision': deck.revision,
          'cards': [
            {'card_id': card.id, 'revision': card.revision},
          ],
          'title': 'Command examples',
          'pseudonym': 'Example publisher',
        }),
      );
      return author.approve(
        CommunityApproval(
          proposalId: proposal.receipt.proposalId,
          snapshotDigest: proposal.receipt.snapshotDigest,
          license: CommunityLicense.ccBySa40,
        ),
      );
    }

    await author.rememberAuthor('Example publisher');
    final first = await publish(original, const PublishTarget());
    final preview = (await CommunityRepository(guest).anonymousFeed()).items.single;
    expect(preview.publicDeckId, first.publicDeckId);
    final fork = await reporter.fork(
      CommunityFork(publicDeckId: preview.publicDeckId, publicVersion: preview.publicVersion),
    );
    Future<FeedItem> deliveredCopy() async =>
        (await reporterApi.feed(deckId: fork.deckId, limit: 1, requestId: 'copy-report')).items.single;
    final copy = await deliveredCopy();
    final target = copy.communityReportTarget!;
    expect(copy.card.attributes, isNot(contains('community_report_target')));
    expect((await deliveredCopy()).toJson(), copy.toJson());
    expect(target.cardId, 'card-1');
    expect(target.publicVersion, 1);
    final command = CommunityReport(
      publicDeckId: target.publicDeckId,
      publicVersion: target.publicVersion,
      cardId: target.cardId,
      reason: 'incorrect_content',
      note: 'The command fails.',
    );
    await expectLater(
      CommunityRepository(guest).report(command),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 401)),
    );
    await reporter.report(command);
    await reporter.report(command);
    final group = (await author.ownerCardReports()).groups.single;
    expect(group.target.toJson(), target.toJson());
    expect(group.snapshot.back.map((v) => v.toJson()), first.snapshot.cards.single.back.map((v) => v.toJson()));
    expect(group.categories, {'incorrect_content': 1});
    expect((await reporter.ownerCardReports()).groups, isEmpty);

    final corrected = await authorApi.saveContentCard(
      CardSave(
        card: draft('Corrected example', id: original.id, revision: original.revision),
        publish: true,
      ),
    );
    final updated = await publish(corrected, UpdateTarget(first.publicDeckId, first.publicVersion));
    expect(updated.publicVersion, 2);
    expect((await author.ownerCardReports()).groups, isEmpty);
  });
}
