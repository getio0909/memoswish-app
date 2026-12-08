import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/domain.dart';
import 'package:memoswish/presentation/account/access_screen.dart';
import 'package:memoswish/presentation/account/account_screen.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/providers.dart';

import '../support/fakes.dart';
import '../support/session_fakes.dart';

void main() {
  for (final lang in ['en', 'zh']) {
    testWidgets('account MCP help copies scoped setup and handles grant support ($lang)', (tester) async {
      final clock = FakeClock();
      final source = opaque(clock, workspace: true);
      final ready = lang == 'en';
      final base = ready ? 'https://example.com/team/learn/' : 'https://example.com/';
      final url = ready ? 'https://example.com/team/learn/mcp' : 'https://example.com/mcp';
      final session = Session(
        mode: ConnectionMode.selfHosted,
        baseUrl: base,
        accountCredentials: source.accountCredentials,
        workspaceCredentials: source.workspaceCredentials,
        serverInfo: ServerInfo.fromJson({
          ...source.serverInfo.toJson(),
          'features': [if (ready) 'mcp-oauth-workspace'],
          'protocol_version': ready ? '2.22.0' : '2.18.0',
        }),
      );
      final container = ProviderContainer(
        overrides: [
          clockProvider.overrideWithValue(clock),
          sessionStoreProvider.overrideWithValue(MemorySessionStore(session: session)),
          apiFactoryProvider.overrideWithValue(
            (url, {accessToken, mode = ConnectionMode.selfHosted}) =>
                SessionApi(SessionNetwork(), baseUrl: url, accessToken: accessToken, mode: mode),
          ),
        ],
      );
      addTearDown(container.dispose);
      String? copied;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map<Object?, Object?>)['text'] as String;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
      final locale = Locale(lang);
      final s = lookupAppLocalizations(locale);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const AccountScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(s.mcpHelpTitle));
      await tester.pumpAndSettle();
      expect(find.text(ready ? s.mcpConsentHint : s.mcpUnconfirmed), findsOneWidget);
      expect(find.text(s.mcpCommunityPublishHelp), findsOneWidget);
      for (final item in [
        (s.mcpEndpoint, url),
        (s.mcpWorkspaceId, 'one'),
        (s.mcpCli, "codex mcp add memoswish --url '$url'\ncodex mcp login memoswish"),
        (s.mcpClaude, "claude mcp add --web memoswish '$url'"),
      ]) {
        final button = find.byTooltip(s.mcpCopy(item.$1));
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pump();
        expect(copied, item.$2);
      }
      if (ready) {
        await tester.ensureVisible(find.text(s.accessGrants));
        await tester.tap(find.text(s.accessGrants));
        await tester.pumpAndSettle();
        expect(
          tester.widget<DropdownButton<AccessKind>>(find.byType(DropdownButton<AccessKind>)).value,
          AccessKind.grants,
        );
        expect(find.byType(AccessScreen), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
      } else {
        expect(find.text(s.mcpNoInventory), findsOneWidget);
        expect(find.text(s.accessGrants), findsNothing);
      }
      await container.read(sessionProvider.notifier).connect(opaque(clock, account: 'changed'));
      await tester.pumpAndSettle();
      expect(find.text(s.accessChanged), findsOneWidget);
      expect(find.text(url), findsNothing);
    });
  }
}
