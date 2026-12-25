import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';
import '../layout/screen_list.dart';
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
      return Scaffold(appBar: appBar, body: Text(s.accessChanged));
    }
    final url = '${AccountScope.canonicalServer(session.baseUrl)}/mcp';
    // POSIX 单引号保护地址中可能出现的 shell 元字符。
    final argument = "'${url.replaceAll("'", "'\\''")}'";
    final workspace = session.user!.tenantId;
    Widget copyField(String label, String value) => ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      subtitle: SelectableText(value),
      trailing: IconButton(
        tooltip: s.mcpCopy(label),
        icon: const Icon(Icons.copy_outlined),
        onPressed: () async {
          await Clipboard.setData(ClipboardData(text: value));
          if (context.mounted && identical(ref.read(sessionProvider), session)) {
            ScaffoldMessenger.of(context)
                .showMotionSnackBar(SnackBar(content: Text(s.mcpCopied)), tone: MessageTone.success);
          }
        },
      ),
    );
    return Scaffold(
      appBar: appBar,
      body: ScreenList(
        children: [
          Text(s.mcpClientHelp),
          copyField(s.mcpEndpoint, url),
          copyField(s.mcpClaude, 'claude mcp add --web memoswish $argument'),
          copyField(s.mcpCli, 'codex mcp add memoswish --url $argument\ncodex mcp login memoswish'),
          const Divider(),
          Text(session.serverInfo.features.contains('mcp-oauth-workspace') ? s.mcpConsentHint : s.mcpUnconfirmed),
          copyField(s.mcpWorkspaceId, workspace),
          Text(s.mcpCommunityPublishHelp),
          const Divider(),
          if (session.isOpaque && session.serverInfo.supportsAccessInventory) ...[
            Text(s.mcpGrantHelp),
            OutlinedButton(
              onPressed: () => Navigator.of(context).push(
                motionPageRoute<void>(
                  context,
                  builder: (_) => AccessScreen(session: session, initialKind: AccessKind.grants),
                ),
              ),
              child: Text(s.accessGrants),
            ),
          ] else
            Text(s.mcpNoInventory),
        ],
      ),
    );
  }
}
