/// 私有内容入口；同一页面内切换编辑，整个私有树随会话替换而销毁。
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/json.dart';
import '../../data/storage/deck_files.dart';
import '../../domain/domain.dart';
import '../../domain/repositories/content_repository.dart';
import '../accessibility/motion.dart';
import '../l10n/localization.dart';
import '../layout/deck_labels.dart';
import '../layout/file_target.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../layout/section_card.dart';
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
      files: ref.watch(deckFileTransferProvider),
      canEdit: session.user?.role != 'learner',
      canDeleteDecks: session.serverInfo.supportsStudyInsights,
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
    required this.files,
    required this.canEdit,
    required this.canDeleteDecks,
    required this.scopeIdentity,
    this.initialCard,
    this.initialDeckId,
  });
  final ContentRepository repository;
  final DeckFileTransfer files;
  final bool canEdit;
  final bool canDeleteDecks;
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
  bool busy = false, failed = false, cardsHaveMore = false;
  int offset = 0, _generation = 0, _deckVisit = 0;
  final title = TextEditingController(),
      description = TextEditingController(),
      language = TextEditingController(),
      packText = TextEditingController(),
      listText = TextEditingController();
  final Map<String, String> installKeys = {};
  String? importKey, importIdentity;
  List<PortableDeckPack> listPacks = const [];
  DeckFile? importFile, listFile;
  bool twoWay = false;
  String? fileNotice;
  WordList wordList = (entries: const [], skipped: 0);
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
    listText.dispose();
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

  Future<void> _openDeck(Deck value, {int start = 0}) {
    if (start == 0) _deckVisit++;
    return _run(() => _readDeckCards(value, start));
  }

  /// 首页替换清单；后续页追加到已读卡片之后，与报告和历史清单的分页一致。
  Future<void> _readDeckCards(Deck value, int start) async {
    final result = await widget.repository.cards(value.id, offset: start);
    if (mounted) {
      setState(() {
        deck = value;
        cards = start == 0 ? result : [...cards, ...result.where((card) => !cards.any((seen) => seen.id == card.id))];
        offset = start;
        cardsHaveMore = result.length == 50;
        mode = 'deck';
      });
    }
  }

  void _deleted(LearnCard card) {
    final loaded = cards.any((item) => item.id == card.id);
    setState(() {
      cards = cards.where((item) => item.id != card.id).toList();
      // 服务端之后的卡片前移一位，下一页的起点随之后退，不跳过首张未读卡片。
      if (loaded) offset -= 1;
      selected = null;
      // 从学习流直接打开的编辑器没有已读卡组，删除后回到卡组列表。
      mode = deck == null ? 'home' : 'deck';
    });
    if (deck == null) _load();
    ScaffoldMessenger.of(context)
        .showMotionSnackBar(SnackBar(content: Text(stringsOf(context).contentCardDeleted)), tone: MessageTone.success);
  }

  /// 保存过的卡片立即出现在清单里；新卡片排在最前。
  void _saved(LearnCard card) {
    if (card.deckId != deck?.id) return;
    final known = cards.any((item) => item.id == card.id);
    setState(() => cards = known ? [for (final item in cards) item.id == card.id ? card : item] : [card, ...cards]);
  }

  /// 删除前确认；卡片与复习进度随卡组一起移除。
  Future<void> _deleteDeck() async {
    final target = deck!;
    final s = stringsOf(context);
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: motionStyleOf(context),
      builder: (dialog) => AlertDialog(
        title: Text(s.contentDeleteDeck),
        content: Text(s.contentDeleteDeckConfirm(target.title)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(s.cancelAction)),
          FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(s.contentDeleteDeck)),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(() async {
      await widget.repository.deleteDeck(target);
      if (!mounted) return;
      setState(() {
        decks = decks.where((item) => item.id != target.id).toList();
        deck = null;
        cards = [];
        mode = 'home';
      });
      ScaffoldMessenger.of(context)
          .showMotionSnackBar(SnackBar(content: Text(s.contentDeckDeleted)), tone: MessageTone.success);
    });
  }

  /// 新卡组的默认语言跟随界面，仍可在创建时修改。
  void _newDeckFields() {
    title.clear();
    description.clear();
    language.text = stringsOf(context).localeName == 'zh' ? 'zh-CN' : 'en-US';
  }

  /// 导入已成功，接下来的读取失败只允许重试卡片请求。
  Future<void> _showImported(Deck result) async {
    setState(() {
      deck = result;
      importFile = null;
      mode = 'import-result';
    });
    await _readDeckCards(result, 0);
  }

  List<WordListEntry> get _listEntries => twoWay ? twoWayEntries(wordList.entries) : wordList.entries;

  void _clearList() {
    listText.clear();
    listFile = null;
    wordList = (entries: const [], skipped: 0);
  }

  /// 词表沿用卡组包导入；同一份输入重试时复用标识与幂等键，已导入的部分不会重复。
  Future<Deck> _importList(bool publish) async {
    final name = title.text.trim();
    final file = listFile;
    final source = file == null ? listText.text : '${sha256.convert(file.bytes)}';
    final identity = '$publish:list:${jsonEncode([name, language.text, twoWay, file != null, source])}';
    if (importIdentity != identity) {
      importIdentity = identity;
      importKey = const Uuid().v4();
      listPacks = wordListPacks(
        _listEntries,
        title: name,
        language: language.text.trim(),
        newId: const Uuid().v4,
        now: DateTime.now().toUtc(),
      );
    }
    Deck? first;
    for (final (part, pack) in listPacks.indexed) {
      final key = part == 0 ? importKey! : '$importKey-$part';
      final result = await widget.repository.importPack(
        ContentImport(pack: pack, idempotencyKey: key, publish: publish),
      );
      first ??= result;
    }
    return first!;
  }

  /// 选中文件取代粘贴文本；本机拒绝的文件只显示原因，不发起请求。
  Future<void> _pickFile() async {
    final s = stringsOf(context);
    try {
      final file = await widget.files.pick();
      if (!mounted || file == null) return;
      if (file.isList) {
        final WordList parsed;
        try {
          parsed = parseDelimitedList(file.text);
        } on FormatException {
          setState(() => fileNotice = s.contentFileEncoding);
          return;
        }
        _newDeckFields();
        _clearList();
        setState(() {
          title.text = file.stem;
          listFile = file;
          wordList = parsed;
          fileNotice = null;
          mode = 'paste';
        });
        return;
      }
      setState(() {
        importFile = file;
        fileNotice = null;
      });
    } on DeckFileTooLarge catch (error) {
      if (mounted) setState(() => fileNotice = s.contentFileTooLarge(error.limit ~/ (1024 * 1024)));
    } on DeckFileUnsupported {
      if (mounted) setState(() => fileNotice = s.contentFileUnsupported);
    } catch (_) {
      if (mounted) setState(() => fileNotice = s.contentFileUnreadable);
    }
  }

  /// 导出服务端可移植包并交给系统分享；同一份 JSON 可在任何工作区重新导入。
  Future<void> _exportFile() => _run(() async {
    final current = deck!;
    final pack = await widget.repository.exportPortable(current.id);
    final delivered = await widget.files.share(deckExportFileName(current.title), encodeDeckExport(pack.toJson()));
    if (delivered && mounted) {
      ScaffoldMessenger.of(context)
          .showMotionSnackBar(SnackBar(content: Text(stringsOf(context).contentExported)), tone: MessageTone.success);
    }
  });

  /// 文件导入的重试身份绑定文件内容与发布选择；粘贴导入沿用原文本身份。
  Future<Deck> _importSource(bool publish) async {
    final file = importFile;
    final String identity;
    if (file != null) {
      identity = '$publish:file:${file.name}:${sha256.convert(file.bytes)}';
    } else {
      if (utf8.encode(packText.text).length > 15 * 1024 * 1024) {
        throw const FormatException('Import exceeds 15 MiB');
      }
      identity = '$publish:${packText.text}';
    }
    if (importIdentity != identity) {
      importIdentity = identity;
      importKey = const Uuid().v4();
    }
    if (file != null && file.isApkg) {
      return widget.repository.importApkg(
        ContentApkgImport(
          apkg: ApkgImportRequest(apkgBase64: base64Encode(file.bytes), title: file.stem, requestId: importKey),
          publish: publish,
        ),
      );
    }
    final json = asJsonMap(jsonDecode(file != null ? utf8.decode(file.bytes) : packText.text));
    if (json.containsKey('apkg_base64')) {
      final source = ApkgImportRequest.fromJson(json);
      return widget.repository.importApkg(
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
    }
    final pack = json.containsKey('content')
        ? PortableDeckPack.fromJson(json)
        : PortableDeckPack(
            version: json['version'] == '1.1' ? '2.1' : '2.0',
            content: DeckPack.fromJson(json),
            media: const [],
          );
    return widget.repository.importPack(ContentImport(pack: pack, idempotencyKey: importKey!, publish: publish));
  }

  void _back() {
    setState(() {
      selected = null;
      mode = deck == null ? 'home' : 'deck';
      deckConflict = null;
    });
  }

  /// 一类操作一行，图标帮助扫读。
  Widget _row(IconData icon, String label, VoidCallback action) =>
      ListTile(leading: Icon(icon), title: Text(label), enabled: !busy, onTap: busy ? null : action);

  Widget _button(String label, VoidCallback? action) => FilledButton.tonal(
    style: const ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(ReadingLayout.touchTarget, ReadingLayout.touchTarget)),
    ),
    onPressed: busy ? null : action,
    child: Text(label),
  );

  /// 加入学习是多数人要的结果，草稿放在后面。
  Widget _importButtons(Future<void> Function(bool publish)? action) {
    final s = stringsOf(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilledButton(
          style: ReadingLayout.buttonStyle,
          onPressed: busy || action == null ? null : () => _run(() => action(true)),
          child: Text(s.contentImportPublish),
        ),
        _button(s.contentImportDraft, action == null ? null : () => _run(() => action(false))),
      ],
    );
  }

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
          onDeleted: _deleted,
          onSaved: _saved,
        ),
      );
    }
    final children = <Widget>[
      if (mode == 'home') Text(s.contentPrivate),
      if (busy) const LinearProgressIndicator(),
      if (failed && mode != 'import-result') ...[Text(s.contentError), _button(s.contentRetry, _load)],
    ];
    switch (mode) {
      case 'home':
        children.addAll([
          if (decks.isEmpty)
            Text(s.contentEmpty)
          else
            SectionCard(
              children: [
                for (final item in decks)
                  ListTile(
                    leading: const Icon(Icons.style_outlined),
                    title: Text(item.title),
                    subtitle: Text(
                      [s.deckCardCount(item.cardCount), if (item.description.isNotEmpty) item.description].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: busy ? null : () => _openDeck(item),
                  ),
              ],
            ),
          if (widget.canEdit)
            SectionCard(
              children: [
                _row(Icons.add, s.contentCreate, () {
                  _newDeckFields();
                  setState(() => mode = 'create');
                }),
                _row(
                  Icons.auto_stories_outlined,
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
                _row(
                  Icons.upload_file,
                  s.contentImport,
                  () => setState(() {
                    mode = 'import';
                    fileNotice = null;
                  }),
                ),
                _row(Icons.content_paste, s.contentPaste, () {
                  _newDeckFields();
                  if (listFile != null) _clearList();
                  setState(() => mode = 'paste');
                }),
                _row(Icons.hub_outlined, s.contentAgent, () => setState(() => mode = 'agent')),
              ],
            ),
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
          Text(deck!.title, style: Theme.of(context).textTheme.headlineSmall),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: busy ? null : () => Navigator.of(context).pop(deck!.id),
              child: Text(s.contentStudy),
            ),
          ),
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
          _button(s.contentExportFile, _exportFile),
          if (cards.isNotEmpty)
            SectionCard(
              children: [
                for (final item in cards)
                  ListTile(
                    title: Text(item.front.title),
                    subtitle: Text(
                      [
                        if (!item.published) s.contentDraft,
                        if (item.back.title.isNotEmpty) item.back.title else item.back.primaryText,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: busy
                        ? null
                        : () => setState(() {
                            selected = item;
                            mode = 'card';
                          }),
                  ),
              ],
            ),
          if (cardsHaveMore) _button(s.contentMore, () => _openDeck(deck!, start: offset + 50)),
          if (widget.canEdit && widget.canDeleteDecks)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                key: const ValueKey('delete-deck'),
                style: ReadingLayout.buttonStyle,
                onPressed: busy ? null : _deleteDeck,
                child: Text(s.contentDeleteDeck),
              ),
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
              '${s.communityVersion(deckConflict!.revision ?? 0)}\n${deckConflict!.title}\n${deckConflict!.description}\n${deckConflict!.language}',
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
          _LanguageField(controller: language),
          _button(
            mode == 'create' ? s.contentCreateAction : s.contentSaveDeck,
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
                  // 修改卡组信息不影响已读卡片，只有新卡组从空清单开始。
                  if (mode == 'create') {
                    cards = [];
                    offset = 0;
                    cardsHaveMore = false;
                  }
                  deck = result;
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
        final file = importFile;
        children.addAll([
          FileTarget(label: s.contentChooseFile, hint: s.contentImportHint, onTap: busy ? null : _pickFile),
          if (fileNotice != null) Semantics(liveRegion: true, child: Text(fileNotice!)),
          if (file != null)
            ListTile(
              key: const ValueKey('import-file'),
              tileColor: Theme.of(context).colorScheme.surfaceContainerLowest,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(ReadingLayout.fieldRadius),
                side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              leading: const Icon(Icons.description_outlined),
              title: Text(file.name),
              subtitle: Text(s.contentFileChosen),
              trailing: IconButton(
                tooltip: s.contentClearFile,
                icon: const Icon(Icons.close),
                onPressed: busy ? null : () => setState(() => importFile = null),
              ),
            )
          else
            ExpansionTile(
              key: const ValueKey('import-json'),
              title: Text(s.contentImportJson),
              tilePadding: EdgeInsets.zero,
              maintainState: true,
              children: [
                TextField(
                  controller: packText,
                  onChanged: (_) => setState(() {}),
                  maxLines: 12,
                  decoration: InputDecoration(labelText: s.contentImport),
                ),
              ],
            ),
          _importButtons(
            file == null && packText.text.trim().isEmpty
                ? null
                : (publish) async {
                    final result = await _importSource(publish);
                    if (mounted) await _showImported(result);
                  },
          ),
        ]);
      case 'paste':
        final entries = _listEntries, count = entries.length;
        const limit = wordListMaxCards * wordListMaxDecks;
        final ready = count > 0 && count <= limit && title.text.trim().isNotEmpty;
        children.addAll([
          if (listFile == null) Text(s.contentPasteHint),
          TextField(
            controller: title,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: s.contentDeckTitle),
            maxLength: 200,
          ),
          _LanguageField(controller: language),
          if (listFile case final file?)
            ListTile(
              key: const ValueKey('list-file'),
              tileColor: Theme.of(context).colorScheme.surfaceContainerLowest,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(ReadingLayout.fieldRadius),
                side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              leading: const Icon(Icons.description_outlined),
              title: Text(file.name),
              trailing: IconButton(
                tooltip: s.contentClearFile,
                icon: const Icon(Icons.close),
                onPressed: busy ? null : () => setState(_clearList),
              ),
            )
          else
            TextField(
              key: const ValueKey('word-list'),
              controller: listText,
              onChanged: (text) => setState(() => wordList = parseWordList(text)),
              maxLines: 12,
              decoration: InputDecoration(labelText: s.contentPasteField, alignLabelWithHint: true),
            ),
          Semantics(
            liveRegion: true,
            child: Text(
              [
                s.contentPasteFound(count),
                if (wordList.skipped > 0) s.contentPasteSkipped(wordList.skipped),
                if (count > limit)
                  s.contentPasteTooMany(limit)
                else if (count > wordListMaxCards)
                  s.contentPasteSplit((count / wordListMaxCards).ceil(), wordListMaxCards),
              ].join(' '),
            ),
          ),
          SwitchListTile(
            key: const ValueKey('list-two-way'),
            contentPadding: EdgeInsets.zero,
            title: Text(s.contentTwoWay),
            subtitle: Text(s.contentTwoWayHint),
            value: twoWay,
            onChanged: busy ? null : (value) => setState(() => twoWay = value),
          ),
          for (final entry in entries.take(twoWay ? 6 : 5))
            ListTile(
              title: Text(entry.front, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(entry.back, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          _importButtons(
            ready
                ? (publish) async {
                    final result = await _importList(publish);
                    if (!mounted) return;
                    _clearList();
                    await _showImported(result);
                  }
                : null,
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
          // 每个页面各记滚动位置：看完或改完一张卡片后回到清单原处，重新打开卡组则从头开始。
          key: PageStorageKey(('content', mode, deck?.id, selected?.id, mode == 'deck' ? _deckVisit : 0)),
          padding: const EdgeInsets.all(20),
          children: [
            for (final child in children)
              Padding(key: _itemKey(child), padding: const EdgeInsets.only(bottom: 16), child: child),
          ],
        ),
      ),
    );
  }
}

/// 外层间距沿用内容自己的标识，前面插入提示时保留展开与焦点。
Key? _itemKey(Widget item) => item.key == null ? null : ValueKey(('item', item.key));

/// 常见语言直接选择；其他语言填写代码。
class _LanguageField extends StatefulWidget {
  const _LanguageField({required this.controller});
  final TextEditingController controller;
  @override
  State<_LanguageField> createState() => _LanguageFieldState();
}

class _LanguageFieldState extends State<_LanguageField> {
  late bool other = !deckLanguages.containsKey(widget.controller.text);

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    return Column(
      spacing: 12,
      children: [
        DropdownButtonFormField<String>(
          key: const ValueKey('deck-language'),
          isExpanded: true,
          initialValue: other ? '' : widget.controller.text,
          decoration: InputDecoration(labelText: s.contentLanguage),
          items: [
            for (final MapEntry(:key, :value) in deckLanguages.entries)
              DropdownMenuItem(value: key, child: Text(value)),
            DropdownMenuItem(value: '', child: Text(s.catalogOtherLanguage)),
          ],
          onChanged: (value) => setState(() {
            other = value!.isEmpty;
            if (!other) widget.controller.text = value;
          }),
        ),
        if (other)
          TextField(
            controller: widget.controller,
            decoration: InputDecoration(labelText: s.contentLanguageCode),
            maxLength: 64,
          ),
      ],
    );
  }
}

enum _ContentNotice { saved, savedNext, reportSent }

class CardEditorPanel extends StatefulWidget {
  const CardEditorPanel({
    super.key,
    required this.repository,
    required this.deckId,
    required this.canEdit,
    this.initial,
    this.onDeleted,
    this.onSaved,
  });
  final ContentRepository repository;
  final String deckId;
  final bool canEdit;
  final LearnCard? initial;

  /// 删除成功后由所在工作区移除卡片并返回卡组清单。
  final ValueChanged<LearnCard>? onDeleted;

  /// 每张保存成功的卡片，含双向学习时对调出的第二张。
  final ValueChanged<LearnCard>? onSaved;
  @override
  State<CardEditorPanel> createState() => _CardEditorPanelState();
}

class _CardEditorPanelState extends State<CardEditorPanel> {
  late CardEditorController editor;
  final frontFocus = FocusNode();

  /// 对调的卡片存好后关闭；存失败时保留，下次保存再试。
  bool twoWay = false;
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
    frontFocus.dispose();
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

  Future<void> _save(bool publish, {bool another = false}) async {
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
        _sync();
        widget.onSaved?.call(result);
        if (twoWay) {
          final reverse = await editor.saveReverse(publish: publish);
          if (!mounted || reverse == null) return;
          widget.onSaved?.call(reverse);
          if (!another) twoWay = false;
        }
        message = another ? _ContentNotice.savedNext : _ContentNotice.saved;
        if (another) _next();
      }
    });
  }

  /// 连续添加：换成空白卡片并回到正面，来源和双向选择沿用。
  void _next() {
    editor.dispose();
    editor = CardEditorController(widget.repository, deckId: widget.deckId);
    _sync();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) frontFocus.requestFocus();
    });
  }

  /// 删除前确认；冲突时沿用保存冲突的最新版本对照，不自动重试删除。
  Future<void> _delete(LearnCard card) async {
    final s = stringsOf(context);
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: motionStyleOf(context),
      builder: (dialog) => AlertDialog(
        title: Text(s.contentDeleteCard),
        content: Text(s.contentDeleteCardConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(s.cancelAction)),
          FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(s.contentDeleteCard)),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    var deleted = false;
    await _run(() async {
      final ok = await editor.delete(card);
      if (mounted) deleted = ok;
    });
    if (deleted && mounted) widget.onDeleted?.call(card);
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context), c = editor.source;
    final details = <Widget>[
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
    ];
    final fields = <Widget>[
      if (busy) const LinearProgressIndicator(),
      if (message != null)
        Semantics(
          liveRegion: true,
          child: Text(switch (message!) {
            _ContentNotice.saved => s.contentSaved,
            _ContentNotice.savedNext => s.contentSavedNext,
            _ContentNotice.reportSent => s.contentReportSent,
          }, key: const ValueKey('content-result')),
        ),
      if (failure != null || editor.error != null)
        Semantics(liveRegion: true, child: Text(editor.current == null ? s.contentError : s.contentConflict)),
      if (editor.current case final current?) ...[
        SelectableText(
          '${s.communityVersion(current.revision)}\n${current.front.title}\n${current.front.primaryText}\n${current.back.title}\n${current.back.primaryText}',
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
      if (c != null) Text('${c.published ? s.contentPublished : s.contentDraft} · ${s.communityVersion(c.revision)}'),
      if (editor.rich) Text(s.contentRich),
      for (final (field, label, body) in [
        (front, s.contentFront, false),
        (frontBody, s.contentFrontBody, true),
        (back, s.contentBack, false),
        (backBody, s.contentBackBody, true),
      ])
        TextField(
          // 上方出现提示时位置会移动；按输入内容固定，才不会丢失焦点。
          key: ObjectKey(field),
          controller: field,
          focusNode: field == front ? frontFocus : null,
          readOnly: !widget.canEdit || (editor.rich && body),
          textInputAction: body ? TextInputAction.newline : TextInputAction.next,
          minLines: 1,
          maxLines: body ? 5 : 2,
          maxLength: body ? 8000 : 200,
          // 快写满时才显示字数。
          buildCounter: (_, {required currentLength, required isFocused, required maxLength}) =>
              currentLength < maxLength! * 0.8 ? null : Text('$currentLength/$maxLength'),
          decoration: InputDecoration(labelText: label),
        ),
      if (widget.canEdit && !editor.rich && (c == null || twoWay))
        SwitchListTile(
          key: const ValueKey('card-two-way'),
          contentPadding: EdgeInsets.zero,
          title: Text(s.contentTwoWay),
          subtitle: Text(s.contentTwoWayHint),
          value: twoWay,
          onChanged: busy ? null : (value) => setState(() => twoWay = value),
        ),
      if (resolving != null) Text('${s.contentCorrecting}: $resolving'),
      if (widget.canEdit)
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(
              style: ReadingLayout.buttonStyle,
              key: const ValueKey('save-publish'),
              onPressed: busy ? null : () => _save(true),
              child: Text(s.contentSavePublish),
            ),
            if (c == null)
              FilledButton.tonal(
                style: ReadingLayout.buttonStyle,
                key: const ValueKey('save-another'),
                onPressed: busy ? null : () => _save(true, another: true),
                child: Text(s.contentSaveAnother),
              ),
            TextButton(
              style: ReadingLayout.buttonStyle,
              key: const ValueKey('save-draft'),
              onPressed: busy ? null : () => _save(false),
              child: Text(s.contentSaveDraft),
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
      if (widget.canEdit && c != null && widget.onDeleted != null)
        OutlinedButton(
          key: const ValueKey('delete-card'),
          style: const ButtonStyle(
            minimumSize: WidgetStatePropertyAll(Size(ReadingLayout.touchTarget, ReadingLayout.touchTarget)),
          ),
          onPressed: busy ? null : () => _delete(c),
          child: Text(s.contentDeleteCard),
        ),
      ExpansionTile(
        key: const ValueKey('card-details'),
        title: Text(s.contentOrigin),
        tilePadding: EdgeInsets.zero,
        initiallyExpanded: !widget.canEdit,
        maintainState: true,
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [for (final item in details) Padding(padding: const EdgeInsets.only(bottom: 16), child: item)],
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
                  Text('${s.communityVersion(report.observedRevision)}: ${report.text}'),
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
            '${s.communityVersion(revision.revision)}\n${revision.card.front.title}\n${revision.card.front.primaryText}\n${revision.card.back.title}\n${revision.card.back.primaryText}',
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
        children: [
          for (final field in fields)
            Padding(key: _itemKey(field), padding: const EdgeInsets.only(bottom: 16), child: field),
        ],
      ),
    );
  }
}
