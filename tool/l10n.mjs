import { existsSync, mkdtempSync, readFileSync, readdirSync, rmSync, mkdirSync, copyFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';

const canonical = (value) => value && typeof value === 'object'
  ? Object.fromEntries(Object.keys(value).sort().map((key) => [key, canonical(value[key])])) : value;
const placeholderNames = (message) => [...new Set([...message.replace(/'(?:''|[^'])*'/g, '').matchAll(/\{(\w+)(?:\}|,)/g)].map((match) => match[1]))].sort();

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
export function validateNoLegacy(sources) {
  for (const [file, source] of Object.entries(sources)) {
    if (/\bS\s*\.|(?:import|export)\s+['"][^'"]*strings\.dart['"]/.test(source)) {
      throw Error(`Legacy localization is retired: ${file}. Use ARB catalogs.`);
    }
  }
}

function dartSources(directory) {
  return Object.assign({}, ...readdirSync(directory, { withFileTypes: true }).map((entry) => {
    const file = join(directory, entry.name);
    return entry.isDirectory() ? dartSources(file) : file.endsWith('.dart') ? { [file]: readFileSync(file, 'utf8') } : {};
  }));
}
export function validateCatalogs(zh, en) {
  const keys = (catalog) => Object.keys(catalog).filter((key) => !key.startsWith('@')).sort();
  if (JSON.stringify(keys(zh)) !== JSON.stringify(keys(en))) throw Error('Catalog key mismatch');
  for (const key of keys(zh)) {
    for (const catalog of [zh, en]) {
      if (typeof catalog[key] !== 'string' || !catalog[key].trim()) throw Error(`Empty translation: ${key}`);
      if (!catalog[`@${key}`]?.description) throw Error(`Missing metadata: ${key}`);
      const placeholders = Object.keys(catalog[`@${key}`].placeholders ?? {}).sort();
      const used = placeholderNames(catalog[key]);
      if (JSON.stringify(placeholders) !== JSON.stringify(used)) throw Error(`Placeholder usage mismatch: ${key}`);
    }
    if (JSON.stringify(canonical(zh[`@${key}`].placeholders ?? {})) !== JSON.stringify(canonical(en[`@${key}`].placeholders ?? {}))) {
      throw Error(`Placeholder metadata mismatch: ${key}`);
    }
  }
}

export function checkGenerated(expected, actual) {
  if (JSON.stringify(Object.keys(expected).sort()) !== JSON.stringify(Object.keys(actual).sort())) {
    throw Error('Generated localization file set drift');
  }
  for (const key of Object.keys(expected)) {
    if (expected[key] !== actual[key]) throw Error(`Generated localization drift: ${key}. Run node tool/l10n.mjs --generate.`);
  }
}

// 名称数据独立于两端实现，ARB 与原生显示资源只接受生成结果。
export function brandCatalog(catalog, names, englishName) {
  return { ...catalog, appName: names.product, brand: englishName, commercialAppName: names.commercial };
}
export function nativeNames(zh, en) {
  const outputs = {};
  for (const [locale, catalog] of [['en', en], ['zh', zh]]) {
    for (const edition of ['community', 'commercial']) {
      const name = edition === 'community' ? catalog.appName : catalog.commercialAppName.replace('{name}', catalog.appName);
      const qualifier = locale === 'zh' ? '-zh' : '';
      const xml = name.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll("'", "\\'");
      outputs[`android/app/src/${edition}/res/values${qualifier}/product_name.xml`] =
        `<resources><string name="app_name">${xml}</string></resources>\n`;
      const appleLocale = locale === 'zh' ? 'zh-Hans' : 'en';
      const permission = locale === 'zh' ? '选择仅保存在此设备上的学习背景图片。' : 'Choose a learning background saved only on this device.';
      const localNetwork = locale === 'zh' ? `连接局域网内的自托管 ${name} 服务器` : `Connect to a self-hosted ${name} server on your local network.`;
      outputs[`ios/Runner/Brand/${edition}/${appleLocale}.lproj/InfoPlist.strings`] =
        `"CFBundleDisplayName" = ${JSON.stringify(name)};\n"NSPhotoLibraryUsageDescription" = ${JSON.stringify(permission)};\n"NSLocalNetworkUsageDescription" = ${JSON.stringify(localNetwork)};\n`;
      if (edition === 'community') {
        outputs[`macos/Runner/Brand/community/${appleLocale}.lproj/InfoPlist.strings`] =
          `"CFBundleDisplayName" = ${JSON.stringify(name)};\n"CFBundleName" = ${JSON.stringify(name)};\n`;
      }
    }
  }
  const desktopName = JSON.stringify(en.appName);
  outputs['linux/runner/brand_name.h'] = `#pragma once\n#define MEMOSWISH_PRODUCT_NAME ${desktopName}\n`;
  outputs['windows/runner/brand_name.h'] = `#pragma once\n#define MEMOSWISH_PRODUCT_NAME ${desktopName}\n#define MEMOSWISH_PRODUCT_NAME_W L${desktopName}\n`;
  outputs['ios/Runner/Brand/Names.xcconfig'] =
    `MEMOSWISH_COMMUNITY_DISPLAY_NAME = ${en.appName}\nMEMOSWISH_COMMERCIAL_DISPLAY_NAME = ${en.commercialAppName.replace('{name}', en.appName)}\n`;
  return outputs;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const catalogDir = join(root, 'lib/presentation/l10n');
  const generate = process.argv.includes('--generate');
  const names = JSON.parse(readFileSync(join(root, 'brand/names.json')));
  for (const locale of ['zh', 'en']) {
    const file = join(catalogDir, `app_${locale}.arb`);
    const catalog = JSON.parse(readFileSync(file));
    const expected = brandCatalog(catalog, names[locale], names.en.product);
    if (generate) writeFileSync(file, JSON.stringify(expected, null, 2) + '\n');
    else if (catalog.appName !== expected.appName || catalog.brand !== expected.brand || catalog.commercialAppName !== expected.commercialAppName) {
      throw Error(`Brand catalog drift: ${locale}. Run node tool/l10n.mjs --generate.`);
    }
  }
  validateCatalogs(...['zh', 'en'].map((locale) => JSON.parse(readFileSync(join(catalogDir, `app_${locale}.arb`)))));
  if (existsSync(join(root, 'lib/core/strings.dart'))) throw Error('Legacy S must remain removed. Use ARB catalogs.');
  validateNoLegacy(dartSources(join(root, 'lib')));
  for (const [file, content] of Object.entries(nativeNames(...['zh', 'en'].map(locale =>
    JSON.parse(readFileSync(join(catalogDir, `app_${locale}.arb`))))))) {
    const target = join(root, file);
    if (generate) {
      mkdirSync(dirname(target), { recursive: true });
      writeFileSync(target, content);
    } else if (!existsSync(target) || readFileSync(target, 'utf8') !== content) {
      throw Error(`Native localization drift: ${file}. Run node tool/l10n.mjs --generate.`);
    }
  }
  const temp = mkdtempSync(join(tmpdir(), 'memoswish-l10n-'));
  try {
    const project = generate ? root : temp;
    if (!generate) {
      const inputs = ['pubspec.yaml', 'analysis_options.yaml', 'l10n.yaml', ...readdirSync(catalogDir).filter((name) => name.endsWith('.arb')).map((name) => `lib/presentation/l10n/${name}`)];
      for (const input of inputs) {
        mkdirSync(dirname(join(temp, input)), { recursive: true });
        copyFileSync(join(root, input), join(temp, input));
      }
    }
    const result = spawnSync(process.env.FLUTTER ?? 'flutter', ['gen-l10n'], { cwd: project, encoding: 'utf8' });
    if (result.error) throw result.error;
    if (result.status !== 0) throw Error(result.stdout + result.stderr);
    const dart = join(dirname(process.env.FLUTTER ?? 'flutter'), 'dart');
    const formatted = spawnSync(dart, ['format', '--page-width', '120', join(project, 'lib/presentation/l10n')], { encoding: 'utf8' });
    if (formatted.error) throw formatted.error;
    if (formatted.status !== 0) throw Error(formatted.stdout + formatted.stderr);
    if (!generate) {
      const files = (directory) => Object.fromEntries(readdirSync(directory).filter((name) => /^app_localizations.*\.dart$/.test(name)).map((name) => [name, readFileSync(join(directory, name), 'utf8')]));
      checkGenerated(files(join(temp, 'lib/presentation/l10n')), files(catalogDir));
    }
    console.log(generate ? 'PASS localization generation' : 'PASS localization catalogs, legacy retirement and generated drift');
  } finally {
    rmSync(temp, { recursive: true, force: true });
  }
}
