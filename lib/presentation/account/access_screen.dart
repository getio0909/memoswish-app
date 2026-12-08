import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../accessibility/motion_dropdown.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../providers.dart';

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

  Future<void> _revoke(AccessSummary row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: motionStyleOf(context),
      builder: (context) => AlertDialog(
        scrollable: true,
        title: LocalizedText((s) => s.accessConfirm),
        content: LocalizedText((s) => s.accessConfirmHint),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: LocalizedText((s) => s.cancelAction)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: LocalizedText((s) => s.accessRevoke)),
        ],
      ),
    );
    if (confirmed != true || !_valid || _busy) return;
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

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final current = ref.watch(sessionProvider);
    if (!identical(current, widget.session)) {
      _page = null;
      return Scaffold(
        appBar: ReadingLayout.appBar(context, title: s.accessTitle),
        body: Text(s.accessChanged),
      );
    }
    String date(int seconds) =>
        DateFormat.yMd(Localizations.localeOf(context).toLanguageTag())
            .add_Hm()
            .format(DateTime.fromMillisecondsSinceEpoch(seconds * 1000).toLocal());
    return Scaffold(
      appBar: ReadingLayout.appBar(context, title: s.accessTitle),
      body: ScreenList(
        padding: const EdgeInsets.all(16),
        children: [
          Text(s.accessHint),
          MotionDropdown<AccessKind>(
            itemHeight: null,
            value: _kind,
            isExpanded: true,
            items: [
              DropdownMenuItem(value: AccessKind.sessions, child: Text(s.accessSessions)),
              DropdownMenuItem(value: AccessKind.apiTokens, child: Text(s.accessTokens)),
              DropdownMenuItem(value: AccessKind.grants, child: Text(s.accessGrants)),
            ],
            onChanged: _busy
                ? null
                : (kind) {
                    if (kind == null) return;
                    setState(() {
                      _kind = kind;
                      _page = null;
                      _after = null;
                    });
                    _load();
                  },
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_error) Semantics(liveRegion: true, child: Text(s.accessError)),
          OutlinedButton(onPressed: _busy ? null : _load, child: Text(s.accessRefresh)),
          if (_page?.items.isEmpty ?? false) Text(s.accessEmpty),
          for (final row in _page?.items ?? <AccessSummary>[])
            Card(
              key: ValueKey('access-${row.id}'),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(row.label ?? row.id),
                    SelectableText(row.id),
                    Text(switch (row.status) {
                      'active' => s.accessActive,
                      'revoked' => s.accessRevoked,
                      'expired' => s.accessExpired,
                      'inactive' => s.accessInactive,
                      _ => s.accessUnknown,
                    }),
                    if (row.current == true) Text(s.accessCurrent),
                    if (row.tenantId case final tenant?) Text(s.accessTenant(tenant)),
                    if (row.scopes case final scopes?) Text(s.accessScopes(scopes.join(', '))),
                    if (row.scopesLimited == true) Text(s.accessScopesLimited),
                    if (row.authTime case final at?) Text(s.accessAuthTime(date(at))),
                    if (row.expiresAt case final at?) Text(s.accessExpiry(date(at))),
                    OutlinedButton(
                      onPressed: _busy || row.status == 'revoked' ? null : () => _revoke(row),
                      child: LocalizedText((s) => s.accessRevoke),
                    ),
                  ],
                ),
              ),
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
