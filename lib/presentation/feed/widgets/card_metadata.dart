import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/errors.dart';
import '../../../core/json.dart';
import '../../../domain/domain.dart';
import '../../accessibility/motion.dart';
import '../../community/community_common.dart';
import '../../l10n/localization.dart';
import '../../layout/app_sheet.dart';
import '../../layout/paper.dart';
import '../../layout/reading_layout.dart';
import '../../providers.dart';

// 仅列出社区复制和 Anki 导入实际写入的键。
const _systemCardAttributes = {'community_attribution', 'community_origin', 'anki'};
final _systemExplainEntry = RegExp('(?:^|, |，)(?:${_systemCardAttributes.join('|')})=');

Iterable<MapEntry<String, Object?>> _userAttributes(LearnCard card) =>
    card.attributes.entries.where((entry) => !_systemCardAttributes.contains(entry.key));

Iterable<String> visibleCardAttributes(LearnCard card) =>
    _userAttributes(card).map((entry) => '${entry.key}: ${entry.value}');

// 旧服务端会在解析的一条要点中拼接所有属性。用当前卡片的用户属性重建该行。
String? visibleExplanationPoint(String point, LearnCard card) {
  const en = 'Domain metadata: ';
  const zh = '领域属性：';
  final prefix = point.startsWith(en) ? en : (point.startsWith(zh) ? zh : null);
  if (prefix == null || !_systemExplainEntry.hasMatch(point.substring(prefix.length))) return point;
  final attributes = _userAttributes(card)
      .map((entry) {
        final value = entry.value;
        return '${entry.key}=${value is String ? value : jsonEncode(value)}';
      })
      .join(prefix == en ? ', ' : '，');
  return attributes.isEmpty ? null : '$prefix$attributes';
}

final communityShareLauncherProvider = Provider<Future<bool> Function(Uri)>(
  (ref) =>
      (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);

final _attributionDigest = RegExp(r'^[0-9a-f]{64}$');

typedef _NoticeKey = ({String deckId, String publicDeckId, int version, String digest});

final _verifiedCreditsProvider = NotifierProvider<_VerifiedCredits, Map<_NoticeKey, PublicAttribution>>(
  _VerifiedCredits.new,
);

class _VerifiedCredits extends Notifier<Map<_NoticeKey, PublicAttribution>> {
  @override
  Map<_NoticeKey, PublicAttribution> build() {
    ref.watch(accountScopeProvider);
    return {};
  }

  Future<PublicAttribution?> load(_NoticeKey key) async {
    final requestRef = ref;
    final scope = requestRef.read(accountScopeProvider);
    final result = await requestRef.read(feedRepositoryProvider).exportDeck(key.deckId);
    if (!requestRef.mounted || requestRef.read(accountScopeProvider) != scope) return null;
    if (result is! RepositoryData<DeckPack>) return null;
    final pack = result.value;
    bool matches(CommunityFork? origin) =>
        origin?.publicDeckId == key.publicDeckId && origin?.publicVersion == key.version;
    bool verified(PublicAttribution attribution) =>
        attribution.author.pseudonym.trim().isNotEmpty &&
        sha256.convert(utf8.encode(jsonEncode(attribution.toJson()))).toString() == key.digest;

    PublicAttribution? found;
    final notice = pack.communityNotice;
    if (notice != null && matches(notice.origin) && verified(notice.attribution)) {
      found = notice.attribution;
    } else {
      // 更新后的导出用卡片承载旧版完整署名，仍按该卡的来源和摘要校验。
      for (final card in pack.cards) {
        final raw = card.attributes['community_attribution'];
        if (raw is! JsonMap || !matches(cardCommunityOrigin(card))) continue;
        try {
          final attribution = PublicAttribution.fromJson(raw);
          if (verified(attribution)) {
            found = attribution;
            break;
          }
        } on ProtocolException {
          continue;
        }
      }
    }
    if (found == null) return null;

    // 仅缓存当前账户下已验证的署名，按写入顺序淘汰旧项。
    final next = Map<_NoticeKey, PublicAttribution>.of(state)..remove(key);
    next[key] = found;
    if (next.length > 64) next.remove(next.keys.first);
    state = next;
    return found;
  }
}

class CardCommunityCredit extends ConsumerWidget {
  const CardCommunityCredit({
    super.key,
    required this.card,
    this.onOpened,
    this.sectionHeading,
    this.compact = false,
    this.rule,
  });
  final LearnCard card;
  final String? sectionHeading;
  final bool compact;

  /// 写在卡片的一行里，占满整张卡片的宽度；蓝线画在这一行的上面或下面。
  final VerticalDirection? rule;
  final VoidCallback Function()? onOpened;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final raw = card.attributes['community_attribution'];
    final origin = cardCommunityOrigin(card);
    if (origin == null) return const SizedBox.shrink();
    final PublicAttribution? inline;
    try {
      inline = raw is JsonMap ? PublicAttribution.fromJson(raw) : null;
    } on ProtocolException {
      return const SizedBox.shrink();
    }
    final digest = raw is String && _attributionDigest.hasMatch(raw) ? raw : null;
    if (inline == null && digest == null || inline?.author.pseudonym.trim().isEmpty == true) {
      return const SizedBox.shrink();
    }

    final key = digest == null
        ? null
        : (deckId: card.deckId, publicDeckId: origin.publicDeckId, version: origin.publicVersion, digest: digest);
    final cached = key == null ? null : ref.watch(_verifiedCreditsProvider.select((credits) => credits[key]));
    final attribution = inline ?? cached;
    Future<void> open() async {
      final session = ref.read(sessionProvider);
      final scope = ref.read(accountScopeProvider);
      final online = session != null && !session.isAccountOnly && session.mode != ConnectionMode.demo;
      final load = attribution == null && key != null && online
          ? ref.read(_verifiedCreditsProvider.notifier).load(key)
          : null;
      final release = onOpened?.call();
      try {
        await showModalBottomSheet<void>(
          context: context,
          sheetAnimationStyle: motionStyleOf(context),
          useSafeArea: true,
          isScrollControlled: true,
          showDragHandle: false,
          builder: (context) => Consumer(
            builder: (context, ref, _) {
              if (ref.watch(accountScopeProvider) != scope) return const SizedBox.shrink();
              return _CreditSheet(
                origin: origin,
                knownAttribution: attribution,
                load: load,
                currentBaseUrl: online ? session.baseUrl : null,
              );
            },
          ),
        );
      } finally {
        release?.call();
      }
    }

    final s = stringsOf(context);
    final byline = attribution == null ? null : _byline(context, attribution, origin.publicVersion);
    if (compact) {
      return IconButton(
        style: ReadingLayout.buttonStyle,
        tooltip: byline == null ? s.communityAttribution : s.catalogDeckAction(s.communityAttribution, byline),
        icon: const Icon(Icons.info_outline),
        onPressed: open,
      );
    }
    final button = TextButton(
      style: TextButton.styleFrom(
        alignment: AlignmentDirectional.centerStart,
        padding: EdgeInsets.zero,
        minimumSize: const Size(48, 48),
        foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
        textStyle: Theme.of(context).textTheme.bodySmall,
      ),
      onPressed: open,
      child: Text(
        byline ?? s.communityCreditButton,
        style: ReadingLayout.metadata,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
    if (rule case final rule?) {
      final line = Paper.rule(context);
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          border: rule == VerticalDirection.up ? Border(top: line) : Border(bottom: line),
        ),
        alignment: AlignmentDirectional.centerStart,
        child: button,
      );
    }
    if (sectionHeading == null) return button;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: ReadingLayout.sectionGap),
        Semantics(header: true, child: Text(sectionHeading!)),
        const SizedBox(height: ReadingLayout.gap),
        button,
      ],
    );
  }
}

String _byline(BuildContext context, PublicAttribution attribution, int version) =>
    '${attribution.author.pseudonym} · ${communityLicenseLabel(attribution.license)}'
    ' · ${stringsOf(context).communityVersion(version)}';

class _CreditSheet extends ConsumerStatefulWidget {
  const _CreditSheet({
    required this.origin,
    required this.knownAttribution,
    required this.load,
    required this.currentBaseUrl,
  });
  final CommunityFork origin;
  final PublicAttribution? knownAttribution;
  final Future<PublicAttribution?>? load;
  final String? currentBaseUrl;

  @override
  ConsumerState<_CreditSheet> createState() => _CreditSheetState();
}

class _CreditSheetState extends ConsumerState<_CreditSheet> {
  bool _linkFailed = false;

  Uri? _shareLink(PublicAttribution? attribution) {
    final raw = attribution?.sourceUrl;
    final currentBaseUrl = widget.currentBaseUrl;
    if (currentBaseUrl == null || raw == null) return null;
    final source = Uri.tryParse(raw);
    if (source == null ||
        source.scheme != 'https' ||
        source.userInfo.isNotEmpty ||
        source.hasQuery ||
        source.hasFragment) {
      return null;
    }
    final path = source.pathSegments;
    if (path.length < 2 || path[path.length - 2] != 'c' || path.last != widget.origin.publicDeckId) return null;
    try {
      // 从来源地址提取实例前缀，并核对当前实例（含挂载路径）。
      final base = source.replace(pathSegments: path.take(path.length - 2));
      return AccountScope.canonicalServer(base.toString()) == AccountScope.canonicalServer(currentBaseUrl)
          ? source
          : null;
    } on FormatException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final titleStyle = Theme.of(context).textTheme.titleSmall;
    return SafeArea(
      top: false,
      child: FutureBuilder(
        future: widget.load,
        builder: (context, snapshot) {
          final attribution = widget.knownAttribution ?? snapshot.data;
          final link = _shareLink(attribution);
          return ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: [
              SheetHeader(title: s.communityAttribution, inset: 20),
              if (snapshot.connectionState == ConnectionState.waiting)
                LinearProgressIndicator(semanticsLabel: s.communityAttribution)
              else if (attribution == null)
                Text(s.communityAttributionUnavailable)
              else ...[
                Text(_byline(context, attribution, widget.origin.publicVersion)),
                for (final (title, value) in [
                  (s.communityCredits, attribution.credits),
                  (s.communitySourceList, attribution.sources.join('\n')),
                  (s.communityRightsStatement, attribution.rightsStatement),
                  (s.communityChanges, attribution.modificationNote),
                ]) ...[
                  const SizedBox(height: 16),
                  Semantics(header: true, child: Text(title, style: titleStyle)),
                  SelectableText(value),
                ],
              ],
              if (link != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () async {
                      var opened = false;
                      try {
                        opened = await ref.read(communityShareLauncherProvider)(link);
                      } catch (_) {}
                      if (mounted) setState(() => _linkFailed = !opened);
                    },
                    icon: const Icon(Icons.open_in_new),
                    label: Text(s.communityOpenShare),
                  ),
                ),
              if (_linkFailed) Semantics(liveRegion: true, child: Text(s.communityShareOpenFailed)),
            ],
          );
        },
      ),
    );
  }
}
