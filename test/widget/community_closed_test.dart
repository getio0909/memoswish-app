import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/presentation/community/community_closed.dart';
import 'package:memoswish/presentation/community/community_providers.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/privacy/privacy_controller.dart';
import 'package:memoswish/presentation/providers.dart';

import '../support/fakes.dart';

class _Preference extends CommunityPreference {
  _Preference(this.closed, this.saved);
  final bool closed;
  final List<bool> saved;
  @override
  Future<bool> build() async => closed;
  @override
  Future<void> save(bool value) async => saved.add(value);
}

void main() {
  final saved = <bool>[];
  for (final (reason, account, access, closed, message, action) in [
    ('the server has none', false, StudyAccess.confirmed, false, 'This server has no community.', null),
    (
      'the phone is offline',
      true,
      StudyAccess.offline,
      true,
      'Can’t reach the server. Check your connection and try again.',
      'Retry',
    ),
    (
      'the person turned it off',
      true,
      StudyAccess.confirmed,
      true,
      'You turned the community off in Settings.',
      'Show the community',
    ),
  ]) {
    testWidgets('the closed community page says why when $reason', (tester) async {
      saved.clear();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(MemorySessionStore()),
            communityAccountProvider.overrideWithValue(account),
            studyAccessProvider.overrideWithValue(access),
            communityPreferenceProvider.overrideWith(() => _Preference(closed, saved)),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: CommunityClosed(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(message), findsOneWidget);
      expect(find.byType(OutlinedButton), action == null ? findsNothing : findsOneWidget);
      if (action != null) await tester.tap(find.widgetWithText(OutlinedButton, action));
      await tester.pumpAndSettle();
      expect(saved, action == 'Show the community' ? [false] : isEmpty);
    });
  }
}
