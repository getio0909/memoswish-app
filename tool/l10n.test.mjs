import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import { checkGenerated, validateCatalogs, validateNoLegacy } from './l10n.mjs';

const zh = JSON.parse(readFileSync(new URL('../lib/presentation/l10n/app_zh.arb', import.meta.url)));
const en = JSON.parse(readFileSync(new URL('../lib/presentation/l10n/app_en.arb', import.meta.url)));
test('paired catalogs include legacy messages and matching ICU metadata', () => validateCatalogs(zh, en));
test('retired legacy imports and calls cannot return', () => {
  validateNoLegacy({ 'screen.dart': 'Text(stringsOf(context).retry)' });
  for (const source of ["import '../../core/strings.dart';", 'S.retry', 'S .describeError(error)']) {
    assert.throws(() => validateNoLegacy({ 'screen.dart': source }), /Legacy localization is retired/);
  }
});
for (const mutation of [
  (catalog) => { delete catalog.flip; },
  (catalog) => { catalog.extra = 'Extra'; },
  (catalog) => { catalog.flip = ''; },
  (catalog) => { delete catalog['@flip']; },
  (catalog) => { catalog['@cachedAt'].placeholders.acquiredAt.type = 'String'; },
  (catalog) => { catalog.inlineImage = 'Missing placeholder'; },
]) {
  test(`reject invalid catalog ${mutation.toString()}`, () => {
    const invalid = structuredClone(en);
    mutation(invalid);
    assert.throws(() => validateCatalogs(zh, invalid));
  });
}
test('generated drift rejects missing, added and stale files', () => {
  const current = { 'app_localizations.dart': 'generated' };
  checkGenerated(current, { ...current });
  assert.throws(() => checkGenerated(current, {}));
  assert.throws(() => checkGenerated(current, { ...current, 'extra.dart': 'extra' }));
  assert.throws(() => checkGenerated(current, { 'app_localizations.dart': 'stale' }));
});

test('ICU escaped braces are literal and placeholder ordering can differ', () => {
  const left = { text: "Use '{literal}' and {first} {second}", '@text': { description: 'Example', placeholders: { first: { type: 'String' }, second: { type: 'String' } } } };
  const right = { text: "{second} {first} '{literal}'", '@text': { description: 'Example', placeholders: { second: { type: 'String' }, first: { type: 'String' } } } };
  validateCatalogs(left, right);
});

test('native display names follow one localized base name for both editions', async () => {
  const { nativeNames } = await import('./l10n.mjs');
  const changed = { ...zh, appName: '可替换名称' };
  const outputs = nativeNames(changed, en);
  assert.match(outputs['android/app/src/community/res/values-zh/product_name.xml'], /可替换名称/);
  assert.match(outputs['android/app/src/commercial/res/values-zh/product_name.xml'], /可替换名称商业参考/);
  assert.match(outputs['ios/Runner/Brand/commercial/zh-Hans.lproj/InfoPlist.strings'], /可替换名称商业参考/);
  assert.match(outputs['macos/Runner/Brand/community/zh-Hans.lproj/InfoPlist.strings'], /可替换名称/);
  assert.match(outputs['android/app/src/commercial/res/values/product_name.xml'], /Memoswish Commercial Reference/);
  const escaped = nativeNames({ ...zh, appName: "A&B<'" }, en);
  assert.match(escaped['android/app/src/community/res/values-zh/product_name.xml'], /A&amp;B&lt;\\'/);
  const drifted = { ...outputs, 'ios/Runner/Brand/community/en.lproj/InfoPlist.strings': 'stale' };
  assert.throws(() => checkGenerated(outputs, drifted), /drift/);
});
