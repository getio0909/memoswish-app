/// 私有内容入口；同一页面内切换编辑，整个私有树随会话替换而销毁。
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/json.dart';
import '../../domain/domain.dart';
import '../../domain/repositories/content_repository.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../providers.dart';
import 'card_editor_controller.dart';
import 'content_providers.dart';

class ContentScreen extends ConsumerStatefulWidget {
  const ContentScreen({super.key, this.initialCard, this.initialDeckId});
  final LearnCard? initialCard;
  final String? initialDeckId;
  @override
  ConsumerState<ContentScreen> createState() => _ContentScreenState();
}

class _ContentScreenState extends ConsumerState<ContentScreen> {
  late final Object? originalSession;
  @override
  void initState() {
    super.initState();
    originalSession = ref.read(sessionProvider);
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final s = stringsOf(context);
    if (!identical(session, originalSession) ||
        session == null ||
        session.mode == ConnectionMode.demo ||
        !(session.serverInfo.contentLifecycle ?? false)) {
      return Scaffold(
        appBar: ReadingLayout.appBar(context, title: s.contentTitle),
        body: Padding(padding: const EdgeInsets.all(24), child: Text(s.contentUnavailable)),
      );
    }
    return _Workspace(
      key: ObjectKey(session),
      repository: ref.watch(contentRepositoryProvider),
      canEdit: session.user?.role != 'learner',
      initialCard: widget.initialCard,
      initialDeckId: widget.initialDeckId,
      scopeIdentity: session,
    );
  }
}

class _Workspace extends StatefulWidget {
  const _Workspace({
    super.key,
    required this.repository,
    required this.canEdit,
    required this.scopeIdentity,
    this.initialCard,
    this.initialDeckId,
  });
  final ContentRepository repository;
  final bool canEdit;
  final Object scopeIdentity;
  final LearnCard? initialCard;
  final String? initialDeckId;
  @override
  State<_Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<_Workspace> {
  List<Deck> decks = [];
  List<LearnCard> cards = [];
  List<StarterDeck> starters = [];
  Deck? deck;
  Deck? deckConflict;
  LearnCard? selected;
  String mode = 'home';
  bool busy = false, failed = false;
  int offset = 0, _generation = 0;
  final title = TextEditingController(),
      description = TextEditingController(),
      language = TextEditingController(text: 'zh-CN'),
      packText = TextEditingController();
  final Map<String, String> installKeys = {};
  String? importKey, importIdentity;
  @override
  void initState() {
    super.initState();
    selected = widget.initialCard;
    if (selected != null) mode = 'card';
    _load();
  }

  @override
  void dispose() {
    _generation++;
    title.dispose();
    description.dispose();
    language.dispose();
    packText.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() operation) async {
    if (busy) return;
    final generation = ++_generation;
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      await operation();
    } catch (_) {
      if (mounted && generation == _generation) setState(() => failed = true);
    } finally {
      if (mounted && generation == _generation) setState(() => busy = false);
    }
  }

  Future<void> _load() async {
    await _run(() async {
      final result = await widget.repository.decks();
      if (!mounted) return;
      setState(() => decks = result);
      final initialDeck = result.where((deck) => deck.id == widget.initialDeckId).firstOrNull;
      if (initialDeck != null && mode == 'home') await _readDeckCards(initialDeck, 0);
    });
  }

  Future<void> _openDeck(Deck value, {int start = 0}) => _run(() => _readDeckCards(value, start));

  Future<void> _readDeckCards(Deck value, int start) async {
    final result = await widget.repository.cards(value.id, offset: start);
    if (mounted) {
      setState(() {
        deck = value;
        cards = result;
        offset = start;
        mode = 'deck';
      });
    }
  }

  void _back() {
    setState(() {
      selected = null;
      mode = deck == null ? 'home' : 'deck';
      deckConflict = null;
    });
  }

  Widget _button(String label, VoidCallback? action) => FilledButton.tonal(
    style: const ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(ReadingLayout.touchTarget, ReadingLayout.touchTarget)),
    ),
    onPressed: busy ? null : action,
    child: Text(label),
  );
  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    if (mode == 'card') {
      return Scaffold(
        appBar: ReadingLayout.appBar(
          context,
          title: s.contentTitle,
          leading: BackButton(onPressed: _back),
        ),
        body: CardEditorPanel(
          key: ValueKey(selected?.id ?? 'new-${deck!.id}'),
          repository: widget.repository,
          deckId: selected?.deckId ?? deck!.id,
          initial: selected,
          canEdit: widget.canEdit,
        ),
      );
    }
    final children = <Widget>[
      Text(s.contentPrivate),
      if (busy) const LinearProgressIndicator(),
      if (failed && mode != 'import-result') ...[Text(s.contentError), _button(s.contentRetry, _load)],
    ];
    switch (mode) {
      case 'home':
        children.addAll([
          if (decks.isEmpty) Text(s.contentEmpty),
          if (widget.canEdit)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _button(s.contentCreate, () {
                  title.clear();
                  description.clear();
                  language.text = 'zh-CN';
                  setState(() => mode = 'create');
                }),
                _button(
                  s.contentStarter,
                  () => _run(() async {
                    final result = await widget.repository.starters();
                    if (mounted) {
                      setState(() {
                        starters = result;
                        mode = 'starter';
                      });
                    }
                  }),
                ),
                _button(s.contentImport, () => setState(() => mode = 'import')),
                _button(s.contentAgent, () => setState(() => mode = 'agent')),
              ],
            ),
          for (final item in decks)
            ListTile(
              title: Text(item.title),
              subtitle: Text(item.description),
              onTap: busy ? null : () => _openDeck(item),
            ),
          _button(s.contentRetry, _load),
        ]);
      case 'import-result':
        children.addAll([
          Text(deck!.title, style: Theme.of(context).textTheme.headlineSmall),
          if (failed) ...[
            Semantics(liveRegion: true, child: Text(s.contentImportedCardsError)),
            _button(s.contentRetry, () => _openDeck(deck!)),
          ],
        ]);
      case 'deck':
        children.addAll([
          _button(s.contentStudy, () => Navigator.of(context).pop(deck!.id)),
          Text(deck!.title, style: Theme.of(context).textTheme.headlineSmall),
          if (widget.canEdit)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _button(
                  s.contentAddCard,
                  () => setState(() {
                    selected = null;
                    mode = 'card';
                  }),
                ),
                _button(s.contentEditDeck, () {
                  title.text = deck!.title;
                  description.text = deck!.description;
                  language.text = deck!.language;
                  setState(() => mode = 'edit-deck');
                }),
              ],
            ),
          for (final item in cards)
            ListTile(
              title: Text(item.front.title),
              subtitle: Text('${item.published ? s.contentPublished : s.contentDraft} · r${item.revision}'),
              onTap: busy
                  ? null
                  : () => setState(() {
                      selected = item;
                      mode = 'card';
                    }),
            ),
          Wrap(
            spacing: 8,
            children: [
              _button(s.contentFirst, () => _openDeck(deck!)),
              if (cards.length == 50) _button(s.contentMore, () => _openDeck(deck!, start: offset + 50)),
            ],
          ),
        ]);
      case 'create':
      case 'edit-deck':
        children.addAll([
          if (mode == 'edit-deck' && failed)
            _button(
              s.contentCheckCurrentDeck,
              () => _run(() async {
                final current = await widget.repository.decks();
                for (final candidate in current) {
                  if (candidate.id == deck!.id && mounted) {
                    setState(() => deckConflict = candidate);
                    break;
                  }
                }
              }),
            ),
          if (mode == 'edit-deck' && deckConflict != null) ...[
            Text(s.contentConflict),
            SelectableText(
              'r${deckConflict!.revision}\n${deckConflict!.title}\n${deckConflict!.description}\n${deckConflict!.language}',
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _button(
                  s.contentReload,
                  () => setState(() {
                    deck = deckConflict;
                    deckConflict = null;
                    failed = false;
                    title.text = deck!.title;
                    description.text = deck!.description;
                    language.text = deck!.language;
                  }),
                ),
                _button(
                  s.contentReapply,
                  () => setState(() {
                    deck = deckConflict;
                    deckConflict = null;
                    failed = false;
                  }),
                ),
              ],
            ),
          ],
          TextField(
            controller: title,
            decoration: InputDecoration(labelText: s.contentDeckTitle),
            maxLength: 200,
          ),
          TextField(
            controller: description,
            decoration: InputDecoration(labelText: s.contentDescription),
            maxLines: 3,
          ),
          TextField(
            controller: language,
            decoration: InputDecoration(labelText: s.contentLanguage),
            maxLength: 64,
          ),
          _button(
            s.contentCreateAction,
            () => _run(() async {
              final result = mode == 'create'
                  ? await widget.repository.createDeck(title.text, description.text, language.text)
                  : await widget.repository.editDeck(
                      deck!,
                      DeckEdit(
                        // 缺少服务端版本时发送无效前置条件，禁止猜测版本覆盖内容。
                        expectedRevision: deck!.revision ?? 0,
                        title: title.text,
                        description: description.text,
                        language: language.text,
                      ),
                    );
              if (mounted) {
                setState(() {
                  deck = result;
                  cards = [];
                  mode = 'deck';
                });
              }
            }),
          ),
        ]);
      case 'starter':
        children.addAll([
          for (final item in starters)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.title),
                    Text(item.description),
                    Text('${item.attribution} · ${item.rights}'),
                    _button(
                      s.contentInstall,
                      () => _run(() async {
                        final result = await widget.repository.install(
                          item.id,
                          installKeys.putIfAbsent(item.id, () => const Uuid().v4()),
                        );
                        if (mounted) {
                          Navigator.of(this.context).pop(result.id);
                        }
                      }),
                    ),
                  ],
                ),
              ),
            ),
        ]);
      case 'import':
        children.addAll([
          Text(s.contentImportHint),
          TextField(
            controller: packText,
            maxLines: 12,
            decoration: InputDecoration(labelText: s.contentImport),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final publish in [false, true])
                _button(
                  publish ? s.contentImportPublish : s.contentImportDraft,
                  () => _run(() async {
                    if (utf8.encode(packText.text).length > 15 * 1024 * 1024) {
                      throw const FormatException('Import exceeds 15 MiB');
                    }
                    final json = asJsonMap(jsonDecode(packText.text));
                    final identity = '${publish.toString()}:${packText.text}';
                    if (importIdentity != identity) {
                      importIdentity = identity;
                      importKey = const Uuid().v4();
                    }
                    final Deck result;
                    if (json.containsKey('apkg_base64')) {
                      final source = ApkgImportRequest.fromJson(json);
                      result = await widget.repository.importApkg(
                        ContentApkgImport(
                          apkg: ApkgImportRequest(
                            apkgBase64: source.apkgBase64,
                            title: source.title,
                            language: source.language,
                            requestId: importKey,
                          ),
                          publish: publish,
                        ),
                      );
                    } else {
                      final pack = json.containsKey('content')
                          ? PortableDeckPack.fromJson(json)
                          : PortableDeckPack(
                              version: json['version'] == '1.1' ? '2.1' : '2.0',
                              content: DeckPack.fromJson(json),
                              media: const [],
                            );
                      result = await widget.repository.importPack(
                        ContentImport(pack: pack, idempotencyKey: importKey!, publish: publish),
                      );
                    }
                    if (!mounted) return;
                    // 导入已成功，接下来的读取失败只允许重试卡片请求。
                    setState(() {
                      deck = result;
                      mode = 'import-result';
                    });
                    await _readDeckCards(result, 0);
                  }),
                ),
            ],
          ),
        ]);
      case 'agent':
        children.addAll([Text(s.contentAgentHint(s.brand)), SelectableText(s.contentAgentRecipe)]);
    }
    return Scaffold(
      appBar: ReadingLayout.appBar(
        context,
        title: s.contentTitle,
        leading: mode == 'home'
            ? null
            : BackButton(
                onPressed: busy
                    ? null
                    : () {
                        if (mode == 'deck' || mode == 'import-result') {
                          setState(() {
                            deck = null;
                            mode = 'home';
                          });
                          _load();
                        } else {
                          _back();
                        }
                      },
              ),
      ),
      body: SafeArea(
        child: ScreenList(
          key: ValueKey(mode == 'import' ? 'import' : 'workspace'),
          padding: const EdgeInsets.all(20),
          children: [for (final child in children) Padding(padding: const EdgeInsets.only(bottom: 16), child: child)],
        ),
      ),
    );
  }
}

enum _ContentNotice { saved, reportSent }

class CardEditorPanel extends StatefulWidget {
  const CardEditorPanel({
    super.key,
    required this.repository,
    required this.deckId,
    required this.canEdit,
    this.initial,
  });
  final ContentRepository repository;
  final String deckId;
  final bool canEdit;
  final LearnCard? initial;
  @override
  State<CardEditorPanel> createState() => _CardEditorPanelState();
}

class _CardEditorPanelState extends State<CardEditorPanel> {
  late final CardEditorController editor;
  late final TextEditingController front, frontBody, back, backBody, sources, attribution, rights;
  final reportText = TextEditingController();
  List<ContentReport> reports = [];
  List<CardRevision> history = [];
  bool reportsHaveMore = false, historyHasMore = false;
  String? resolving;
  _ContentNotice? message;
  bool busy = false;
  Object? failure;
  @override
  void initState() {
    super.initState();
    editor = CardEditorController(widget.repository, deckId: widget.deckId, initial: widget.initial);
    front = TextEditingController(text: editor.frontTitle);
    frontBody = TextEditingController(text: editor.frontText);
    back = TextEditingController(text: editor.backTitle);
    backBody = TextEditingController(text: editor.backText);
    final p = widget.initial?.content?.provenance;
    sources = TextEditingController(text: p?.sources.join('\n'));
    attribution = TextEditingController(text: p?.attribution);
    rights = TextEditingController(text: p?.rights);
  }

  @override
  void dispose() {
    editor.dispose();
    for (final field in [front, frontBody, back, backBody, sources, attribution, rights, reportText]) {
      field.dispose();
    }
    super.dispose();
  }

  void _sync() {
    front.text = editor.frontTitle;
    frontBody.text = editor.frontText;
    back.text = editor.backTitle;
    backBody.text = editor.backText;
  }

  List<String> get _sources => sources.text.split('\n').map((v) => v.trim()).where((v) => v.isNotEmpty).toList();
  Future<void> _run(Future<void> Function() work) async {
    if (busy) return;
    setState(() {
      busy = true;
      failure = null;
      message = null;
    });
    try {
      await work();
    } catch (e) {
      if (mounted) failure = e;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _save(bool publish) async {
    await _run(() async {
      editor.frontTitle = front.text;
      editor.frontText = frontBody.text;
      editor.backTitle = back.text;
      editor.backText = backBody.text;
      final old = editor.source?.content?.provenance;
      final result = await editor.save(
        publish: publish,
        reportId: resolving,
        provenance: ContentProvenance(
          method: old?.method ?? (editor.source == null ? 'manual' : 'unknown'),
          sources: _sources,
          attribution: attribution.text,
          rights: rights.text,
          sourceId: old?.sourceId,
          sourceIdIsDigest: old?.sourceIdIsDigest ?? false,
          sourceRevision: old?.sourceRevision,
          providerClaim: old?.providerClaim,
          sourceGenerationClaim: old?.sourceGenerationClaim,
          sourcePublicationClaim: old?.sourcePublicationClaim,
        ),
      );
      if (!mounted) return;
      if (result != null) {
        resolving = null;
        message = _ContentNotice.saved;
        _sync();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context), c = editor.source;
    final fields = <Widget>[
      if (busy) const LinearProgressIndicator(),
      if (message != null)
        Semantics(
          liveRegion: true,
          child: Text(switch (message!) {
            _ContentNotice.saved => s.contentSaved,
            _ContentNotice.reportSent => s.contentReportSent,
          }, key: const ValueKey('content-result')),
        ),
      if (failure != null || editor.error != null)
        Semantics(liveRegion: true, child: Text(editor.current == null ? s.contentError : s.contentConflict)),
      if (editor.current case final current?) ...[
        SelectableText(
          'r${current.revision}\n${current.front.title}\n${current.front.primaryText}\n${current.back.title}\n${current.back.primaryText}',
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            TextButton(
              style: const ButtonStyle(
                minimumSize: WidgetStatePropertyAll(Size(ReadingLayout.touchTarget, ReadingLayout.touchTarget)),
              ),
              onPressed: busy
                  ? null
                  : () {
                      setState(() {
                        editor.reload();
                        _sync();
                        final p = editor.source?.content?.provenance;
                        sources.text = p?.sources.join('\n') ?? '';
                        attribution.text = p?.attribution ?? '';
                        rights.text = p?.rights ?? '';
                        resolving = null;
                      });
                    },
              child: Text(s.contentReload),
            ),
            TextButton(
              style: const ButtonStyle(
                minimumSize: WidgetStatePropertyAll(Size(ReadingLayout.touchTarget, ReadingLayout.touchTarget)),
              ),
              onPressed: busy ? null : () => setState(editor.reapply),
              child: Text(s.contentReapply),
            ),
          ],
        ),
      ],
      if (c != null) Text('${c.published ? s.contentPublished : s.contentDraft} · r${c.revision}'),
      if (editor.rich) Text(s.contentRich),
      for (final (field, label, body) in [
        (front, s.contentFront, false),
        (frontBody, s.contentFrontBody, true),
        (back, s.contentBack, false),
        (backBody, s.contentBackBody, true),
      ])
        TextField(
          controller: field,
          readOnly: !widget.canEdit || (editor.rich && body),
          maxLines: body ? 5 : 2,
          maxLength: body ? 8000 : 200,
          decoration: InputDecoration(labelText: label),
        ),
      Text(s.contentOrigin, style: Theme.of(context).textTheme.titleMedium),
      Text(c?.content?.provenance.method.isNotEmpty == true ? c!.content!.provenance.method : s.contentUnknown),
      Text(s.contentClaims),
      if (c?.content?.observedGeneration != null) Text(s.contentServerGeneration(c!.content!.observedGeneration!)),
      if (c?.content?.provenance.sourceGenerationClaim != null)
        Text(s.contentImportedGeneration(c!.content!.provenance.sourceGenerationClaim!)),
      TextField(
        controller: sources,
        readOnly: !widget.canEdit,
        maxLines: 3,
        decoration: InputDecoration(labelText: s.contentProvenance),
      ),
      TextField(
        controller: attribution,
        readOnly: !widget.canEdit,
        decoration: InputDecoration(labelText: s.contentAttribution),
      ),
      TextField(
        controller: rights,
        readOnly: !widget.canEdit,
        decoration: InputDecoration(labelText: s.contentRights),
      ),
      if (resolving != null) Text('${s.contentCorrecting}: $resolving'),
      if (widget.canEdit)
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(
              style: const ButtonStyle(
                minimumSize: WidgetStatePropertyAll(Size(ReadingLayout.touchTarget, ReadingLayout.touchTarget)),
              ),
              key: const ValueKey('save-draft'),
              onPressed: busy ? null : () => _save(false),
              child: Text(s.contentSaveDraft),
            ),
            FilledButton(
              style: const ButtonStyle(
                minimumSize: WidgetStatePropertyAll(Size(ReadingLayout.touchTarget, ReadingLayout.touchTarget)),
              ),
              key: const ValueKey('save-publish'),
              onPressed: busy ? null : () => _save(true),
              child: Text(s.contentSavePublish),
            ),
          ],
        ),
      if (widget.canEdit && c != null && c.published)
        OutlinedButton(
          style: const ButtonStyle(
            minimumSize: WidgetStatePropertyAll(Size(ReadingLayout.touchTarget, ReadingLayout.touchTarget)),
          ),
          onPressed: busy
              ? null
              : () => _run(() async {
                  final result = await widget.repository.publish(c, false);
                  if (mounted) {
                    editor.source = result;
                    message = _ContentNotice.saved;
                  }
                }),
          child: Text(s.contentWithdraw),
        ),
      if (c != null) ...[
        TextField(
          controller: reportText,
          maxLines: 3,
          decoration: InputDecoration(labelText: s.contentReportText),
        ),
        OutlinedButton(
          style: const ButtonStyle(
            minimumSize: WidgetStatePropertyAll(Size(ReadingLayout.touchTarget, ReadingLayout.touchTarget)),
          ),
          onPressed: busy
              ? null
              : () => _run(() async {
                  await widget.repository.report(c, reportText.text, _sources);
                  if (mounted) {
                    reportText.clear();
                    message = _ContentNotice.reportSent;
                  }
                }),
          child: Text(s.contentReport),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              style: const ButtonStyle(
                minimumSize: WidgetStatePropertyAll(Size(ReadingLayout.touchTarget, ReadingLayout.touchTarget)),
              ),
              onPressed: busy
                  ? null
                  : () => _run(() async {
                      final result = await widget.repository.reports(c.id);
                      if (mounted) {
                        reports = result;
                        reportsHaveMore = result.length == 50;
                      }
                    }),
              child: Text(s.contentReports),
            ),
            if (widget.canEdit)
              OutlinedButton(
                style: const ButtonStyle(
                  minimumSize: WidgetStatePropertyAll(Size(ReadingLayout.touchTarget, ReadingLayout.touchTarget)),
                ),
                onPressed: busy
                    ? null
                    : () => _run(() async {
                        final result = await widget.repository.revisions(c.id);
                        if (mounted) {
                          history = result;
                          historyHasMore = result.length == 50;
                        }
                      }),
                child: Text(s.contentHistory),
              ),
          ],
        ),
        for (final report in reports)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('r${report.observedRevision}: ${report.text}'),
                  if (!report.evidenceAvailable) Text(s.contentEvidenceMissing),
                  if (report.correctedRevision != null) Text('${s.contentCorrected} ${report.correctedRevision}'),
                  if (widget.canEdit && report.correctedRevision == null)
                    TextButton(
                      style: const ButtonStyle(
                        minimumSize: WidgetStatePropertyAll(Size(ReadingLayout.touchTarget, ReadingLayout.touchTarget)),
                      ),
                      onPressed: busy ? null : () => setState(() => resolving = report.id),
                      child: Text(s.contentCorrect),
                    ),
                ],
              ),
            ),
          ),
        if (reportsHaveMore)
          TextButton(
            style: const ButtonStyle(
              minimumSize: WidgetStatePropertyAll(Size(ReadingLayout.touchTarget, ReadingLayout.touchTarget)),
            ),
            key: const ValueKey('reports-more'),
            onPressed: busy
                ? null
                : () => _run(() async {
                    final result = await widget.repository.reports(c.id, offset: reports.length);
                    if (mounted) {
                      reports = [...reports, ...result];
                      reportsHaveMore = result.length == 50;
                    }
                  }),
            child: Text(s.contentMore),
          ),
        for (final revision in history)
          SelectableText(
            'r${revision.revision}\n${revision.card.front.title}\n${revision.card.front.primaryText}\n${revision.card.back.title}\n${revision.card.back.primaryText}',
          ),
        if (historyHasMore)
          TextButton(
            style: const ButtonStyle(
              minimumSize: WidgetStatePropertyAll(Size(ReadingLayout.touchTarget, ReadingLayout.touchTarget)),
            ),
            key: const ValueKey('history-more'),
            onPressed: busy
                ? null
                : () => _run(() async {
                    final result = await widget.repository.revisions(c.id, before: history.last.revision);
                    if (mounted) {
                      history = [...history, ...result];
                      historyHasMore = result.length == 50;
                    }
                  }),
            child: Text(s.contentMore),
          ),
      ],
    ];
    return SafeArea(
      child: ScreenList(
        padding: const EdgeInsets.all(20),
        children: [for (final field in fields) Padding(padding: const EdgeInsets.only(bottom: 16), child: field)],
      ),
    );
  }
}
