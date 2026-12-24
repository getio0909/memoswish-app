import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/ai/byo_ai_client.dart';
import '../../data/ai/byo_ai_service.dart';
import '../../data/storage/secure_session_store.dart';
import '../../domain/domain.dart';
import '../privacy/privacy_controller.dart';
import '../providers.dart';

final byoAiServiceProvider = Provider<ByoAiService>(
  (ref) => ByoAiService(
    PlatformCredentialVault(key: 'ltk.byo_ai.provider.v1', androidNamespace: 'MemoswishByoAi'),
    ref.watch(sharedPreferencesProvider),
    ref.watch(clockProvider),
    const ByoAiClient(sendByoAiRequest),
  ),
);

final byoAiSettingsProvider = FutureProvider<ByoAiSettings>(
  (ref) => ref.watch(byoAiServiceProvider).settings(),
  retry: (_, _) => null,
);

/// 查同意记录时仅使用当前会话。服务端仍会在每次外发前核验同意和预算。
final serverAiConsentProvider = FutureProvider.autoDispose<bool>((ref) async {
  final session = ref.watch(sessionProvider);
  if (session == null || session.mode == ConnectionMode.demo || !supportsPrivacy(session.serverInfo)) return false;
  final loading = ref.keepAlive();
  try {
    final privacy = await ref.watch(privacyControllerProvider.future);
    final version = privacy.policy.purposeVersions['external_ai'];
    return ref.mounted &&
        identical(session, ref.read(sessionProvider)) &&
        version != null &&
        privacy.granted('external_ai', version);
  } on Object {
    return false;
  } finally {
    loading.close();
  }
}, retry: (_, _) => null);

/// 服务端能否代做例句和句子检查：协议支持，且本人已同意外部 AI 用途。
final serverStudyTasksProvider = Provider.autoDispose<bool>((ref) {
  final supported = ref.watch(sessionProvider.select((session) => session?.serverInfo.supportsStudyInsights == true));
  return supported && ref.watch(serverAiConsentProvider).asData?.value == true;
});
