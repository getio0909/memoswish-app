/// 真机测量入口，沿用生产仓储、安全会话、资产校验和 feed 路径。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:memoswish/app.dart';
import 'package:memoswish/core/clock.dart';
import 'package:memoswish/data/storage/secure_session_store.dart';
import 'package:memoswish/presentation/providers.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const run = String.fromEnvironment('PROBE_RUN');
  const commit = String.fromEnvironment('PROBE_COMMIT');
  if (run.isEmpty || commit.length != 40) {
    throw ArgumentError('PROBE_RUN and full PROBE_COMMIT are required');
  }
  final prefs = await SharedPreferences.getInstance();
  final sessions = SecureSessionStore(prefs, PlatformCredentialVault());
  await sessions.initialize();
  final support = await getApplicationSupportDirectory();
  final file = File('${support.path}/audio-probe.jsonl');
  final clock = SystemClock();
  // 不写账号、卡片正文、路径或凭据，只记录样本身份和单调时刻。
  void observe(int token, String stage, int ms) {
    file.writeAsStringSync(
      '${jsonEncode({'run': run, 'commit': commit, 'token': token, 'stage': stage, 'ms': ms})}\n',
      mode: FileMode.append,
    );
  }

  observe(0, 'probe_started', clock.monotonicMs());
  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        sessionStoreProvider.overrideWithValue(sessions),
        assetCacheDirectoryProvider.overrideWithValue(Directory('${support.path}/learntok_assets')),
        clockProvider.overrideWithValue(clock),
        audioTimingObserverProvider.overrideWithValue(observe),
      ],
      child: const _Probe(),
    ),
  );
}

class _Probe extends ConsumerStatefulWidget {
  const _Probe();
  @override
  ConsumerState<_Probe> createState() => _ProbeState();
}

class _ProbeState extends ConsumerState<_Probe> {
  int? _marker;
  @override
  Widget build(BuildContext context) {
    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        const MemoswishApp(),
        Positioned(
          right: 12,
          bottom: 72,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: ElevatedButton(
              // 外部摄像/录音共同捕获点击与标记，报告同步误差。
              onPressed: () {
                final ms = ref.read(clockProvider).monotonicMs();
                ref.read(audioTimingObserverProvider)?.call(0, 'sync_marker', ms);
                setState(() => _marker = ms);
              },
              child: Text(_marker == null ? 'Sync marker' : 'Sync $_marker ms'),
            ),
          ),
        ),
      ],
    );
  }
}
