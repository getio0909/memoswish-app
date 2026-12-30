// 公开 Android 发布只允许已复核来源的原生载荷，构建和预检使用同一规则。
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';

export const androidNativeFile = 'android-native-materials.json';
const sha256 = bytes => createHash('sha256').update(bytes).digest('hex');
const engineRevision = '89c39edfdfae2949f6806e4a315c0c08522238b7';
const frameworkRevision = 'c197ca5199e9ee5661e865596c9c07294dfab51c';

// 路径、常见原生格式与模型标记共同识别载荷，改扩展名不能隐藏 ELF 实现。
export function nativePayload(name, data) {
  return /^lib\//i.test(name) || /\.(?:so(?:\.\d+)*|dylib|dll|exe|elf|a|o|lib|node|wasm|bin|dill|aot|snapshot|tflite|onnx|ort|gguf|ggml|pt|pth|pte|pb|safetensors|task|model|mlmodel|h5|hdf5|weights|engine)$/i.test(name)
    || /(?:^|\/)(?:(?:vm|isolate)_snapshot_(?:data|instr)|kernel_snapshot_program)$/i.test(name)
    || /(?:^|\/)(?:native|engines?|models?|voices?)\//i.test(name)
    || ['7f454c46', '4d5a', '0061736d', 'feedface', 'cefaedfe', 'feedfacf', 'cffaedfe', 'cafebabe', 'bebafeca', '47475546', '67676d6c'].some(magic => data.subarray(0, magic.length / 2).toString('hex') === magic)
    || data.subarray(0, 8).toString() === '!<arch>\n' || data.subarray(4, 8).toString() === 'TFL3';
}

function pubArchive(lock, name, requiredVersion) {
  const entry = lock.split('\n  ' + name + ':\n')[1]?.split(/\n  \S/)[0];
  const version = entry?.match(/^    version: "([^"]+)"$/m)?.[1];
  const sha256 = entry?.match(/^      sha256: "?([a-f0-9]{64})"?$/m)?.[1];
  assert(version && sha256 && /^      url: "https:\/\/pub\.dev"$/m.test(entry) &&
    (!requiredVersion || version === requiredVersion), 'Unreviewed Pub native source: ' + name);
  return {url: `https://pub.dev/api/archives/${name}-${version}.tar.gz`, sha256};
}

export function androidNativeMaterials(apk, {file, sha256: apkHash, commit, appVersion, runId}, load) {
  assert(/^[a-f0-9]{40}$/.test(commit) && /^[1-9]\d*$/.test(runId), 'Missing Android build identity');
  const lock = load('pubspec.lock').toString();
  const sqlite = JSON.parse(load('third_party/sqlite/origin.json'));
  const sqliteC = createHash('sha3-256').update(load('third_party/sqlite/sqlite3.c')).digest('hex');
  assert.equal(sqliteC, sqlite.cSha3_256, 'Unreviewed SQLite source');
  // AndroidX 版本由已锁定的插件引入，插件升级时重新核对其 Gradle 声明。
  const preferences = pubArchive(lock, 'shared_preferences_android', '2.5.4');
  const origins = new Map([
    ['libapp.so', {source_commit: commit, build: 'flutter AOT'}],
    ['libflutter.so', {url: 'https://github.com/flutter/flutter/tree/' + engineRevision + '/engine', engine_revision: engineRevision}],
    ['libdartjni.so', pubArchive(lock, 'jni')],
    ['libflutter_soloud_plugin.so', pubArchive(lock, 'flutter_soloud')],
    ['libdatastore_shared_counter.so', {
      url: 'https://android.googlesource.com/platform/frameworks/support/+/03aea68c431abd3fa436e9f8fa9b9cda12f18334/datastore/datastore-core/src/androidMain/cpp/',
      maven: 'androidx.datastore:datastore-core-android:1.2.1',
      dependency: preferences,
    }],
    // 只打包 arm64 的一份；换版本时重新核对 AAR 的摘要。
    ['libonnxruntime.so', {maven: 'com.microsoft.onnxruntime:onnxruntime-android:1.32.0',
      url: 'https://repo1.maven.org/maven2/com/microsoft/onnxruntime/onnxruntime-android/1.32.0/onnxruntime-android-1.32.0.aar',
      sha256: '8e8dbb412ed4939675a157702f0c1e3621b436a645af7f7244536ac20bfad628'}],
    ['libsqlite3.so', {url: sqlite.amalgamation, sha256: sqlite.amalgamationSha256, c_sha3_256: sqliteC,
      compiler_hook: pubArchive(lock, 'sqlite3', sqlite.hookVersion)}],
  ]);
  // 听写和跟读的模型由 tool/build_practice_models.py 从固定来源生成，内容必须与记录一致。
  const practice = JSON.parse(load('tool/practice-models.json'));
  const libraries = [];
  for (const name of [...apk.names].sort()) {
    const data = apk.get(name);
    if (!nativePayload(name, data)) continue;
    const hash = sha256(data);
    const library = /^lib\/(?:arm64-v8a|armeabi-v7a|x86_64)\/(lib\w+\.so)$/.exec(name)?.[1];
    const elf = data.subarray(0, 4).equals(Buffer.from([0x7f, 0x45, 0x4c, 0x46]));
    let source = elf ? origins.get(library) : undefined;
    // Flutter 资源清单由当前提交生成，StandardMessageCodec 的映射标记为 13。
    if (name === 'assets/flutter_assets/AssetManifest.bin' && data.length >= 2 && data[0] === 13) {
      source = {source_commit: commit, framework_revision: frameworkRevision, build: 'flutter asset manifest'};
    }
    // Gradle 将协程 JAR 内的探针类原样打包，按路径和上游字节摘要核对。
    if (name === 'DebugProbesKt.bin' && hash === '065bd792b8527764f33147188302af5bf9e2a8da40fde0830dc111ad26dae40e') {
      source = {maven: 'org.jetbrains.kotlinx:kotlinx-coroutines-core-jvm:1.11.0', member: name};
    }
    const model = /^assets\/flutter_assets\/assets\/practice\/([\w.-]+)$/.exec(name)?.[1];
    if (model && practice[model]?.sha256 === hash) source = {source_commit: commit, built_from: practice[model].sources};
    assert(source, 'Unaccounted APK native payload: ' + name);
    libraries.push({path: name, sha256: hash, source});
  }
  return {schema: 1, run_id: runId, source_sha: commit, app_version: appVersion,
    apk: {name: file, sha256: apkHash}, libraries};
}

if (process.argv[1] === import.meta.filename) {
  const [, , file, output, commit, appVersion, runId] = process.argv;
  const sdk = JSON.parse(execFileSync('flutter', ['--version', '--machine']));
  assert.equal(sdk.frameworkRevision, frameworkRevision, 'Unreviewed Flutter framework revision');
  assert.equal(sdk.engineRevision, engineRevision, 'Unreviewed Flutter engine revision');
  const apk = path.resolve(file);
  const entries = execFileSync('unzip', ['-Z1', apk], {encoding: 'utf8'}).trimEnd().split('\n');
  assert.equal(new Set(entries).size, entries.length, 'Duplicate APK entry');
  const reader = {
    names: entries.filter(name => !name.endsWith('/')),
    get: name => {
      assert(!/[?*\[\]\\]/.test(name), 'Unsupported APK member name');
      return execFileSync('unzip', ['-p', apk, name], {maxBuffer: 256 * 1024 * 1024});
    },
  };
  const record = androidNativeMaterials(reader, {file: path.basename(file), sha256: sha256(readFileSync(apk)), commit, appVersion, runId}, readFileSync);
  writeFileSync(output, JSON.stringify(record, null, 2) + '\n', {flag: 'wx'});
}
