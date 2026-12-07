import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../../domain/domain.dart';
import '../l10n/localization.dart';
import '../providers.dart';
import 'community_common.dart';
import 'community_providers.dart';
import 'publish_sheet.dart';

class CommunityCatalogScreen extends ConsumerStatefulWidget {
  const CommunityCatalogScreen({super.key});
  @override
  ConsumerState<CommunityCatalogScreen> createState() => _CommunityCatalogState();
}

class _CommunityCatalogState extends ConsumerState<CommunityCatalogScreen> {
  final _language = TextEditingController(), _tag = TextEditingController();
  String? _filterLanguage, _filterTag;
  List<PublicDeckSummary> _items = [];
  String? _cursor;
  Object? _error;
  bool _busy = false, _following = false;
  int _generation = 0;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool more = false}) async {
    final gen = ++_generation;
    final cursor = more ? _cursor : null;
    setState(() {
      _busy = true;
      _error = null;
      if (!more) {
        _items = [];
        _cursor = null;
      }
    });
    try {
      final page = await ref
          .read(communityRepositoryProvider)
          .catalog(PublicCatalogQuery(language: _filterLanguage, tag: _filterTag, cursor: cursor));
      if (mounted && gen == _generation) {
        setState(() {
          _items = [..._items, ...page.items];
          _cursor = page.nextCursor;
        });
      }
    } catch (e) {
      if (mounted && gen == _generation) setState(() => _error = e);
    } finally {
      if (mounted && gen == _generation) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _language.dispose();
    _tag.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    if (!ref.watch(communityVisibleProvider)) return Scaffold(appBar: AppBar(title: Text(s.communityTitle)));
    final subs = ref.watch(subscriptionsProvider);
    ref.listen(communityRevisionProvider, (_, _) => _load());
    final list = _following
        ? [for (final e in subs.asData?.value.values ?? <CommunitySubscriptionEntry>[]) e.deck]
        : _items;
    return Scaffold(
      appBar: AppBar(
        title: Text(s.communityTitle),
        actions: [
          if ({'admin', 'owner'}.contains(ref.watch(sessionProvider)?.user?.role))
            IconButton(
              tooltip: s.communityPublish,
              onPressed: () => openPublishSheet(context),
              icon: const Icon(Icons.publish),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FilterChip(
            label: Text(s.communityFollowing),
            selected: _following,
            onSelected: (v) => setState(() => _following = v),
          ),
          if (!_following) ...[
            TextField(
              controller: _language,
              decoration: InputDecoration(labelText: s.communityLanguage),
            ),
            TextField(
              controller: _tag,
              decoration: InputDecoration(labelText: s.communityTag),
            ),
            TextButton(
              onPressed: () {
                _filterLanguage = _language.text.trim().isEmpty ? null : _language.text.trim();
                _filterTag = _tag.text.trim().isEmpty ? null : _tag.text.trim();
                _load();
              },
              child: Text(s.communityFilter),
            ),
          ],
          if (_following && subs.hasError) ...[
            Text(communityError(context, subs.error!)),
            TextButton(onPressed: () => ref.invalidate(subscriptionsProvider), child: Text(s.retry)),
          ],
          if (_following ? subs.isLoading : _busy) const LinearProgressIndicator(),
          if (!_following && _error != null) ...[
            Text(communityError(context, _error!)),
            TextButton(
              onPressed: () => _load(more: _cursor != null),
              child: Text(s.retry),
            ),
          ],
          if (list.isEmpty && (_following ? subs.asData != null : !_busy && _error == null && _cursor == null))
            Text(
              _following
                  ? s.communityFollowingEmpty
                  : _filterLanguage != null || _filterTag != null
                  ? s.communityNoMatches
                  : s.communityEmpty,
            ),
          for (final deck in list)
            ListTile(
              title: Text(deck.title),
              subtitle: Text(
                [
                  deck.author.pseudonym,
                  deck.language,
                  ...deck.tags,
                  s.communityAddedCount(deck.addedByCount),
                ].join(' · '),
              ),
              trailing: subs.asData?.value[deck.publicDeckId]?.hasNewVersion == true ? Text(s.communityNew) : null,
              onTap: () => openCommunityDetail(context, deck.publicDeckId),
            ),
          if (!_following && _cursor != null)
            TextButton(onPressed: _busy ? null : () => _load(more: true), child: Text(s.communityMore)),
        ],
      ),
    );
  }
}

Future<void> openCommunityDetail(BuildContext context, String id) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CommunityDeckScreen(id: id)));

class CommunityDeckScreen extends ConsumerStatefulWidget {
  const CommunityDeckScreen({super.key, required this.id});
  final String id;
  @override
  ConsumerState<CommunityDeckScreen> createState() => _CommunityDeckState();
}

class _CommunityDeckState extends ConsumerState<CommunityDeckScreen> {
  late Future<PublicDeckDetail> _detail;
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    _detail = ref.read(communityRepositoryProvider).detail(widget.id);
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) communityToast(context, communityError(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _reason() async {
    var reason = '';
    final s = stringsOf(context);
    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(s.communityReport),
          content: TextField(
            decoration: InputDecoration(labelText: s.communityReason),
            onChanged: (v) => update(() => reason = v.trim()),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancelAction)),
            FilledButton(
              onPressed: reason.isEmpty ? null : () => Navigator.pop(ctx, reason),
              child: Text(s.communityReport),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    if (!ref.watch(communityVisibleProvider)) return Scaffold(appBar: AppBar());
    final repo = ref.watch(communityRepositoryProvider);
    final subs = ref.watch(subscriptionsProvider);
    return Scaffold(
      appBar: AppBar(title: Text(s.communityPreview)),
      body: FutureBuilder(
        future: _detail,
        builder: (ctx, snap) {
          if (snap.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(switch (snap.error!) {
                    ApiException(statusCode: 404) => s.communityDeckUnavailable,
                    final error => communityError(context, error),
                  }),
                  TextButton(onPressed: () => setState(() => _detail = repo.detail(widget.id)), child: Text(s.retry)),
                ],
              ),
            );
          }
          final deck = snap.data;
          if (deck == null) return const Center(child: CircularProgressIndicator());
          final id = deck.publicDeckId, version = deck.publicVersion;
          final followed = subs.asData?.value[id];
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('${s.communityVersion(version)} · ${s.communityAddedCount(deck.addedByCount)}'),
              if (followed?.hasNewVersion == true) Text(s.communityNew),
              Wrap(
                children: [
                  FilledButton(
                    onPressed: _busy
                        ? null
                        : () => _run(
                            () =>
                                addCommunityDeck(context, ref, CommunityFork(publicDeckId: id, publicVersion: version)),
                          ),
                    child: Text(s.communityAdd),
                  ),
                  OutlinedButton(
                    onPressed: _busy || !subs.hasValue
                        ? null
                        : () => _run(() async {
                            await repo.subscribe(CommunitySubscription(publicDeckId: id, subscribed: followed == null));
                            if (mounted) ref.invalidate(subscriptionsProvider);
                          }),
                    child: Text(followed == null ? s.communityFollow : s.communityUnfollow),
                  ),
                  TextButton(
                    onPressed: () => _run(() => copyCommunityLink(context, repo.shareLink(id))),
                    child: Text(s.communityCopy),
                  ),
                ],
              ),
              if (subs.hasError)
                TextButton(onPressed: () => ref.invalidate(subscriptionsProvider), child: Text(s.retry)),
              ...snapshotWidgets(context, deck.snapshot),
              Wrap(
                children: [
                  for (final hide in [true, false])
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => _run(() async {
                              if (hide) {
                                await repo.hide(CommunityHide(publicDeckId: id, hidden: true));
                              } else {
                                await repo.block(
                                  CommunityBlock(
                                    publicAuthorId: deck.snapshot.attribution.author.publicAuthorId,
                                    blocked: true,
                                  ),
                                );
                              }
                              if (!context.mounted) return;
                              ref.invalidate(subscriptionsProvider);
                              ref.read(communityRevisionProvider.notifier).changed();
                              Navigator.pop(context);
                              communityToast(context, s.communityDone);
                            }),
                      child: Text(hide ? s.communityHide : s.communityBlock),
                    ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                            final reason = await _reason();
                            if (reason == null || !mounted) return;
                            await repo.report(
                              CommunityReport(publicDeckId: id, publicVersion: version, reason: reason),
                            );
                            if (context.mounted) communityToast(context, s.communityDone);
                          }),
                    child: Text(s.communityReport),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
