/// 私有内容入口：卡组清单、卡组、写卡片和几种导入方式。
///
/// 每一步是内层导航里的一页，逐页返回；数据放在外层，随会话替换一起销毁。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/errors.dart';
import '../../core/json.dart';
import '../../data/storage/deck_files.dart';
import '../../domain/domain.dart';
import '../../domain/repositories/content_repository.dart';
import '../accessibility/motion.dart';
import '../account/mcp_help_screen.dart';
import '../community/community_providers.dart';
import '../community/publish_screen.dart';
import '../feed/widgets/study_tip.dart';
import '../l10n/app_localizations.dart';
import '../l10n/localization.dart';
import '../layout/app_sheet.dart';
import '../layout/confirm.dart';
import '../layout/deck_labels.dart';
import '../layout/file_target.dart';
import '../layout/form_page.dart';
import '../layout/labeled_field.dart';
import '../layout/notice.dart';
import '../layout/reading_layout.dart';
import '../layout/search_field.dart';
import '../layout/section_card.dart';
import '../layout/setting_row.dart';
import '../layout/status_badge.dart';
import '../providers.dart';
import 'card_editor.dart';
import 'content_providers.dart';
import 'deck_sheet.dart';
import 'language_field.dart';

class ContentScreen extends ConsumerStatefulWidget {
  const ContentScreen({super.key, this.initialCard, this.initialDeckId, this.pickStarter = false});
  final LearnCard? initialCard;
  final String? initialDeckId;

  /// 直接打开现成的卡组。
  final bool pickStarter;
  @override
  ConsumerState<ContentScreen> createState() => _ContentScreenState();
}

class _ContentScreenState extends ConsumerState<ContentScreen> {
  late final Object? _originalSession = ref.read(sessionProvider);

  @override
  void initState() {
    super.initState();
    _originalSession;
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final s = stringsOf(context);
    if (!identical(session, _originalSession) ||
        session == null ||
        session.mode == ConnectionMode.demo ||
        !(session.serverInfo.contentLifecycle ?? false)) {
      return FormPage(
        title: s.contentTitle,
        children: [Notice(message: s.contentUnavailable)],
      );
    }
    final role = session.user?.role;
    return _Workspace(
      key: ObjectKey(session),
      session: session,
      repository: ref.watch(contentRepositoryProvider),
      files: ref.watch(deckFileTransferProvider),
      canEdit: role != 'learner',
      canPublish: {'owner', 'admin'}.contains(role) && ref.watch(communityAccountProvider),
      initialCard: widget.initialCard,
      initialDeckId: widget.initialDeckId,
      pickStarter: widget.pickStarter,
      // 社区页一直留在后台，原卡组删掉后让它重新核对哪些还能直接学。
      onDeckDeleted: () => ref.invalidate(ownSourceDecksProvider),
      // 从 Anki 带着进度来的人还没用过这里的操作。
      onProgressImported: () => ref.read(studyGuideWantedProvider.notifier).want(),
    );
  }
}

/// 当前打开的一步；上一步由 [_WorkspaceState._steps] 决定。
enum _Step {
  home,
  deck,
  card,
  create,
  editDeck,
  starter,
  import,
  paste,
  agent;

  /// 有输入的步骤：提交途中不能离开，没保存先询问。
  bool get form => const {card, create, editDeck, import, paste}.contains(this);
}

class _Workspace extends StatefulWidget {
  const _Workspace({
    super.key,
    required this.session,
    required this.repository,
    required this.files,
    required this.canEdit,
    required this.canPublish,
    required this.onDeckDeleted,
    required this.onProgressImported,
    this.initialCard,
    this.initialDeckId,
    this.pickStarter = false,
  });
  final Session session;
  final ContentRepository repository;
  final DeckFileTransfer files;
  final bool canEdit;
  final bool canPublish;
  final VoidCallback onDeckDeleted;
  final VoidCallback onProgressImported;
  final LearnCard? initialCard;
  final String? initialDeckId;
  final bool pickStarter;
  @override
  State<_Workspace> createState() => _WorkspaceState();
}

/// 超过这么多张时才显示卡组里的查找框。
const _findFrom = 10;

/// 服务端每部分导入的卡片数。
const _ankiPartCards = 500;

/// 服务端最多接受 20,000 张卡片的文件，再往后没有内容。
const _ankiMaxParts = 40;

/// 一份 Anki 文件的导入结果，各部分相加。
class _AnkiImport {
  int decks = 0, imported = 0, total = 0, restored = 0, audioOmitted = 0;

  /// 包括整部分都没有导入的卡片。
  int get skipped => math.max(0, total - imported);

  void add(ApkgImportResult part) {
    decks++;
    imported += part.imported;
    restored += part.restored;
    audioOmitted = math.max(audioOmitted, part.audioOmitted);
    total = math.max(total, part.total);
  }

  /// 旧服务端不报告张数时不显示。
  String? message(AppLocalizations s) => imported == 0
      ? null
      : [
          decks > 1 ? s.ankiImportedParts(imported, decks) : s.ankiImported(imported),
          if (restored > 0) s.ankiProgressKept(restored),
          if (skipped > 0) s.ankiSkipped(skipped),
          if (audioOmitted > 0) s.ankiNoSound,
        ].join(' ');
}

class _WorkspaceState extends State<_Workspace> {
  final _editor = GlobalKey<CardEditorPageState>();
  final _navigator = GlobalKey<NavigatorState>();
  List<Deck> decks = [];
  List<LearnCard> cards = [];
  List<StarterDeck> starters = [];
  Deck? deck, deckConflict;
  LearnCard? selected;
  late _Step _step = widget.pickStarter
      ? _Step.starter
      : widget.initialCard == null
      ? _Step.home
      : _Step.card;
  final GlobalKey _titleKey = GlobalKey();
  final FocusNode _titleFocus = FocusNode();

  /// 整个卡组超过 [_findFrom] 张，找到的再少也不收起查找框。
  bool _manyCards = false;
  bool busy = false, cardsHaveMore = false, _loaded = false, _justImported = false, _missing = false;
  Object? _error;
  int offset = 0, _generation = 0, _visit = 0;
  final title = TextEditingController(),
      description = TextEditingController(),
      language = TextEditingController(),
      packText = TextEditingController(),
      listText = TextEditingController(),
      find = TextEditingController();
  Timer? _finding;

  /// 清单加进哪个卡组；为空时新建一个。
  Deck? listTarget;
  final Map<String, String> installKeys = {};
  String? importKey, importIdentity;
  List<PortableDeckPack> listPacks = const [];
  DeckFile? importFile, listFile;
  bool twoWay = false;
  String? fileNotice;

  /// 大的 Anki 文件分几次导入时，正在导入第几部分。
  ({int part, int parts})? _importPart;

  /// 刚导入的 Anki 文件的结果，离开这个卡组后不再显示。
  _AnkiImport? _ankiImport;
  WordList wordList = (entries: const [], skipped: 0);

  @override
  void initState() {
    super.initState();
    selected = widget.initialCard;
    unawaited(widget.pickStarter ? _readStarters() : _load());
  }

  @override
  void dispose() {
    _generation++;
    _finding?.cancel();
    _titleFocus.dispose();
    for (final field in [title, description, language, packText, listText, find]) {
      field.dispose();
    }
    super.dispose();
  }

  /// 从学习里直接打开的卡片和现成卡组没有上一步，返回即离开。
  List<_Step> get _steps => switch (_step) {
    _Step.home => const [_Step.home],
    _Step.card when deck == null => const [_Step.card],
    _Step.starter when widget.pickStarter => const [_Step.starter],
    _Step.card || _Step.editDeck => [_Step.home, _Step.deck, _step],
    _Step.paste when deck != null => const [_Step.home, _Step.deck, _Step.paste],
    _ => [_Step.home, _step],
  };

  /// [replace] 用于换到另一页时的读取：不等前一页读完，前一页的结果不再影响这一页。
  Future<void> _run(Future<void> Function() operation, {bool replace = false}) async {
    if (busy && !replace) return;
    final generation = ++_generation;
    setState(() {
      busy = true;
      _error = null;
    });
    try {
      await operation();
    } catch (error) {
      if (mounted && generation == _generation) _error = error;
    } finally {
      if (mounted && generation == _generation) setState(() => busy = false);
    }
  }

  void _go(_Step step) => setState(() {
    _step = step;
    _error = null;
    _missing = false;
    fileNotice = null;
    deckConflict = null;
  });

  bool get _dirty => switch (_step) {
    _Step.card => _editor.currentState?.dirty ?? false,
    _Step.create => title.text.trim().isNotEmpty || description.text.trim().isNotEmpty,
    _Step.editDeck =>
      title.text != deck!.title || description.text != deck!.description || language.text != deck!.language,
    _Step.import => packText.text.trim().isNotEmpty,
    _Step.paste => wordList.entries.isNotEmpty || listText.text.trim().isNotEmpty,
    _ => false,
  };

  /// 返回只退一步；写了一半先询问，提交途中不离开。
  Future<void> _leave() async {
    if (busy && _step.form) return;
    if (_dirty && !await confirmDiscard(context)) return;
    if (!mounted) return;
    if (_steps.length == 1) return Navigator.of(context).pop();
    _up();
  }

  void _up() {
    final steps = _steps;
    if (_step == _Step.import || _step == _Step.paste) {
      packText.clear();
      importFile = null;
      _clearList();
    }
    if (_step == _Step.deck) {
      deck = null;
      _ankiImport = null;
    }
    selected = null;
    _go(steps[steps.length - 2]);
    if (_step == _Step.home) unawaited(_load());
  }

  /// 系统手势已经退掉一页时，让状态跟上。
  void _removed(Page<Object?> page) {
    if (mounted && page.name == _step.name && _steps.length > 1) _up();
  }

  Future<void> _load() => _run(() async {
    final result = await widget.repository.decks();
    if (!mounted) return;
    final first = !_loaded;
    setState(() {
      decks = result;
      _loaded = true;
    });
    final initial = first ? result.where((deck) => deck.id == widget.initialDeckId).firstOrNull : null;
    if (initial != null && _step == _Step.home) {
      _showDeck(initial);
      await _readCards(0);
    }
  });

  /// 先打开卡组，再读卡片；读不到时留在卡组里重试。
  void _showDeck(Deck value, {bool imported = false}) {
    _visit++;
    deck = value;
    cards = [];
    offset = 0;
    cardsHaveMore = _manyCards = false;
    _finding?.cancel();
    find.clear();
    _justImported = imported;
    if (!imported) _ankiImport = null;
    _go(_Step.deck);
  }

  void _openDeck(Deck value) {
    if (busy) return;
    _showDeck(value);
    unawaited(_run(() => _readCards(0)));
  }

  /// 首页替换清单；后续页追加到已读卡片之后，与报告和历史清单的分页一致。
  Future<void> _readCards(int start) async {
    final target = deck!, query = find.text.trim();
    final result = await widget.repository.cards(target.id, offset: start, query: query);
    if (!mounted || deck?.id != target.id || query != find.text.trim()) return;
    setState(() {
      cards = start == 0 ? result : [...cards, ...result.where((card) => !cards.any((seen) => seen.id == card.id))];
      offset = start;
      cardsHaveMore = result.length == 50;
      if (query.isEmpty) _manyCards = cardsHaveMore || cards.length > _findFrom;
      _justImported = false;
    });
  }

  /// 边写边找；停下来再读取，正在路上的结果作废。
  void _findChanged(String _) {
    _finding?.cancel();
    _finding = Timer(const Duration(milliseconds: 300), () {
      if (mounted && deck != null) unawaited(_run(() => _readCards(0), replace: true));
    });
  }

  void _toast(String message) =>
      ScaffoldMessenger.of(context).showMotionSnackBar(SnackBar(content: Text(message)), tone: MessageTone.success);

  void _deleted(LearnCard card) {
    _gone(card);
    _toast(stringsOf(context).contentCardDeleted);
  }

  /// 删除或移走的卡片不再留在清单里。
  void _gone(LearnCard card) {
    final loaded = cards.any((item) => item.id == card.id);
    cards = cards.where((item) => item.id != card.id).toList();
    // 服务端之后的卡片前移一位，下一页的起点随之后退，不跳过首张未读卡片。
    if (loaded) offset -= 1;
    selected = null;
    // 从学习里直接打开的卡片没有已读卡组，删除后回到卡组列表。
    _go(deck == null ? _Step.home : _Step.deck);
    if (deck == null) unawaited(_load());
  }

  void _moved(LearnCard card, Deck target) {
    _toast(stringsOf(context).contentMoved(shortDeckTitle(context, target.title)));
    // 从学习或资料库直接打开的，移走后回到原处。
    if (deck == null) return Navigator.of(context).pop();
    _gone(card);
  }

  /// 保存过的卡片立即出现在清单里；新卡片排在最前。
  void _saved(LearnCard card) {
    if (card.deckId != deck?.id) return;
    final known = cards.any((item) => item.id == card.id);
    setState(() => cards = known ? [for (final item in cards) item.id == card.id ? card : item] : [card, ...cards]);
  }

  void _cardDone() {
    if (deck == null) return Navigator.of(context).pop();
    selected = null;
    _go(_Step.deck);
  }

  /// 删除前确认；卡片与复习进度随卡组一起移除。
  Future<void> _deleteDeck() async {
    final target = deck!;
    if (!await confirmAction(
          context,
          title: (s) => s.contentDeleteDeck,
          message: (s) => s.contentDeleteDeckConfirm(shortDeckTitle(context, target.title)),
          action: (s) => s.contentDeleteDeck,
          actionKey: const ValueKey('delete-deck-confirm'),
        ) ||
        !mounted) {
      return;
    }
    await _run(() async {
      await widget.repository.deleteDeck(target);
      if (!mounted) return;
      widget.onDeckDeleted();
      decks = decks.where((item) => item.id != target.id).toList();
      deck = null;
      cards = [];
      _go(_Step.home);
      _toast(stringsOf(context).contentDeckDeleted);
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
    packText.clear();
    importFile = null;
    _clearList();
    _showDeck(result, imported: true);
    await _readCards(0);
  }

  List<WordListEntry> get _listEntries => twoWay ? twoWayEntries(wordList.entries) : wordList.entries;

  void _clearList() {
    fileNotice = null;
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

  /// 分批加进已有卡组；组内已有的由服务端跳过，中途断开后重试不会重复。
  Future<void> _addList(Deck target, bool publish) async {
    final cards = wordListCards(_listEntries);
    var added = 0, skipped = 0;
    late Deck latest;
    for (var start = 0; start < cards.length; start += DeckCardsAdd.limit) {
      final result = await widget.repository.addCards(
        target.id,
        DeckCardsAdd(cards: cards.skip(start).take(DeckCardsAdd.limit).toList(), publish: publish),
      );
      added += result.added;
      skipped += result.skipped;
      latest = result.deck;
    }
    if (!mounted) return;
    final s = stringsOf(context);
    _toast([s.contentListAdded(added), if (skipped > 0) s.contentListSkipped(skipped)].join(' '));
    _clearList();
    _showDeck(latest);
    await _readCards(0);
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
        if (_step != _Step.paste) listTarget = null;
        _newDeckFields();
        _clearList();
        setState(() {
          title.text = file.stem;
          listFile = file;
          wordList = parsed;
          fileNotice = null;
          _step = _Step.paste;
        });
        return;
      }
      if (_step == _Step.paste) {
        setState(() => fileNotice = s.contentListOnly);
        return;
      }
      final tooNew = file.isApkg && file.isModernAnki && !_supportsParts;
      setState(() {
        importFile = tooNew ? null : file;
        fileNotice = tooNew ? s.ankiNeedsOlderFormat : null;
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
    if (delivered && mounted) _toast(stringsOf(context).contentExported);
  });

  /// 正面和背面各一列的表格，图片和声音不在里面。
  Future<void> _exportSheet() => _run(() async {
    final current = deck!, s = stringsOf(context);
    final csv = cardsCsv(await widget.repository.allCards(current.id), front: s.contentFront, back: s.contentBack);
    final delivered = await widget.files.share(deckExportFileName(current.title, extension: 'csv'), utf8.encode(csv));
    if (delivered && mounted) _toast(stringsOf(context).contentExported);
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
      return _importApkg(base64Encode(file.bytes), title: file.stem, publish: publish);
    }
    final json = asJsonMap(jsonDecode(file != null ? utf8.decode(file.bytes) : packText.text));
    if (json.containsKey('apkg_base64')) {
      final source = ApkgImportRequest.fromJson(json);
      return _importApkg(source.apkgBase64, title: source.title, language: source.language, publish: publish);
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

  bool get _supportsParts => widget.session.serverInfo.supportsReviewPortions;

  /// 名称最长 200 个字符，要给序号留出位置。
  static String _partTitle(String title, int part) {
    final suffix = part == 1 ? '' : ' ($part)';
    return '${String.fromCharCodes(title.runes.take(200 - suffix.length)).trimRight()}$suffix';
  }

  /// 大文件按服务端的上限分几次导入，每部分是一个卡组；重试时已导入的部分不会重复。
  Future<Deck> _importApkg(String apkg, {String? title, String? language, required bool publish}) async {
    Deck? first;
    ApiException? refused;
    final result = _AnkiImport();
    try {
      for (var part = 0, parts = 1; part < parts; part++) {
        final ApkgImportResult answer;
        try {
          answer = await widget.repository.importApkg(
            ContentApkgImport(
              apkg: ApkgImportRequest(
                apkgBase64: apkg,
                title: title == null ? null : _partTitle(title, part + 1),
                language: language,
                requestId: part == 0 ? importKey! : '$importKey-$part',
                part: _supportsParts ? part : null,
              ),
              publish: publish,
            ),
          );
        } on ApiException catch (error) {
          // 这一部分的卡片全都无法显示，后面的部分可能还有能用的。
          if (!_supportsParts || !error.message.contains('Anki file has no')) rethrow;
          if (first == null && error.message.contains('no such part')) throw refused ?? error;
          refused ??= error;
          if (first == null) {
            if (part + 1 >= _ankiMaxParts) throw refused;
            parts = part + 2;
          }
          continue;
        }
        first ??= answer.deck;
        result.add(answer);
        parts = _supportsParts ? (answer.total / _ankiPartCards).ceil().clamp(1, _ankiMaxParts) : 1;
        if (mounted && part + 1 < parts) setState(() => _importPart = (part: part + 2, parts: parts));
      }
    } finally {
      _importPart = null;
    }
    if (result.restored > 0) widget.onProgressImported();
    _ankiImport = result;
    return first!;
  }

  /// 名称在长长的预览下面，缺少时直接带过去，不用灰掉的按钮让人猜。
  Future<void> _askTitle() async {
    setState(() => _missing = true);
    await WidgetsBinding.instance.endOfFrame;
    final target = _titleKey.currentContext;
    if (!mounted || target == null || !target.mounted) return;
    await Scrollable.ensureVisible(
      target,
      alignment: .5,
      duration: reduceMotionOf(context) ? Duration.zero : const Duration(milliseconds: 200),
    );
    if (mounted) _titleFocus.requestFocus();
  }

  Future<void> _saveDeck() async {
    if (title.text.trim().isEmpty) return setState(() => _missing = true);
    final create = _step == _Step.create;
    await _run(() async {
      final result = create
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
      if (!mounted) return;
      if (create) return _showDeck(result);
      // 修改卡组信息不影响已读卡片。
      deck = result;
      _go(_Step.deck);
      _toast(stringsOf(context).contentSaved);
    });
    if (!mounted || create || _error is! ApiException || (_error! as ApiException).statusCode != 409) return;
    // 别处改过：取来对照，由本人决定用哪一份。
    try {
      final latest = (await widget.repository.decks()).where((item) => item.id == deck?.id).firstOrNull;
      if (mounted && _step == _Step.editDeck) setState(() => deckConflict = latest);
    } catch (_) {
      // 对照读不到时仍显示冲突说明，可以再次保存。
    }
  }

  void _fillDeckFields() {
    title.text = deck!.title;
    description.text = deck!.description;
    language.text = deck!.language;
  }

  Future<void> _add() async {
    final s = stringsOf(context);
    final chosen = await showChoiceSheet<_Step?>(
      context,
      title: s.contentAdd,
      selected: null,
      options: [
        SheetOption(_Step.create, s.contentCreate, icon: Icons.add, hint: s.contentCreateHint),
        SheetOption(_Step.paste, s.contentPaste, icon: Icons.content_paste, hint: s.contentPasteShort),
        SheetOption(_Step.import, s.contentImport, icon: Icons.upload_file, hint: s.contentImportShort),
        SheetOption(_Step.starter, s.contentStarter, icon: Icons.auto_stories_outlined, hint: s.contentStarterHint),
        SheetOption(_Step.agent, s.contentAgent, icon: Icons.smart_toy_outlined, hint: s.contentAgentShort),
      ],
    );
    if (!mounted || chosen == null) return;
    switch (chosen.value!) {
      case _Step.create || _Step.paste:
        listTarget = null;
        _newDeckFields();
        _clearList();
      case _Step.starter:
        unawaited(_readStarters());
      default:
    }
    _go(chosen.value!);
  }

  Future<void> _readStarters() => _run(() async {
    final result = await widget.repository.starters();
    if (mounted) setState(() => starters = result);
  }, replace: true);

  void _deckMenu() {
    final s = stringsOf(context);
    final current = deck!;
    unawaited(
      showActionSheet(
        context,
        title: shortDeckTitle(context, current.title),
        actions: [
          if (widget.canEdit && widget.session.serverInfo.supportsDeckLists)
            SheetAction(
              s.contentAddList,
              () {
                listTarget = current;
                _newDeckFields();
                _clearList();
                _go(_Step.paste);
              },
              key: const ValueKey('deck-add-list'),
              icon: Icons.playlist_add,
            ),
          if (widget.canEdit)
            SheetAction(
              s.contentEditDeck,
              () {
                _fillDeckFields();
                _go(_Step.editDeck);
              },
              key: const ValueKey('edit-deck'),
              icon: Icons.edit_outlined,
            ),
          if (widget.canPublish)
            SheetAction(
              s.contentPublishDeck,
              () => openPublishScreen(context, deckId: current.id),
              key: const ValueKey('publish-deck-entry'),
              icon: Icons.public,
            ),
          SheetAction(s.contentExportFile, _exportFile, key: const ValueKey('export-deck'), icon: Icons.ios_share),
          SheetAction(
            s.contentExportSheet,
            _exportSheet,
            key: const ValueKey('export-sheet'),
            icon: Icons.table_chart_outlined,
            hint: s.contentExportSheetHint,
          ),
          if (widget.canEdit && widget.session.serverInfo.supportsStudyInsights)
            SheetAction(
              s.contentDeleteDeck,
              _deleteDeck,
              key: const ValueKey('delete-deck'),
              icon: Icons.delete_outline,
              danger: true,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final steps = _steps;
    // 内层页面交给自己的拦截器处理；外层只在第一步放行系统返回。
    return PopScope<Object?>(
      canPop: steps.length == 1 && !_step.form,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) unawaited(_leave());
      },
      child: Navigator(
        key: _navigator,
        onDidRemovePage: _removed,
        pages: [
          for (final step in steps)
            _StepPage(
              key: ValueKey((step, step == _Step.deck ? _visit : 0)),
              name: step.name,
              reduceMotion: reduceMotionOf(context),
              child: PopScope<Object?>(
                canPop: step == _step && !step.form,
                onPopInvokedWithResult: (popped, _) {
                  if (!popped) unawaited(_leave());
                },
                child: Builder(builder: (context) => _page(stringsOf(context), step)),
              ),
            ),
        ],
      ),
    );
  }

  Widget get _leading => BackButton(onPressed: busy && _step.form ? null : _leave);

  Widget _page(AppLocalizations s, _Step step) => switch (step) {
    _Step.home => _homePage(s),
    _Step.deck => _deckPage(s),
    _Step.card => CardEditorPage(
      key: _editor,
      repository: widget.repository,
      deckId: selected?.deckId ?? deck!.id,
      initial: selected,
      canEdit: widget.canEdit,
      onBack: _leave,
      onDeleted: _deleted,
      onMoved: _moved,
      onSaved: _saved,
      onDone: _cardDone,
    ),
    _Step.create || _Step.editDeck => _deckForm(s, create: step == _Step.create),
    _Step.starter => _starterPage(s),
    _Step.import => _importPage(s),
    _Step.paste => _pastePage(s),
    _Step.agent => _agentPage(s),
  };

  String? _formError(AppLocalizations s) => _error == null ? null : contentErrorText(s, _error!);

  Widget _homePage(AppLocalizations s) => FormPage(
    title: s.contentTitle,
    leading: _leading,
    busy: busy && _step == _Step.home,
    primary: widget.canEdit
        ? FilledButton.icon(
            key: const ValueKey('add-deck'),
            onPressed: _add,
            icon: const Icon(Icons.add),
            label: Text(s.contentAdd),
          )
        : null,
    children: [
      if (_error != null && _step == _Step.home)
        Notice(message: contentErrorText(s, _error!), tone: NoticeTone.error, action: s.contentRetry, onAction: _load),
      if (decks.isNotEmpty)
        SectionCard.rows(
          footnote: s.contentPrivate,
          children: [
            for (final item in decks)
              SettingRow(
                key: ValueKey(('deck', item.id)),
                title: shortDeckTitle(context, item.title),
                handwritten: true,
                hint: [s.deckCardCount(item.cardCount), if (item.description.isNotEmpty) item.description].join(' · '),
                hintLines: 2,
                onTap: () => _openDeck(item),
              ),
          ],
        )
      else if (_loaded) ...[
        const SizedBox(height: 24),
        const Center(child: StatusBadge(Icons.style_outlined)),
        Text(s.contentEmpty, style: ReadingLayout.description, textAlign: TextAlign.center),
      ],
    ],
  );

  Widget _deckPage(AppLocalizations s) {
    final current = deck!;
    final here = _step == _Step.deck;
    final failed = here && _error != null && cards.isEmpty;
    final searching = find.text.trim().isNotEmpty;
    final canFind = widget.session.serverInfo.supportsDeckLists && (searching || _manyCards);
    // 读取途中先按清单里的张数判断，避免按钮来回变。
    final hasCards = cards.isNotEmpty || searching || ((busy || failed) && current.cardCount > 0);
    final study = FilledButton(
      key: const ValueKey('deck-study'),
      onPressed: () => Navigator.of(context).pop(current.id),
      child: Text(s.contentStudy),
    );
    void addCard() {
      selected = null;
      _go(_Step.card);
    }

    return FormPage(
      title: shortDeckTitle(context, current.title),
      leading: _leading,
      busy: busy && here,
      actions: [
        IconButton(
          key: const ValueKey('deck-menu'),
          tooltip: s.cardMoreActions,
          onPressed: busy ? null : _deckMenu,
          icon: const Icon(Icons.more_horiz),
        ),
      ],
      primary: hasCards || !widget.canEdit
          ? study
          : FilledButton(key: const ValueKey('deck-add-card'), onPressed: addCard, child: Text(s.contentAddCard)),
      secondary: hasCards && widget.canEdit
          ? OutlinedButton(
              key: const ValueKey('deck-add-card'),
              onPressed: busy ? null : addCard,
              child: Text(s.contentAddCard),
            )
          : null,
      children: [
        if (current.description.isNotEmpty)
          Text(
            current.description,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        if (here && _error != null)
          Notice(
            message: failed
                ? (_justImported ? s.contentImportedCardsError : s.contentCardsError)
                : contentErrorText(s, _error!),
            tone: NoticeTone.error,
            action: failed ? s.contentRetry : null,
            onAction: failed ? () => _run(() => _readCards(0)) : null,
          ),
        if (_ankiImport?.message(s) case final message?)
          Notice(key: const ValueKey('anki-import'), message: message, tone: NoticeTone.success),
        if (canFind)
          SearchField(
            key: const ValueKey('deck-search'),
            controller: find,
            label: s.contentDeckSearch,
            onChanged: _findChanged,
          ),
        if (cards.isNotEmpty)
          SectionCard.rows(
            title: s.contentCards,
            children: [
              for (final item in cards)
                SettingRow(
                  key: ValueKey(('card', item.id)),
                  title: item.front.title.isEmpty ? item.front.primaryText : item.front.title,
                  handwritten: true,
                  hint: item.back.title.isNotEmpty ? item.back.title : item.back.primaryText,
                  hintLines: 1,
                  value: item.published ? null : s.contentDraft,
                  onTap: () {
                    if (busy) return;
                    // 回到清单时不再弹出键盘。
                    FocusScope.of(context).unfocus();
                    selected = item;
                    _go(_Step.card);
                  },
                ),
            ],
          )
        else if (!busy && !failed)
          Text(
            searching ? s.libraryNoMatch : s.contentDeckEmpty,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
        if (cardsHaveMore)
          Center(
            child: TextButton(
              key: const ValueKey('cards-more'),
              onPressed: busy ? null : () => _run(() => _readCards(offset + 50)),
              child: Text(s.contentMore),
            ),
          ),
      ],
    );
  }

  Widget _deckForm(AppLocalizations s, {required bool create}) => FormPage(
    title: create ? s.contentCreate : s.contentEditDeck,
    leading: _leading,
    busy: busy,
    error: deckConflict != null ? null : _formError(s),
    primary: FilledButton(
      key: const ValueKey('save-deck'),
      onPressed: busy ? null : _saveDeck,
      child: Text(create ? s.contentCreateAction : s.saveAction),
    ),
    children: [
      if (deckConflict case final latest?) ...[
        Notice(message: s.contentConflict, tone: NoticeTone.error),
        ConflictCard(
          title: s.contentServerVersion,
          lines: [latest.title, latest.description, deckLanguageLabel(context, latest.language)],
          onReload: () => setState(() {
            deck = latest;
            deckConflict = null;
            _error = null;
            _fillDeckFields();
          }),
          onReapply: () => setState(() {
            deck = latest;
            deckConflict = null;
            _error = null;
          }),
        ),
      ],
      _titleField(s, autofocus: create),
      LabeledField(
        label: s.contentDescription,
        child: TextField(key: const ValueKey('deck-description'), controller: description, minLines: 1, maxLines: 4),
      ),
      LanguageField(key: ValueKey(('language', deck?.revision, create)), controller: language),
    ],
  );

  Widget _titleField(AppLocalizations s, {bool autofocus = false, FocusNode? focus}) => LabeledField(
    label: s.contentDeckTitle,
    error: _missing && title.text.trim().isEmpty ? s.contentDeckTitleMissing : null,
    child: TextField(
      key: const ValueKey('deck-title'),
      controller: title,
      focusNode: focus,
      // 键盘弹出时，框下的提示也要露出来。
      scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 56),
      autofocus: autofocus,
      textInputAction: TextInputAction.next,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(hintText: s.contentDeckTitleExample),
      maxLength: 200,
      buildCounter: LabeledField.counter,
    ),
  );

  Widget _starterPage(AppLocalizations s) {
    final theme = Theme.of(context);
    final variant = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    // 先列用界面语言讲解的；旧服务端不说明语言，照原样排在一起。
    final spoken = Localizations.localeOf(context).languageCode;
    bool foreign(StarterDeck item) => item.explainedIn != null && item.explainedIn!.split('-').first != spoken;
    final others = starters.where(foreign).toList();
    final own = starters.where((item) => !foreign(item)).toList();
    Widget card(StarterDeck item) => SectionCard(
      children: [
        Text(shortDeckTitle(context, item.title), style: theme.textTheme.titleMedium),
        Text(item.description),
        Text(
          [if (item.cardCount case final count?) s.deckCardCount(count), item.attribution, item.rights].join(' · '),
          style: variant,
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.tonal(
            key: ValueKey(('install', item.id)),
            onPressed: busy ? null : () => _install(item),
            child: Text(s.contentInstall),
          ),
        ),
      ],
    );
    return FormPage(
      title: s.contentStarter,
      leading: _leading,
      busy: busy,
      children: [
        if (_error != null)
          Notice(
            message: contentErrorText(s, _error!),
            tone: NoticeTone.error,
            action: starters.isEmpty ? s.contentRetry : null,
            onAction: starters.isEmpty ? _readStarters : null,
          ),
        ...own.map(card),
        if (others.isNotEmpty) ...[
          if (own.isNotEmpty) SectionCard(title: s.contentStarterOther, children: const []),
          ...others.map(card),
        ],
      ],
    );
  }

  Future<void> _install(StarterDeck item) => _run(() async {
    final result = await widget.repository.install(item.id, installKeys.putIfAbsent(item.id, () => const Uuid().v4()));
    if (!mounted) return;
    // 等待期间已经走开的，不打断手头的事，只把新卡组补进列表。
    if (_step == _Step.starter) return Navigator.of(context).pop(result.id);
    final latest = await widget.repository.decks();
    if (mounted) setState(() => decks = latest);
  });

  /// 加入学习是多数人要的结果，草稿放在旁边。
  Widget _importForm(
    AppLocalizations s, {
    required String title,
    required Future<void> Function(bool publish)? action,
    bool needsTitle = false,
    required List<Widget> children,
  }) => FormPage(
    title: title,
    leading: _leading,
    busy: busy,
    error: _formError(s),
    primary: FilledButton(
      key: const ValueKey('import-study'),
      onPressed: busy || action == null ? null : () => needsTitle ? _askTitle() : _run(() => action(true)),
      child: Text(s.contentImportPublish),
    ),
    secondary: OutlinedButton(
      key: const ValueKey('import-draft'),
      onPressed: busy || action == null ? null : () => needsTitle ? _askTitle() : _run(() => action(false)),
      child: Text(s.contentImportDraft),
    ),
    children: children,
  );

  /// 选中的文件，可以移除后重选。
  Widget _fileRow(AppLocalizations s, String key, DeckFile file, VoidCallback clear) => SectionCard.rows(
    children: [
      SettingRow(
        key: ValueKey(key),
        title: file.name,
        trailing: IconButton(
          tooltip: s.contentClearFile,
          icon: const Icon(Icons.close),
          onPressed: busy ? null : clear,
        ),
      ),
    ],
  );

  Widget _importPage(AppLocalizations s) {
    final file = importFile;
    return _importForm(
      s,
      title: s.contentImport,
      action: file == null && packText.text.trim().isEmpty
          ? null
          : (publish) async {
              final result = await _importSource(publish);
              if (mounted) await _showImported(result);
            },
      children: [
        FileTarget(label: s.contentChooseFile, hint: s.contentImportHint, onTap: busy ? null : _pickFile),
        if (fileNotice case final message?) Notice(message: message, tone: NoticeTone.error),
        if (_importPart case (:final part, :final parts)?) Notice(message: s.ankiImportPart(part, parts)),
        if (file != null)
          _fileRow(s, 'import-file', file, () => setState(() => importFile = null))
        else
          SectionCard.rows(
            children: [
              ExpansionTile(
                key: const ValueKey('import-json'),
                title: Text(s.contentImportJson),
                maintainState: true,
                children: [
                  LabeledField(
                    label: s.contentImportJsonField,
                    child: TextField(
                      controller: packText,
                      onChanged: (_) => setState(() {}),
                      minLines: 6,
                      maxLines: 12,
                    ),
                  ),
                ],
              ),
            ],
          ),
      ],
    );
  }

  Widget _pastePage(AppLocalizations s) {
    final entries = _listEntries, count = entries.length;
    const limit = wordListMaxCards * wordListMaxDecks;
    final ready = count > 0 && count <= limit;
    final variant = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return _importForm(
      s,
      title: listTarget != null
          ? s.contentAddList
          : listFile == null
          ? s.contentPaste
          : s.contentImport,
      action: ready
          ? (publish) async {
              if (listTarget case final target?) return _addList(target, publish);
              final result = await _importList(publish);
              if (mounted) await _showImported(result);
            }
          : null,
      needsTitle: listTarget == null && title.text.trim().isEmpty,
      children: [
        if (widget.session.serverInfo.supportsDeckLists && decks.isNotEmpty)
          SectionCard.rows(
            children: [
              SettingChoice<String>(
                key: const ValueKey('list-target'),
                title: s.contentListTarget,
                value: listTarget?.id ?? '',
                options: [
                  SheetOption('', s.contentCreate, icon: Icons.add),
                  for (final item in decks)
                    SheetOption(item.id, shortDeckTitle(context, item.title), icon: Icons.style_outlined),
                ],
                onChanged: busy
                    ? null
                    : (id) => setState(() => listTarget = decks.where((item) => item.id == id).firstOrNull),
              ),
            ],
          ),
        if (listFile case final file?)
          _fileRow(s, 'list-file', file, () => setState(_clearList))
        else ...[
          Text(s.contentPasteHint, style: variant),
          LabeledField(
            label: s.contentPasteField,
            child: TextField(
              key: const ValueKey('word-list'),
              controller: listText,
              onChanged: (text) => setState(() => wordList = parseWordList(text)),
              minLines: 5,
              maxLines: 12,
              decoration: InputDecoration(hintText: s.contentPasteExample),
            ),
          ),
          if (fileNotice case final message?) Notice(message: message, tone: NoticeTone.error),
          if (listText.text.trim().isEmpty)
            SectionCard.rows(
              children: [
                SettingRow(
                  key: const ValueKey('list-choose-file'),
                  title: s.contentChooseFile,
                  hint: s.contentListFileHint,
                  onTap: busy ? null : _pickFile,
                ),
              ],
            ),
        ],
        Semantics(
          liveRegion: true,
          child: Text(
            [
              s.contentPasteFound(count),
              if (wordList.skipped > 0) s.contentPasteSkipped(wordList.skipped),
              if (count > limit)
                s.contentPasteTooMany(limit)
              else if (listTarget == null && count > wordListMaxCards)
                s.contentPasteSplit((count / wordListMaxCards).ceil(), wordListMaxCards),
            ].join(' '),
            style: variant,
          ),
        ),
        if (entries.isNotEmpty)
          SectionCard.rows(
            title: s.contentPastePreview,
            children: [
              for (final entry in entries.take(twoWay ? 6 : 5))
                SettingRow(title: entry.front, hint: entry.back, hintLines: 1, handwritten: true),
            ],
          ),
        if (listTarget == null) ...[
          KeyedSubtree(
            key: _titleKey,
            child: _titleField(s, focus: _titleFocus),
          ),
          LanguageField(controller: language),
        ],
        SectionCard.rows(
          children: [
            SettingSwitch(
              key: const ValueKey('list-two-way'),
              title: s.contentTwoWay,
              hint: s.contentTwoWayHint,
              value: twoWay,
              onChanged: busy ? null : (value) => setState(() => twoWay = value),
            ),
          ],
        ),
      ],
    );
  }

  Widget _agentPage(AppLocalizations s) => FormPage(
    title: s.contentAgent,
    leading: _leading,
    children: [
      Text(s.contentAgentHint(s.brand)),
      if (widget.session.user != null)
        SectionCard.rows(
          children: [
            SettingRow(
              key: const ValueKey('content-mcp-help'),
              title: s.mcpHelpTitle,
              hint: s.mcpHelpEntryHint,
              onTap: () => openPage(context, McpHelpScreen(session: widget.session)),
            ),
          ],
        ),
      SectionCard.rows(
        children: [
          ExpansionTile(
            key: const ValueKey('agent-steps'),
            title: Text(s.contentAgentSteps),
            maintainState: true,
            children: [SelectableText(s.contentAgentRecipe)],
          ),
        ],
      ),
    ],
  );
}

/// 内层导航的一页；内容变化时由外层重建，过渡与其他页面一致。
class _StepPage extends Page<void> {
  const _StepPage({super.key, super.name, required this.reduceMotion, required this.child});

  final bool reduceMotion;
  final Widget child;

  @override
  Route<void> createRoute(BuildContext context) => _StepRoute(this);
}

class _StepRoute extends PageRoute<void> with MaterialRouteTransitionMixin<void> {
  _StepRoute(_StepPage page) : super(settings: page);

  _StepPage get _page => settings as _StepPage;

  @override
  Widget buildContent(BuildContext context) => _page.child;

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => _page.reduceMotion ? Duration.zero : super.transitionDuration;

  @override
  Duration get reverseTransitionDuration => _page.reduceMotion ? Duration.zero : super.reverseTransitionDuration;
}
