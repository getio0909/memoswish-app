import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../l10n/localization.dart';
import '../layout/notice.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
import '../layout/section_card.dart';
import '../layout/setting_row.dart';
import '../providers.dart';
import 'access_screen.dart';

class McpHelpScreen extends ConsumerWidget {
  const McpHelpScreen({super.key, required this.session});
  final Session session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = stringsOf(context);
    final appBar = ReadingLayout.appBar(context, title: s.mcpHelpTitle);
    if (!identical(ref.watch(sessionProvider), session)) {
      return Scaffold(
        appBar: appBar,
        body: ScreenList(children: [Notice(message: s.accessChanged)]),
      );
    }
    final url = '${AccountScope.canonicalServer(session.baseUrl)}/mcp';
    // POSIX 单引号保护地址中可能出现的 shell 元字符。
    final argument = "'${url.replaceAll("'", "'\\''")}'";
    final workspace = session.user!.tenantId;
    Widget copyField(String label, String value) => RowLine(
      child: ListTile(
        contentPadding: const EdgeInsetsDirectional.only(start: 16, end: 4),
        title: Text(label),
        subtitle: SelectableText(value, style: const TextStyle(fontFamily: 'monospace', fontSize: 13)),
        trailing: IconButton(
          tooltip: s.mcpCopy(label),
          icon: const Icon(Icons.copy_outlined, size: 20),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: value));
            if (context.mounted && identical(ref.read(sessionProvider), session)) {
              ScaffoldMessenger.of(context)
                  .showMotionSnackBar(SnackBar(content: Text(s.mcpCopied)), tone: MessageTone.success);
            }
          },
        ),
      ),
    );
    return Scaffold(
      appBar: appBar,
      body: ScreenList(
        spacing: ReadingLayout.sectionGap,
        children: [
          Text(s.mcpIntro),
          SectionCard.rows(
            title: s.mcpStepConnect,
            footnote: s.mcpClientHelp,
            children: [
              copyField(s.mcpEndpoint, url),
              copyField(s.mcpClaude, 'claude mcp add --web memoswish $argument'),
              copyField(s.mcpCli, 'codex mcp add memoswish --url $argument\ncodex mcp login memoswish'),
            ],
          ),
          SectionCard.rows(
            title: s.mcpStepSignIn,
            footnote: session.serverInfo.features.contains('mcp-oauth-workspace') ? s.mcpConsentHint : s.mcpUnconfirmed,
            children: [copyField(s.mcpWorkspaceId, workspace)],
          ),
          SectionCard.rows(
            title: s.mcpStepManage,
            footnote: s.mcpCommunityPublishHelp,
            children: [
              if (session.isOpaque && session.serverInfo.supportsAccessInventory)
                SettingRow(
                  icon: Icons.key_outlined,
                  title: s.accessAppsTitle,
                  hint: s.mcpGrantHelp,
                  onTap: () => openPage(context, AccessScreen(session: session, initialKind: AccessKind.grants)),
                )
              else
                SettingRow(title: s.mcpNoInventory, enabled: false),
            ],
          ),
        ],
      ),
    );
  }
}
