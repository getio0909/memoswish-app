@Tags(['integration'])
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/core/errors.dart';
import 'package:memoswish/data/api/memoswish_api.dart';
import 'package:memoswish/domain/domain.dart';

import '../test/support/fakes.dart';
import 'test_daemon.dart';

void main() {
  test('fresh authenticated workspace installs, authors, imports and survives daemon restart', () async {
    final dir = await Directory.systemTemp.createTemp('memoswish-p31-live-');
    final config = File('${dir.path}/test.toml');
    await config.writeAsString(
      'mode="multi_tenant"\nregistration_open=true\nseed_demo=false\n[community]\nenabled=true\n',
    );
    Process? process;
    StreamSubscription<String>? log;
    StreamSubscription<List<int>>? stdout;
    final clients = <MemoswishApi>[];
    String lastPath = 'start';
    Future<String> start() async {
      final ready = Completer<String>();
      final environment = Map<String, String>.from(Platform.environment)
        ..removeWhere((key, _) => key.startsWith('MEMOSWISH_') || key == 'DATABASE_URL')
        ..addAll({'NO_COLOR': '1', 'RUST_LOG': 'info,sqlx=warn,tower_http=warn'});
      process = await Process.start(
        File(testDaemonPath).absolute.path,
        ['--config', config.path, '--data-dir', '${dir.path}/data', '--bind', '127.0.0.1:0', 'serve'],
        environment: environment,
        includeParentEnvironment: false,
      );
      log = process!.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
        final match = RegExp(r'listening.*addr=([0-9.:]+)').firstMatch(line);
        if (match != null && !ready.isCompleted) ready.complete('http://${match.group(1)}');
      });
      stdout = process!.stdout.listen((_) {});
      unawaited(
        process!.exitCode.then((_) {
          if (!ready.isCompleted) ready.completeError(StateError('Content fixture exited before readiness'));
        }),
      );
      return ready.future;
    }

    Future<void> stop() async {
      for (final client in clients) {
        client.close();
      }
      clients.clear();
      process?.kill(ProcessSignal.sigterm);
      await process?.exitCode;
      await log?.cancel();
      await stdout?.cancel();
    }

    MemoswishApi client(String url, [String? token]) {
      final api = MemoswishApi(baseUrl: url, accessToken: token);
      api.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            lastPath = request.uri.path;
            handler.next(request);
          },
        ),
      );
      clients.add(api);
      return api;
    }

    try {
      final url = await start();
      final public = client(url);
      expect((await public.serverInfo()).contentLifecycle, true);
      final root = await public.registerSession(
        const RegisterRequest(
          email: 'p31-live@example.org',
          password: 'test-only-password-long',
          displayName: 'Author',
        ),
      );
      final account = client(url, root.accessToken);
      final membership = (await account.memberships()).single;
      final workspace = await account.selectWorkspace(membership.tenantId);
      final token = workspace.accessToken;
      final api = client(url, token);
      expect(await api.decks(), isEmpty);
      expect((await api.feed(requestId: 'new-empty')).items, isEmpty);
      final starter = (await api.contentStarters()).singleWhere((s) => s.id == 'learning-basics-v1');
      final installed = await api.installContentStarter(starter.id, 'live-starter');
      expect((await api.installContentStarter(starter.id, 'live-starter')).id, installed.id);
      expect(
        (await api.feed(requestId: 'starter-study', deckId: installed.id, limit: 1)).items.single.card.published,
        true,
      );
      final deck = await api.createContentDeck('Live authored', '', 'en-US');
      final draft = await api.saveContentCard(
        CardSave(
          card: CardDraft(
            deckId: deck.id,
            front: const CardFace(title: 'Question'),
            back: const CardFace(title: 'Answer'),
          ),
          provenance: const ContentProvenance(method: 'manual', rights: 'Apache-2.0'),
        ),
      );
      expect(draft.published, false);
      expect((await api.stats(deckId: deck.id)).totalCards, 0);
      final published = await api.publishContentCard(
        draft.id,
        PublicationCommand(expectedRevision: draft.revision, publish: true),
      );
      expect((await api.feed(requestId: 'manual-study', deckId: deck.id, limit: 1)).items.single.card.id, published.id);
      final report = await api.reportContent(
        published.id,
        ReportCreate(observedRevision: draft.revision, text: 'Correction request'),
      );
      final corrected = await api.saveContentCard(
        CardSave(card: CardDraft.fromCard(published), publish: true, reportId: report.id),
      );
      expect((await api.contentReports(published.id)).single.correctedRevision, corrected.revision);
      await expectLater(
        api.saveContentCard(CardSave(card: CardDraft.fromCard(published), publish: true)),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 409)),
      );
      final input = ContentImport(
        pack: PortableDeckPack.fromJson(loadFixture('portable-deck-pack.json')),
        idempotencyKey: 'live-import',
      );
      final imported = await api.importContent(input);
      expect((await api.importContent(input)).id, imported.id);
      expect((await api.stats(deckId: imported.id)).totalCards, 0);
      expect((await api.contentCards(imported.id)).every((c) => !c.published), true);
      final exported = await api.exportPortableDeck(imported.id);
      expect(exported.version, '2.1');
      expect(exported.content.version, '1.1');
      final publisher = CommunityRepository(api);
      Future<PublicDeckDetail> share(LearnCard card, PublicationTarget target) async {
        final proposal = await publisher.propose(
          CommunityProposalRequest(
            target: target,
            sourceDeckId: deck.id,
            sourceDeckRevision: deck.revision!,
            cards: [CommunitySourceCard(cardId: card.id, revision: card.revision)],
            title: deck.title,
            description: 'Fixture for Community updates',
            tags: const ['practice'],
            language: 'en-US',
            pseudonym: 'Sample author',
            credits: 'Original exercise',
            sources: const ['Original exercise notes'],
            rightsStatement: 'Original writing',
            modificationNote: 'Exercise edition',
          ),
        );
        return publisher.approve(
          CommunityApproval(
            proposalId: proposal.receipt.proposalId,
            snapshotDigest: proposal.receipt.snapshotDigest,
            license: CommunityLicense.ccBySa40,
          ),
        );
      }

      final firstVersion = await share(corrected, const PublishTarget());
      final learningRoot = await public.registerSession(
        const RegisterRequest(
          email: 'learner-live@example.com',
          password: 'learner-test-password-long',
          displayName: 'Learner',
        ),
      );
      final learnerAccount = client(url, learningRoot.accessToken);
      final learnerWorkspace = await learnerAccount.selectWorkspace(
        (await learnerAccount.memberships()).single.tenantId,
      );
      final learner = client(url, learnerWorkspace.accessToken);
      final community = CommunityRepository(learner);
      final join = CommunityFork(publicDeckId: firstVersion.publicDeckId, publicVersion: firstVersion.publicVersion);
      expect((await community.forkOverlap(join)).decks, isEmpty);
      final copy = await community.fork(join);
      final priorCard = (await learner.contentCards(copy.deckId)).single;
      expect((await community.forkOverlap(join)).decks, isEmpty);
      expect((await community.fork(join)).deckId, copy.deckId);
      final overlap = await publisher.forkOverlap(join);
      expect(overlap.decks.single.deckId, deck.id);
      expect(overlap.decks.single.matchingCards, 1);
      expect(overlap.decks.single.sameLineage, isTrue);

      final edited = await api.saveContentCard(
        CardSave(
          card: CardDraft(
            id: corrected.id,
            deckId: deck.id,
            expectedRevision: corrected.revision,
            front: const CardFace(title: 'Question'),
            back: const CardFace(
              blocks: [CodeBlock(language: 'bash', source: 'find . -type f')],
            ),
          ),
          provenance: const ContentProvenance(method: 'manual', rights: 'Apache-2.0'),
          publish: true,
        ),
      );
      final secondVersion = await share(edited, UpdateTarget(firstVersion.publicDeckId, firstVersion.publicVersion));
      final diff = await community.forkDiff(
        CommunityForkUpdate(
          deckId: copy.deckId,
          publicDeckId: copy.publicDeckId,
          publicVersion: secondVersion.publicVersion,
        ),
      );
      expect(diff.edited, 1);
      expect(diff.entries.single.changes.single.after, [
        (text: 'find . -type f', code: true),
        (text: 'language: bash', code: false),
      ]);
      final applied = await community.updateFork(
        CommunityForkUpdate(
          deckId: copy.deckId,
          publicDeckId: copy.publicDeckId,
          publicVersion: secondVersion.publicVersion,
          previewToken: diff.previewToken,
        ),
      );
      expect(applied.updated, 1);
      expect((await learner.contentCards(copy.deckId)).single.id, priorCard.id);
      await stop();
      final restarted = client(await start(), token);
      expect((await restarted.card(edited.id)).revision, edited.revision);
      expect((await restarted.installContentStarter(starter.id, 'live-starter')).id, installed.id);
      expect((await restarted.importContent(input)).id, imported.id);
    } catch (error) {
      throw TestFailure('$lastPath: $error');
    } finally {
      await stop();
      await dir.delete(recursive: true);
    }
  });
}
