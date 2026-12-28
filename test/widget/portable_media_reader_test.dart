import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memoswish/domain/entities/card.dart';
import 'package:memoswish/domain/entities/imports.dart';
import 'package:memoswish/presentation/feed/reader_screen.dart';
import 'package:memoswish/presentation/l10n/app_localizations.dart';
import 'package:memoswish/presentation/providers.dart';

import '../support/fakes.dart';

class _PortableAssets extends FakeAssetRepository {
  _PortableAssets(this.paths);
  final Map<String, String> paths;

  @override
  String? cachedPath(String sha256) => paths[sha256];
}

void main() {
  for (final language in ['zh', 'en']) {
    for (final cached in [false, true]) {
      testWidgets('portable image retains author text in $language reader with cached=$cached', (tester) async {
        final pack = PortableDeckPack.fromJson(loadFixture('portable-deck-pack.json'));
        final card = pack.content.cards.single;
        final image = card.back.blocks.whereType<ImageBlock>().single;
        final media = pack.media.singleWhere((entry) => entry.sha256 == image.asset.sha256);
        final directory = Directory.systemTemp.createTempSync('memoswish-portable-reader-');
        addTearDown(() => directory.deleteSync(recursive: true));
        final file = File('${directory.path}/image.png')..writeAsBytesSync(base64Decode(media.dataBase64));
        final assets = _PortableAssets({if (cached) media.sha256: file.path});
        final strings = lookupAppLocalizations(Locale(language));
        final semantics = tester.ensureSemantics();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [assetRepositoryProvider.overrideWithValue(assets)],
            child: MaterialApp(
              locale: Locale(language),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: ReaderScreen(card: card),
            ),
          ),
        );
        expect(find.text(strings.readFullContent), findsOneWidget);
        expect(find.text(strings.plainSource), findsOneWidget);
        await tester.scrollUntilVisible(find.text(image.alt), 180, scrollable: find.byType(Scrollable).first);
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel(image.alt), findsOneWidget);
        final images = find.byType(Image);
        if (cached) {
          expect(images, findsOneWidget);
          final provider = tester.widget<Image>(images).image as FileImage;
          expect(provider.file.path, file.path);
        } else {
          expect(images, findsNothing);
        }
        expect(assets.fetchCounts, isEmpty);
        expect(image.asset.url, isEmpty);
        expect(tester.takeException(), isNull);

        await tester.scrollUntilVisible(find.byType(Switch), -180, scrollable: find.byType(Scrollable).first);
        await tester.ensureVisible(find.byType(Switch));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(Switch));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(find.text(image.alt), 180, scrollable: find.byType(Scrollable).first);
        expect(find.text(image.alt), findsOneWidget);
        expect(find.byType(Image), findsNothing);
        expect(assets.fetchCounts, isEmpty);
        expect(tester.takeException(), isNull);
        semantics.dispose();
      });
    }
  }
}
