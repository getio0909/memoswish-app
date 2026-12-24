/// 学习微卡片相关协议模型。
///
/// 镜像 `server/crates/memoswish-protocol/src/card.rs`，字段名与 JSON 完全一致。
/// 修改流程：先改 Rust → `make contracts` → 再改这里 → 跑 `test/contract`。
library;

import '../../core/json.dart';
import 'community.dart';
import 'content_lifecycle.dart';

/// 默认卡片渲染模板。
const String defaultCardTemplate = 'basic';

/// 二进制资产引用（音频、图片等），`sha256` 同时作为客户端磁盘缓存键。
class AssetRef {
  /// 构造资产引用。
  const AssetRef({required this.key, required this.url, required this.mime, required this.bytes, required this.sha256});

  /// 从 JSON 解析。
  factory AssetRef.fromJson(JsonMap json) => AssetRef(
    key: json.reqString('key'),
    url: json.reqString('url'),
    mime: json.reqString('mime'),
    bytes: json.reqInt('bytes'),
    sha256: json.reqString('sha256'),
  );

  /// 对象存储内部键。
  final String key;

  /// 下载地址；以 `/` 开头表示相对服务端 base URL。
  final String url;

  /// MIME 类型。
  final String mime;

  /// 字节数。
  final int bytes;

  /// 内容哈希（十六进制）。
  final String sha256;

  /// 序列化为 JSON。
  JsonMap toJson() => {'bytes': bytes, 'key': key, 'mime': mime, 'sha256': sha256, 'url': url};

  @override
  bool operator ==(Object other) => other is AssetRef && other.sha256 == sha256 && other.url == url;

  @override
  int get hashCode => Object.hash(sha256, url);
}

/// 卡面内容块（以 `type` 字段区分的标签联合）。
///
/// 客户端对未知 `type` 回退为 [UnknownContentBlock]，保证向前兼容。
sealed class ContentBlock {
  /// 构造内容块。
  const ContentBlock();

  /// 从 JSON 解析内容块；未知 `type` 解析为 [UnknownContentBlock]。
  factory ContentBlock.fromJson(JsonMap json) {
    final type = json.optString('type') ?? '';
    return switch (type) {
      'text' => TextBlock.fromJson(json),
      'code' => CodeBlock.fromJson(json),
      'math' => MathBlock.fromJson(json),
      'image' => ImageBlock.fromJson(json),
      'quote' => QuoteBlock.fromJson(json),
      'list' => ListBlock.fromJson(json),
      'table' => TableBlock.fromJson(json),
      'link' => LinkBlock.fromJson(json),
      _ => UnknownContentBlock(type: type, raw: Map<String, Object?>.from(json)),
    };
  }

  /// 协议 `type` 标识。
  String get type;

  /// 该块中适合朗读的纯文本（仅文本与引用块返回非空）。
  String? get speakableText => null;

  /// 该块引用的二进制资产（图片或发音录音）。
  AssetRef? get assetRef => null;

  /// 序列化为 JSON。
  JsonMap toJson();
}

/// 文本内容块（支持轻量 Markdown）。
final class TextBlock extends ContentBlock {
  /// 构造文本块。
  const TextBlock({required this.text, this.lang, this.pronunciationAudio});

  /// 从 JSON 解析。
  factory TextBlock.fromJson(JsonMap json) => TextBlock(
    text: json.reqString('text'),
    lang: json.optString('lang'),
    pronunciationAudio: json.optObject('pronunciation_audio', AssetRef.fromJson),
  );

  /// 文本内容。
  final String text;
  final String? lang;
  final AssetRef? pronunciationAudio;

  @override
  AssetRef? get assetRef => pronunciationAudio;

  @override
  String get type => 'text';

  @override
  String? get speakableText => text;

  @override
  JsonMap toJson() => {
    'text': text,
    'type': type,
    if (lang != null) 'lang': lang,
    if (pronunciationAudio != null) 'pronunciation_audio': pronunciationAudio!.toJson(),
  };
}

/// 代码片段内容块。
final class CodeBlock extends ContentBlock {
  /// 构造代码块。
  const CodeBlock({required this.language, required this.source, this.highlightLines = const []});

  /// 从 JSON 解析。
  factory CodeBlock.fromJson(JsonMap json) => CodeBlock(
    language: json.reqString('language'),
    source: json.reqString('source'),
    highlightLines: json.intList('highlight_lines'),
  );

  /// 语言标识，例如 `rust`、`python`。
  final String language;

  /// 源码文本。
  final String source;

  /// 需要高亮的行号（从 1 开始）。
  final List<int> highlightLines;

  @override
  String get type => 'code';

  @override
  JsonMap toJson() {
    final map = <String, dynamic>{'language': language, 'source': source, 'type': type};
    if (highlightLines.isNotEmpty) {
      map['highlight_lines'] = highlightLines;
    }
    return map;
  }
}

/// 数学 / 化学公式（LaTeX）内容块。
final class MathBlock extends ContentBlock {
  /// 构造公式块。
  const MathBlock({required this.latex, this.display = false});

  /// 从 JSON 解析。
  factory MathBlock.fromJson(JsonMap json) =>
      MathBlock(latex: json.reqString('latex'), display: json.boolOr('display', false));

  /// LaTeX 公式源码。
  final String latex;

  /// 是否独立成行展示。
  final bool display;

  @override
  String get type => 'math';

  @override
  JsonMap toJson() => {'display': display, 'latex': latex, 'type': type};
}

/// 图片内容块。
final class ImageBlock extends ContentBlock {
  /// 构造图片块。
  const ImageBlock({required this.asset, this.alt = ''});

  /// 从 JSON 解析。
  factory ImageBlock.fromJson(JsonMap json) =>
      ImageBlock(asset: json.reqObject('asset', AssetRef.fromJson), alt: json.optString('alt') ?? '');

  /// 图片资产引用。
  final AssetRef asset;

  /// 替代文本（无障碍与占位展示）。
  final String alt;

  @override
  String get type => 'image';

  @override
  AssetRef? get assetRef => asset;

  @override
  JsonMap toJson() {
    final map = <String, dynamic>{'asset': asset.toJson(), 'type': type};
    if (alt.isNotEmpty) {
      map['alt'] = alt;
    }
    return map;
  }
}

/// 引用 / 名言内容块。
final class QuoteBlock extends ContentBlock {
  /// 构造引用块。
  const QuoteBlock({required this.text, this.source, this.lang, this.pronunciationAudio});

  /// 从 JSON 解析。
  factory QuoteBlock.fromJson(JsonMap json) => QuoteBlock(
    text: json.reqString('text'),
    source: json.optString('source'),
    lang: json.optString('lang'),
    pronunciationAudio: json.optObject('pronunciation_audio', AssetRef.fromJson),
  );

  /// 引用正文。
  final String text;

  /// 出处或作者（可选）。
  final String? source;
  final String? lang;
  final AssetRef? pronunciationAudio;

  @override
  AssetRef? get assetRef => pronunciationAudio;

  @override
  String get type => 'quote';

  @override
  String? get speakableText => text;

  @override
  JsonMap toJson() {
    final map = <String, dynamic>{'text': text, 'type': type};
    putIfNotNull(map, 'source', source);
    putIfNotNull(map, 'lang', lang);
    putIfNotNull(map, 'pronunciation_audio', pronunciationAudio?.toJson());
    return map;
  }
}

/// 列表内容块。
final class ListBlock extends ContentBlock {
  /// 构造列表块。
  const ListBlock({required this.items, this.ordered = false});

  /// 从 JSON 解析。
  factory ListBlock.fromJson(JsonMap json) =>
      ListBlock(items: json.stringList('items'), ordered: json.boolOr('ordered', false));

  /// 列表项。
  final List<String> items;

  /// 是否为有序列表。
  final bool ordered;

  @override
  String get type => 'list';

  @override
  JsonMap toJson() => {'items': items, 'ordered': ordered, 'type': type};
}

/// 表格内容块。
final class TableBlock extends ContentBlock {
  /// 构造表格块。
  const TableBlock({required this.rows, this.header = const []});

  /// 从 JSON 解析。
  factory TableBlock.fromJson(JsonMap json) {
    final rawRows = asJsonList(json['rows'], 'rows');
    final rows = rawRows
        .map((row) => asJsonList(row, 'rows[]').map((cell) => cell.toString()).toList(growable: false))
        .toList(growable: false);
    return TableBlock(header: json.stringList('header'), rows: rows);
  }

  /// 表头列（可选）。
  final List<String> header;

  /// 数据行。
  final List<List<String>> rows;

  @override
  String get type => 'table';

  @override
  JsonMap toJson() {
    final map = <String, dynamic>{'rows': rows, 'type': type};
    if (header.isNotEmpty) {
      map['header'] = header;
    }
    return map;
  }
}

/// 外部链接内容块。
final class LinkBlock extends ContentBlock {
  /// 构造链接块。
  const LinkBlock({required this.url, this.title});

  /// 从 JSON 解析。
  factory LinkBlock.fromJson(JsonMap json) => LinkBlock(url: json.reqString('url'), title: json.optString('title'));

  /// 链接地址。
  final String url;

  /// 链接标题（可选）。
  final String? title;

  @override
  String get type => 'link';

  @override
  JsonMap toJson() {
    final map = <String, dynamic>{'type': type, 'url': url};
    putIfNotNull(map, 'title', title);
    return map;
  }
}

/// 未知类型内容块（向前兼容服务端新增的块类型）。
final class UnknownContentBlock extends ContentBlock {
  /// 构造未知内容块。
  const UnknownContentBlock({required this.type, this.raw = const {}});

  @override
  final String type;

  /// 原始 JSON 字典。
  final Map<String, Object?> raw;

  @override
  JsonMap toJson() => {...raw, 'type': type};
}

/// 卡片的一面（正面 / 背面）。
class CardFace {
  /// 构造卡面。
  const CardFace({
    this.title = '',
    this.titleLang,
    this.titlePronunciationAudio,
    this.subtitle,
    this.blocks = const [],
  });

  /// 便捷构造：标题 + 可选单段文本块。
  factory CardFace.simple({required String title, String text = '', String? subtitle}) => CardFace(
    title: title,
    subtitle: subtitle,
    blocks: text.isEmpty ? const [] : [TextBlock(text: text)],
  );

  /// 从 JSON 解析。
  factory CardFace.fromJson(JsonMap json) => CardFace(
    title: json.optString('title') ?? '',
    titleLang: json.optString('title_lang'),
    titlePronunciationAudio: json.optObject('title_pronunciation_audio', AssetRef.fromJson),
    subtitle: json.optString('subtitle'),
    blocks: json.objectList('blocks', ContentBlock.fromJson),
  );

  /// 主标题。
  final String title;
  final String? titleLang;
  final AssetRef? titlePronunciationAudio;

  /// 副标题：音标 / 拼音 / 年代 / 化学式 / 作者等任意短注释（可选）。
  final String? subtitle;

  /// 按顺序渲染的内容块。
  final List<ContentBlock> blocks;

  /// 第一个可朗读内容块的文本（若不存在则返回空字符串）。
  String get primaryText {
    for (final b in blocks) {
      final t = b.speakableText;
      if (t != null) {
        return t;
      }
    }
    return '';
  }

  /// 第一个代码块（若不存在则返回 null）。
  CodeBlock? get firstCodeBlock {
    for (final b in blocks) {
      if (b is CodeBlock) {
        return b;
      }
    }
    return null;
  }

  /// 序列化为 JSON。
  JsonMap toJson() {
    final map = <String, dynamic>{'blocks': blocks.map((b) => b.toJson()).toList(), 'title': title};
    putIfNotNull(map, 'subtitle', subtitle);
    putIfNotNull(map, 'title_lang', titleLang);
    putIfNotNull(map, 'title_pronunciation_audio', titlePronunciationAudio?.toJson());
    return map;
  }
}

/// 逐字（逐词）时间戳，驱动卡拉 OK 高亮。
class WordTimestamp {
  /// 构造时间戳。
  const WordTimestamp({
    required this.text,
    required this.startMs,
    required this.endMs,
    required this.charStart,
    required this.charEnd,
  });

  /// 从 JSON 解析。
  factory WordTimestamp.fromJson(JsonMap json) => WordTimestamp(
    text: json.reqString('text'),
    startMs: json.reqInt('start_ms'),
    endMs: json.reqInt('end_ms'),
    charStart: json.reqInt('char_start'),
    charEnd: json.reqInt('char_end'),
  );

  /// 展示文本。
  final String text;

  /// 起始时间（毫秒）。
  final int startMs;

  /// 结束时间（毫秒）。
  final int endMs;

  /// 在原文中的起始 Unicode 标量下标（含）。
  final int charStart;

  /// 在原文中的结束 Unicode 标量下标（不含）。
  final int charEnd;

  /// 序列化为 JSON。
  JsonMap toJson() => {
    'char_end': charEnd,
    'char_start': charStart,
    'end_ms': endMs,
    'start_ms': startMs,
    'text': text,
  };
}

/// TTS 发音音轨。
class TtsTrack {
  /// 构造音轨。
  const TtsTrack({
    this.alignmentQuality,
    this.audioKind,
    this.provenance,
    required this.audio,
    required this.text,
    required this.language,
    required this.voice,
    required this.engine,
    required this.durationMs,
    required this.words,
  });

  /// 从 JSON 解析。
  factory TtsTrack.fromJson(JsonMap json) => TtsTrack(
    alignmentQuality: json.optString('alignment_quality') == null
        ? null
        : AlignmentQuality.fromWire(json.reqString('alignment_quality')),
    audioKind: json.optString('audio_kind') == null ? null : AudioKind.fromWire(json.reqString('audio_kind')),
    provenance: json.optObject('provenance', ContentProvenance.fromJson),
    audio: json.reqObject('audio', AssetRef.fromJson),
    text: json.reqString('text'),
    language: json.reqString('language'),
    voice: json.reqString('voice'),
    engine: json.reqString('engine'),
    durationMs: json.reqInt('duration_ms'),
    words: json.objectList('words', WordTimestamp.fromJson),
  );

  final AlignmentQuality? alignmentQuality;
  final AudioKind? audioKind;
  final ContentProvenance? provenance;

  /// 音频资产。
  final AssetRef audio;

  /// 被朗读的原文。
  final String text;

  /// BCP-47 语言标签。
  final String language;

  /// 音色标识。
  final String voice;

  /// 生成引擎标识。
  final String engine;

  /// 总时长（毫秒）。
  final int durationMs;

  /// 逐词时间戳（按 start_ms 升序、互不重叠）。
  final List<WordTimestamp> words;

  /// 序列化为 JSON。
  JsonMap toJson() => {
    if (alignmentQuality != null) 'alignment_quality': alignmentQuality!.wire,
    if (audioKind != null) 'audio_kind': audioKind!.wire,
    if (provenance != null) 'provenance': provenance!.toJson(),
    'audio': audio.toJson(),
    'duration_ms': durationMs,
    'engine': engine,
    'language': language,
    'text': text,
    'voice': voice,
    'words': words.map((w) => w.toJson()).toList(),
  };
}

/// 背景音乐曲目。
class BgmTrack {
  /// 构造曲目。
  const BgmTrack({
    this.pcm,
    this.provenance,
    required this.id,
    required this.title,
    required this.asset,
    required this.durationMs,
    required this.bpm,
    required this.energy,
    required this.license,
    this.revision = 1,
    this.artist,
    this.moods = const [],
    this.loopStartMs = 0,
    this.loopEndMs = 0,
  });

  /// 从 JSON 解析。
  factory BgmTrack.fromJson(JsonMap json) => BgmTrack(
    pcm: json.optObject('pcm', PcmLoop.fromJson),
    provenance: json.optObject('provenance', ContentProvenance.fromJson),
    id: json.reqString('id'),
    revision: json.intOr('revision', 1),
    title: json.reqString('title'),
    artist: json.optString('artist'),
    asset: json.reqObject('asset', AssetRef.fromJson),
    durationMs: json.reqInt('duration_ms'),
    bpm: json.reqInt('bpm'),
    moods: json.stringList('moods'),
    energy: json.reqDouble('energy'),
    loopStartMs: json.intOr('loop_start_ms', 0),
    loopEndMs: json.intOr('loop_end_ms', 0),
    license: json.reqString('license'),
  );

  final PcmLoop? pcm;
  final ContentProvenance? provenance;

  /// 曲目 ID。
  final String id;

  /// 曲库版本，历史 JSON 从 1 开始。
  final int revision;

  /// 标题。
  final String title;

  /// 作者（可选）。
  final String? artist;

  /// 音频资产。
  final AssetRef asset;

  /// 时长（毫秒）。
  final int durationMs;

  /// 节拍（BPM）。
  final int bpm;

  /// 情绪标签。
  final List<String> moods;

  /// 能量值 0~1。
  final double energy;

  /// 循环起点（毫秒）。
  final int loopStartMs;

  /// 循环终点（毫秒，0 表示整首）。
  final int loopEndMs;

  /// 授权信息。
  final String license;

  /// 序列化为 JSON。
  JsonMap toJson() {
    final map = <String, dynamic>{
      'asset': asset.toJson(),
      'bpm': bpm,
      'duration_ms': durationMs,
      'energy': energy,
      'id': id,
      'revision': revision,
      'license': license,
      'loop_end_ms': loopEndMs,
      'loop_start_ms': loopStartMs,
      'moods': moods,
      'title': title,
    };
    putIfNotNull(map, 'pcm', pcm?.toJson());
    putIfNotNull(map, 'provenance', provenance?.toJson());
    putIfNotNull(map, 'artist', artist);
    return map;
  }
}

/// BGM 跨卡片策略。
enum BgmPolicy {
  /// 连续播放，不重新开始。
  continue_('continue'),

  /// `theme_key` 变化时交叉淡入淡出切换曲目。
  switchOnTheme('switch_on_theme'),

  /// 本卡静音 BGM。
  silence('silence');

  const BgmPolicy(this.wire);

  /// 协议字符串。
  final String wire;

  /// 从协议字符串解析；未知值回退为 [continue_]。
  static BgmPolicy fromWire(String? value) =>
      BgmPolicy.values.firstWhere((e) => e.wire == value, orElse: () => BgmPolicy.continue_);
}

/// 卡片挂载的 BGM。
class BgmBinding {
  /// 构造挂载。
  const BgmBinding({
    required this.track,
    required this.themeKey,
    required this.baseVolume,
    this.policy = BgmPolicy.continue_,
  });

  /// 从 JSON 解析。
  factory BgmBinding.fromJson(JsonMap json) => BgmBinding(
    track: json.reqObject('track', BgmTrack.fromJson),
    policy: BgmPolicy.fromWire(json.optString('policy')),
    themeKey: json.reqString('theme_key'),
    baseVolume: json.reqDouble('base_volume'),
  );

  /// 曲目。
  final BgmTrack track;

  /// 跨卡片策略。
  final BgmPolicy policy;

  /// 主题键（同主题连续播放）。
  final String themeKey;

  /// 基础音量 0~1。
  final double baseVolume;

  /// 序列化为 JSON。
  JsonMap toJson() => {
    'base_volume': baseVolume,
    'policy': policy.wire,
    'theme_key': themeKey,
    'track': track.toJson(),
  };
}

/// 闪避包络曲线。
enum DuckCurve {
  /// 线性。
  linear('linear'),

  /// 缓出（先快后慢）。
  easeOut('ease_out'),

  /// 指数。
  exponential('exponential');

  const DuckCurve(this.wire);

  /// 协议字符串。
  final String wire;

  /// 从协议字符串解析；未知值回退为 [easeOut]。
  static DuckCurve fromWire(String? value) =>
      DuckCurve.values.firstWhere((e) => e.wire == value, orElse: () => DuckCurve.easeOut);
}

/// 音频闪避参数：TTS 发声时压低 BGM。
class DuckingParams {
  /// 构造闪避参数（默认值即产品规范：150ms 内压到 25%）。
  const DuckingParams({
    this.duckRatio = 0.25,
    this.attackMs = 150,
    this.holdMs = 120,
    this.releaseMs = 400,
    this.curve = DuckCurve.easeOut,
  });

  /// 从 JSON 解析。
  factory DuckingParams.fromJson(JsonMap json) => DuckingParams(
    duckRatio: json.reqDouble('duck_ratio'),
    attackMs: json.reqInt('attack_ms'),
    holdMs: json.reqInt('hold_ms'),
    releaseMs: json.reqInt('release_ms'),
    curve: DuckCurve.fromWire(json.optString('curve')),
  );

  /// 协议默认值。
  static const DuckingParams defaults = DuckingParams();

  /// 闪避后 BGM 占基础音量比例。
  final double duckRatio;

  /// 压低耗时（毫秒）。
  final int attackMs;

  /// TTS 结束后保持压低的时间（毫秒）。
  final int holdMs;

  /// 恢复耗时（毫秒）。
  final int releaseMs;

  /// 曲线形状。
  final DuckCurve curve;

  /// 序列化为 JSON。
  JsonMap toJson() => {
    'attack_ms': attackMs,
    'curve': curve.wire,
    'duck_ratio': duckRatio,
    'hold_ms': holdMs,
    'release_ms': releaseMs,
  };
}

/// 卡片视觉主题。
class CardVisual {
  /// 构造视觉主题。
  const CardVisual({this.background = '#101018', this.accent = '#FE2C55', this.image});

  /// 从 JSON 解析。
  factory CardVisual.fromJson(JsonMap json) => CardVisual(
    background: json.reqString('background'),
    accent: json.reqString('accent'),
    image: json.optObject('image', AssetRef.fromJson),
  );

  /// 背景色（#RRGGBB）。
  final String background;

  /// 强调色（#RRGGBB）。
  final String accent;

  /// 背景图（可选）。
  final AssetRef? image;

  /// 序列化为 JSON。
  JsonMap toJson() {
    final map = <String, dynamic>{'accent': accent, 'background': background};
    putIfNotNull(map, 'image', image?.toJson());
    return map;
  }
}

/// 学习微卡片。
class LearnCard {
  /// 构造卡片。
  const LearnCard({
    this.content,
    required this.id,
    required this.deckId,
    required this.language,
    required this.front,
    required this.back,
    required this.createdAt,
    required this.updatedAt,
    this.template = defaultCardTemplate,
    this.tags = const [],
    this.attributes = const {},
    this.tts,
    this.bgm,
    this.ducking = DuckingParams.defaults,
    this.visual = const CardVisual(),
    this.revision = 1,
  });

  /// 从 JSON 解析。
  factory LearnCard.fromJson(JsonMap json) => LearnCard(
    content: json.optObject('content', ContentMetadata.fromJson),
    id: json.reqString('id'),
    deckId: json.reqString('deck_id'),
    template: json.optString('template') ?? defaultCardTemplate,
    language: json.reqString('language'),
    front: json.reqObject('front', CardFace.fromJson),
    back: json.reqObject('back', CardFace.fromJson),
    tags: json.stringList('tags'),
    attributes: json['attributes'] == null ? const {} : Map<String, Object?>.from(asJsonMap(json['attributes'])),
    tts: json.optObject('tts', TtsTrack.fromJson),
    bgm: json.optObject('bgm', BgmBinding.fromJson),
    ducking: json.optObject('ducking', DuckingParams.fromJson) ?? DuckingParams.defaults,
    visual: json.optObject('visual', CardVisual.fromJson) ?? const CardVisual(),
    revision: json.intOr('revision', 1),
    createdAt: json.reqDateTime('created_at'),
    updatedAt: json.reqDateTime('updated_at'),
  );

  /// 卡片 ID。
  final String id;

  /// 所属卡组 ID。
  final String deckId;

  /// 渲染模板提示（自由字符串，如 `basic`、`term`、`code`、`formula`）。
  final String template;

  /// 主语言（BCP-47）。
  final String language;

  /// 正面。
  final CardFace front;

  /// 背面。
  final CardFace back;

  /// 标签。
  final List<String> tags;

  /// 领域特有的结构化元数据（任意键值）。
  final Map<String, Object?> attributes;

  /// TTS 音轨（可选）。
  final TtsTrack? tts;

  /// BGM 挂载（可选）。
  final BgmBinding? bgm;

  /// 闪避参数。
  final DuckingParams ducking;

  /// 视觉主题。
  final CardVisual visual;

  /// 内容版本号。
  final int revision;

  /// 创建时间（UTC）。
  final DateTime createdAt;

  /// 更新时间（UTC）。
  final DateTime updatedAt;

  final ContentMetadata? content;
  bool get published => content == null || content!.publication == 'published';

  /// 客户端卡片缓存键：`card_id + revision`。
  String get cacheKey => '$id@$revision';

  /// 该卡片引用的全部资产（TTS、BGM、发音录音、正反面图片块与背景图），按播放重要性排序并按 sha256 去重。
  List<AssetRef> get assets {
    final seen = <String>{};
    final out = <AssetRef>[];
    final candidates = <AssetRef?>[
      tts?.audio,
      bgm?.track.asset,
      front.titlePronunciationAudio,
      for (final b in front.blocks) b.assetRef,
      back.titlePronunciationAudio,
      for (final b in back.blocks) b.assetRef,
      visual.image,
    ];
    for (final a in candidates) {
      if (a != null && seen.add(a.sha256)) {
        out.add(a);
      }
    }
    return out;
  }

  /// 序列化为 JSON。
  JsonMap toJson() {
    final map = <String, dynamic>{
      'back': back.toJson(),
      'created_at': formatRfc3339(createdAt),
      'deck_id': deckId,
      'ducking': ducking.toJson(),
      'front': front.toJson(),
      'id': id,
      'language': language,
      'revision': revision,
      'tags': tags,
      'template': template,
      'updated_at': formatRfc3339(updatedAt),
      'visual': visual.toJson(),
    };
    if (attributes.isNotEmpty) {
      map['attributes'] = attributes;
    }
    putIfNotNull(map, 'content', content?.toJson());
    putIfNotNull(map, 'tts', tts?.toJson());
    putIfNotNull(map, 'bgm', bgm?.toJson());
    return map;
  }
}

/// 卡组。
class Deck {
  /// 构造卡组。
  const Deck({
    this.revision,
    required this.id,
    required this.title,
    required this.language,
    required this.cardCount,
    required this.createdAt,
    this.description = '',
    this.tags = const [],
  });

  /// 从 JSON 解析。
  factory Deck.fromJson(JsonMap json) => Deck(
    revision: json['revision'] == null ? null : json.reqInt('revision'),
    id: json.reqString('id'),
    title: json.reqString('title'),
    description: json.optString('description') ?? '',
    language: json.reqString('language'),
    tags: json.stringList('tags'),
    cardCount: json.reqInt('card_count'),
    createdAt: json.reqDateTime('created_at'),
  );

  final int? revision;

  /// 卡组 ID。
  final String id;

  /// 标题。
  final String title;

  /// 描述。
  final String description;

  /// 语言。
  final String language;

  /// 标签。
  final List<String> tags;

  /// 卡片数。
  final int cardCount;

  /// 创建时间。
  final DateTime createdAt;

  /// 序列化为 JSON。
  JsonMap toJson() => {
    if (revision != null) 'revision': revision,
    'card_count': cardCount,
    'created_at': formatRfc3339(createdAt),
    'description': description,
    'id': id,
    'language': language,
    'tags': tags,
    'title': title,
  };
}

/// 卡组内容包（Deck Pack）：用于一键导出与跨实例导入卡组及卡片元数据。
class DeckPack {
  /// 构造卡组内容包。
  const DeckPack({
    required this.deck,
    required this.cards,
    required this.exportedAt,
    this.communityNotice,
    this.communityNotices = const {},
    this.version = '1.0',
  });

  /// 从 JSON 解析。
  factory DeckPack.fromJson(JsonMap json) => DeckPack(
    version: json.optString('version') ?? '1.0',
    deck: json.reqObject('deck', Deck.fromJson),
    cards: json.objectList('cards', LearnCard.fromJson),
    exportedAt: json.reqDateTime('exported_at'),
    communityNotice: json.optObject('community_notice', CommunityDeckNotice.fromJson),
    communityNotices:
        json.optObject(
          'community_notices',
          (notices) =>
              notices.map((digest, value) => MapEntry(digest, CommunityAttributionNotice.fromJson(asJsonMap(value)))),
        ) ??
        const {},
  );

  /// 内容包格式版本（默认 `1.0`）。
  final String version;

  /// 卡组定义。
  final Deck deck;

  /// 卡组内的卡片列表。
  final List<LearnCard> cards;

  final CommunityDeckNotice? communityNotice;
  final Map<String, CommunityAttributionNotice> communityNotices;

  /// 导出时间（UTC）。
  final DateTime exportedAt;

  /// 序列化为 JSON。
  JsonMap toJson() => {
    'cards': cards.map((c) => c.toJson()).toList(),
    'deck': deck.toJson(),
    'exported_at': formatRfc3339(exportedAt),
    if (communityNotice != null) 'community_notice': communityNotice!.toJson(),
    if (communityNotices.isNotEmpty)
      'community_notices': communityNotices.map((digest, notice) => MapEntry(digest, notice.toJson())),
    'version': version,
  };
}

/// 服务端可执行的学习任务，协议 2.37 起提供；省略表示解释卡片。
enum ExplainTask {
  moreExamples('more_examples'),
  checkSentence('check_sentence');

  const ExplainTask(this.wire);
  final String wire;

  static ExplainTask? fromWire(String? value) => values.where((task) => task.wire == value).firstOrNull;
}

/// `POST /v1/cards/{card_id}/explain` 请求参数。
class ExplainRequest {
  /// 构造解析请求。
  const ExplainRequest({this.question, this.locale, this.requestId, this.task});

  /// 从 JSON 解析。
  factory ExplainRequest.fromJson(JsonMap json) => ExplainRequest(
    question: json.optString('question'),
    locale: json.optString('locale'),
    requestId: json.optString('request_id'),
    task: ExplainTask.fromWire(json.optString('task')),
  );

  /// 学习任务；检查句子时把句子放在 [question]。
  final ExplainTask? task;

  /// 服务器持久调用身份。
  final String? requestId;

  /// 用户追问的问题（为空时生成默认深度解析与类比）。
  final String? question;

  /// 期望输出语言（BCP-47）。
  final String? locale;

  /// 序列化为 JSON。
  JsonMap toJson() {
    final map = <String, dynamic>{};
    putIfNotNull(map, 'locale', locale);
    putIfNotNull(map, 'question', question);
    putIfNotNull(map, 'request_id', requestId);
    putIfNotNull(map, 'task', task?.wire);
    return map;
  }
}

/// 卡片 AI 深度解析响应（长按抽屉展示）。
class CardExplanation {
  /// 构造卡片深度解析。
  const CardExplanation({
    required this.cardId,
    required this.summary,
    required this.keyPoints,
    required this.analogy,
    required this.provider,
    required this.generatedAt,
    this.followUpQuestions = const [],
    this.operation,
  });

  /// 从 JSON 解析。
  factory CardExplanation.fromJson(JsonMap json) => CardExplanation(
    operation: json['operation'] == null ? null : ExplainOperation.fromJson(asJsonMap(json['operation'])),
    cardId: json.reqString('card_id'),
    summary: json.reqString('summary'),
    keyPoints: json.stringList('key_points'),
    analogy: json.reqString('analogy'),
    followUpQuestions: json.stringList('follow_up_questions'),
    provider: json.reqString('provider'),
    generatedAt: json.reqDateTime('generated_at'),
  );

  /// 持久处置与解释正文分别保存。
  final ExplainOperation? operation;

  /// 关联卡片 ID。
  final String cardId;

  /// 一句话核心直觉总结。
  final String summary;

  /// 结构化拆解要点。
  final List<String> keyPoints;

  /// 帮助记忆的生活化类比 / 助记法。
  final String analogy;

  /// 推荐追问问题。
  final List<String> followUpQuestions;

  /// 解析来源（如 `builtin-heuristic` 或 `openai:gpt-4o-mini`）。
  final String provider;

  /// 只有当前协议已知的模型来源才标记为 AI。
  bool get usesAi => provider.startsWith('openai:') && provider.length > 'openai:'.length;

  /// 生成时间（UTC）。
  final DateTime generatedAt;

  /// 序列化为 JSON。
  JsonMap toJson() => {
    if (operation != null) 'operation': operation!.toJson(),
    'analogy': analogy,
    'card_id': cardId,
    'follow_up_questions': followUpQuestions,
    'generated_at': formatRfc3339(generatedAt),
    'key_points': keyPoints,
    'provider': provider,
    'summary': summary,
  };
}

/// 内容编辑草稿，与 Rust 线模型保持一致。
class CardDraft {
  const CardDraft({
    required this.deckId,
    required this.front,
    this.id,
    this.expectedRevision,
    this.template,
    this.language,
    this.back = const CardFace(),
    this.tags = const [],
    this.attributes = const {},
    this.ducking,
    this.visual,
  });

  factory CardDraft.fromJson(JsonMap json) => CardDraft(
    id: json.optString('id'),
    expectedRevision: json['expected_revision'] == null ? null : json.reqInt('expected_revision'),
    deckId: json.reqString('deck_id'),
    template: json.optString('template'),
    language: json.optString('language'),
    front: json.reqObject('front', CardFace.fromJson),
    back: json.optObject('back', CardFace.fromJson) ?? const CardFace(),
    tags: json.stringList('tags'),
    attributes: json['attributes'] == null ? const {} : Map<String, Object?>.from(asJsonMap(json['attributes'])),
    ducking: json.optObject('ducking', DuckingParams.fromJson),
    visual: json.optObject('visual', CardVisual.fromJson),
  );

  /// 编辑始终携带当前快照版本，新建草稿省略版本。
  factory CardDraft.fromCard(LearnCard card) => CardDraft(
    id: card.id,
    expectedRevision: card.revision,
    deckId: card.deckId,
    template: card.template,
    language: card.language,
    front: card.front,
    back: card.back,
    tags: card.tags,
    attributes: card.attributes,
    ducking: card.ducking,
    visual: card.visual,
  );

  final String? id;
  final int? expectedRevision;
  final String deckId;
  final String? template;
  final String? language;
  final CardFace front;
  final CardFace back;
  final List<String> tags;
  final Map<String, Object?> attributes;
  final DuckingParams? ducking;
  final CardVisual? visual;

  JsonMap toJson() {
    final map = <String, dynamic>{
      'deck_id': deckId,
      'front': front.toJson(),
      'back': back.toJson(),
      'tags': tags,
      'attributes': attributes,
    };
    putIfNotNull(map, 'id', id);
    putIfNotNull(map, 'expected_revision', expectedRevision);
    putIfNotNull(map, 'template', template);
    putIfNotNull(map, 'language', language);
    putIfNotNull(map, 'ducking', ducking?.toJson());
    putIfNotNull(map, 'visual', visual?.toJson());
    return map;
  }
}

/// 删除内容的版本前提。
class RevisionPrecondition {
  const RevisionPrecondition({this.expectedRevision});

  factory RevisionPrecondition.fromJson(JsonMap json) => RevisionPrecondition(
    expectedRevision: json['expected_revision'] == null ? null : json.reqInt('expected_revision'),
  );

  final int? expectedRevision;

  JsonMap toJson() {
    final map = <String, dynamic>{};
    putIfNotNull(map, 'expected_revision', expectedRevision);
    return map;
  }
}

/// 未知处置保守地按费用未决处理。
enum ExplainDisposition {
  local,
  pending,
  unresolved,
  settled,
  suppressed,
  expired,
  cancelled;

  static ExplainDisposition fromWire(String value) =>
      ExplainDisposition.values.firstWhere((item) => item.name == value, orElse: () => ExplainDisposition.unresolved);
}

/// 解释操作的最小回执。
class ExplainOperation {
  const ExplainOperation({required this.requestId, required this.disposition, this.accounting});
  factory ExplainOperation.fromJson(JsonMap json) => ExplainOperation(
    requestId: json.reqString('request_id'),
    disposition: ExplainDisposition.fromWire(json.reqString('disposition')),
    accounting: json['accounting'] == null ? null : ExplainAccounting.fromJson(asJsonMap(json['accounting'])),
  );
  final String requestId;
  final ExplainDisposition disposition;
  final ExplainAccounting? accounting;
  JsonMap toJson() {
    final map = <String, dynamic>{'request_id': requestId, 'disposition': disposition.name};
    putIfNotNull(map, 'accounting', accounting?.toJson());
    return map;
  }
}

/// 仅具有核账权限的调用方使用，不包含任意提供者正文。
class ExplainReconcileRequest {
  const ExplainReconcileRequest({this.inputTokens, this.outputTokens, this.notChargedReferenceSha256});
  factory ExplainReconcileRequest.fromJson(JsonMap json) => ExplainReconcileRequest(
    inputTokens: json['input_tokens'] == null ? null : json.reqInt('input_tokens'),
    outputTokens: json['output_tokens'] == null ? null : json.reqInt('output_tokens'),
    notChargedReferenceSha256: json.optString('not_charged_reference_sha256'),
  );
  final int? inputTokens;
  final int? outputTokens;
  final String? notChargedReferenceSha256;
  JsonMap toJson() {
    final map = <String, dynamic>{};
    putIfNotNull(map, 'input_tokens', inputTokens);
    putIfNotNull(map, 'output_tokens', outputTokens);
    putIfNotNull(map, 'not_charged_reference_sha256', notChargedReferenceSha256);
    return map;
  }
}

/// 原账期账本的独立请求、token 与金额维度。
class ExplainAccounting {
  const ExplainAccounting({
    required this.requests,
    required this.attempts,
    required this.period,
    required this.currency,
    required this.heldMicrocurrency,
    required this.committedMicrocurrency,
    this.inputTokens,
    this.outputTokens,
  });
  factory ExplainAccounting.fromJson(JsonMap json) => ExplainAccounting(
    requests: json.reqInt('requests'),
    attempts: json.reqInt('attempts'),
    period: json.reqString('period'),
    currency: json.reqString('currency'),
    heldMicrocurrency: json.reqInt('held_microcurrency'),
    committedMicrocurrency: json.reqInt('committed_microcurrency'),
    inputTokens: json['input_tokens'] == null ? null : json.reqInt('input_tokens'),
    outputTokens: json['output_tokens'] == null ? null : json.reqInt('output_tokens'),
  );
  final int requests;
  final int attempts;
  final String period;
  final String currency;
  final int heldMicrocurrency;
  final int committedMicrocurrency;
  final int? inputTokens;
  final int? outputTokens;
  JsonMap toJson() => {
    'requests': requests,
    'attempts': attempts,
    'period': period,
    'currency': currency,
    'held_microcurrency': heldMicrocurrency,
    'committed_microcurrency': committedMicrocurrency,
    if (inputTokens != null) 'input_tokens': inputTokens,
    if (outputTokens != null) 'output_tokens': outputTokens,
  };
}

/// 未知枚举保留可解码性，缺省字段继续省略。
enum AlignmentQuality {
  native,
  estimated,
  unknown;

  String get wire => name;
  static AlignmentQuality fromWire(String value) => values.firstWhere((v) => v.name == value, orElse: () => unknown);
}

enum AudioKind {
  speech,
  demo,
  unknown;

  String get wire => name;
  static AudioKind fromWire(String value) => values.firstWhere((v) => v.name == value, orElse: () => unknown);
}

class PcmLoop {
  const PcmLoop({
    required this.sampleRate,
    required this.channels,
    required this.bitsPerSample,
    required this.frames,
    required this.sourceSha256,
    required this.sourceStartFrame,
    required this.sourceEndFrame,
  });
  factory PcmLoop.fromJson(JsonMap j) => PcmLoop(
    sampleRate: j.reqInt('sample_rate'),
    channels: j.reqInt('channels'),
    bitsPerSample: j.reqInt('bits_per_sample'),
    frames: j.reqInt('frames'),
    sourceSha256: j.reqString('source_sha256'),
    sourceStartFrame: j.reqInt('source_start_frame'),
    sourceEndFrame: j.reqInt('source_end_frame'),
  );
  final int sampleRate, channels, bitsPerSample, frames, sourceStartFrame, sourceEndFrame;
  final String sourceSha256;
  JsonMap toJson() => {
    'sample_rate': sampleRate,
    'channels': channels,
    'bits_per_sample': bitsPerSample,
    'frames': frames,
    'source_sha256': sourceSha256,
    'source_start_frame': sourceStartFrame,
    'source_end_frame': sourceEndFrame,
  };
}

enum SpeechDiagnosticState {
  unconfigured,
  unchecked,
  available,
  unavailable,
  demo,
  unknown;

  static SpeechDiagnosticState fromWire(String value) =>
      values.firstWhere((v) => v.name == value, orElse: () => unknown);
}

class SpeechDiagnostic {
  const SpeechDiagnostic({required this.engine, required this.configured, required this.state, required this.voices});
  factory SpeechDiagnostic.fromJson(JsonMap j) => SpeechDiagnostic(
    engine: j.reqString('engine'),
    configured: j['configured'] as bool,
    state: SpeechDiagnosticState.fromWire(j.reqString('state')),
    voices: j.stringList('voices'),
  );
  final String engine;
  final bool configured;
  final SpeechDiagnosticState state;
  final List<String> voices;
  JsonMap toJson() => {'engine': engine, 'configured': configured, 'state': state.name, 'voices': voices};
}

class BgmClip {
  const BgmClip({
    required this.requestId,
    required this.trackId,
    required this.startFrame,
    required this.endFrame,
    this.title,
  });
  factory BgmClip.fromJson(JsonMap j) => BgmClip(
    requestId: j.reqString('request_id'),
    trackId: j.reqString('track_id'),
    startFrame: j.reqInt('start_frame'),
    endFrame: j.reqInt('end_frame'),
    title: j.optString('title'),
  );
  final String requestId, trackId;
  final int startFrame, endFrame;
  final String? title;
  JsonMap toJson() => {
    'request_id': requestId,
    'track_id': trackId,
    'start_frame': startFrame,
    'end_frame': endFrame,
    if (title != null) 'title': title,
  };
}
