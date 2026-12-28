import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../l10n/localization.dart';
import '../layout/confirm.dart';
import '../layout/notice.dart';
import '../layout/plain_chips.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../layout/section_card.dart';
import '../layout/setting_row.dart';
import '../providers.dart';

/// 登录过的设备，或已授权的应用与密钥。
/// 页面绑定打开时的会话，切换后清空私有摘要并拒绝旧操作。
class AccessScreen extends ConsumerStatefulWidget {
  const AccessScreen({super.key, required this.session, this.initialKind = AccessKind.sessions});
  final AccessKind initialKind;
  final Session session;
  @override
  ConsumerState<AccessScreen> createState() => _AccessScreenState();
}

class _AccessScreenState extends ConsumerState<AccessScreen> {
  late AccessKind _kind;
  AccessPage? _page;
  bool _busy = false;
  bool _error = false;
  String? _after;

  bool get _valid => mounted && identical(ref.read(sessionProvider), widget.session);
  @override
  void initState() {
    super.initState();
    _kind = widget.initialKind;
    Future.microtask(_load);
  }

  Future<void> _load({String? after}) async {
    if (!_valid || _busy) {
      return;
    }
    setState(() {
      _busy = true;
      _error = false;
    });
    try {
      final page = await ref.read(sessionProvider.notifier).accessPage(widget.session, _kind, after: after);
      if (_valid) {
        setState(() {
          _page = page;
          _after = after;
        });
      }
    } catch (_) {
      if (_valid) setState(() => _error = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool get _devices => widget.initialKind == AccessKind.sessions;

  Future<void> _revoke(AccessSummary row) async {
    final confirmed = await confirmAction(
      context,
      title: (s) => _devices ? s.accessSignOutTitle : s.accessConfirm,
      message: (s) => row.current == true
          ? s.accessCurrentHint
          : _devices
          ? s.accessSignOutHint
          : s.accessConfirmHint,
      action: (s) => _devices ? s.accessSignOut : s.accessRevoke,
      danger: false,
    );
    if (!confirmed || !_valid || _busy) return;
    setState(() {
      _busy = true;
      _error = false;
    });
    try {
      await ref.read(sessionProvider.notifier).revokeAccess(widget.session, _kind, row);
      if (_valid) {
        final page = await ref.read(sessionProvider.notifier).accessPage(widget.session, _kind, after: _after);
        if (_valid) setState(() => _page = page);
      }
    } catch (_) {
      if (_valid) setState(() => _error = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _show(AccessKind kind) {
    if (_busy || kind == _kind) return;
    setState(() {
      _kind = kind;
      _page = null;
      _after = null;
    });
    _load();
  }

  Widget _row(BuildContext context, AccessSummary row) {
    final s = stringsOf(context);
    String date(int seconds) =>
        localizedDateTime(context, DateTime.fromMillisecondsSinceEpoch(seconds * 1000).toLocal());
    final active = row.status == 'active';
    return SettingRow(
      key: ValueKey('access-${row.id}'),
      // 设备登录记录里的 label 是登录方式，不是设备名。
      title: _devices ? (row.current == true ? s.accessCurrent : s.accessDevice) : row.label ?? s.accessApp,
      hint: [
        if (!_devices || row.status != 'active')
          switch (row.status) {
            'active' => s.accessActive,
            'revoked' => s.accessRevoked,
            'expired' => s.accessExpired,
            'inactive' => s.accessInactive,
            _ => s.accessUnknown,
          },
        if (row.authTime case final at?) s.accessAuthTime(date(at)),
        if (row.scopes case final scopes? when scopes.isNotEmpty)
          s.accessScopes(
            {for (final scope in scopes) s.accessScope(scope.replaceAll(RegExp('[^a-z]'), '_'))}.join(s.listSeparator),
          ),
        if (row.scopesLimited == true) s.accessScopesLimited,
        if (row.expiresAt case final at? when active && !_devices) s.accessExpiry(date(at)),
      ].join('\n'),
      action: row.status == 'revoked'
          ? null
          : OutlinedButton(
              style: ReadingLayout.compactButtonStyle,
              onPressed: _busy ? null : () => _revoke(row),
              child: Text(_devices ? s.accessSignOut : s.accessRevoke),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final title = _devices ? s.accessDevicesTitle : s.accessAppsTitle;
    final current = ref.watch(sessionProvider);
    if (!identical(current, widget.session)) {
      _page = null;
      return Scaffold(
        appBar: ReadingLayout.appBar(context, title: title),
        body: ScreenList(children: [Notice(message: s.accessChanged)]),
      );
    }
    final items = _page?.items ?? const <AccessSummary>[];
    return Scaffold(
      appBar: ReadingLayout.appBar(
        context,
        title: title,
        actions: [
          IconButton(tooltip: s.accessRefresh, onPressed: _busy ? null : _load, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: ScreenList(
        spacing: ReadingLayout.sectionGap,
        children: [
          Text(_devices ? s.accessHint : s.accessAppsIntro),
          if (!_devices)
            PlainChips(
              child: Wrap(
                spacing: ReadingLayout.gap,
                runSpacing: 4,
                children: [
                  for (final (kind, label) in [
                    (AccessKind.grants, s.accessGrants),
                    (AccessKind.apiTokens, s.accessTokens),
                  ])
                    ChoiceChip(
                      label: PlainChips.label(context, label, selected: _kind == kind),
                      selected: _kind == kind,
                      onSelected: (_) => _show(kind),
                    ),
                ],
              ),
            ),
          if (_busy) const LinearProgressIndicator(),
          if (_error)
            Notice(message: s.accessError, tone: NoticeTone.error, action: s.retry, onAction: _busy ? null : _load),
          if (_page != null)
            SectionCard.rows(
              children: [
                if (items.isEmpty) SettingRow(title: s.accessEmpty, enabled: false),
                for (final row in items) _row(context, row),
              ],
            ),
          if (_page?.nextCursor case final next?)
            OutlinedButton(
              onPressed: _busy ? null : () => _load(after: next),
              child: Text(s.accessNext),
            ),
        ],
      ),
    );
  }
}
