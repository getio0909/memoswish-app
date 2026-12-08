import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../../data/cache/asset_disk_cache.dart';
import '../../domain/domain.dart';
import '../community/community_providers.dart';
import '../connect/connect_controller.dart';
import '../privacy/privacy_controller.dart';
import '../providers.dart';

export '../../data/api/memoswish_api.dart' show serverPronunciationCapability;

typedef ServerPronunciationResult = ({AssetRef? asset, AssetRepository? repository, bool offerConsent, bool quiet});
typedef ServerPronunciationLookup = Future<ServerPronunciationResult> Function(String path, bool Function() cancelled);

const _unavailable = (asset: null, repository: null, offerConsent: false, quiet: false);

final serverPronunciationProvider = Provider<ServerPronunciationLookup>((ref) {
  return (path, cancelled) async {
    final session = ref.read(sessionProvider);
    final guest = session == null;
    if (guest) {
      if (!path.startsWith('/v1/community/') || ref.read(publicServerUrlProvider) == null) return _unavailable;
    } else if (session.mode != ConnectionMode.selfHosted || session.isAccountOnly) {
      return _unavailable;
    }

    try {
      final repository = ref.read(guest ? guestAssetRepositoryProvider : assetRepositoryProvider);
      if (repository is! AssetDiskCache) return _unavailable;
      final (identity: configuration, :online) = await repository.serverPronunciationConfiguration();
      if (configuration == null || cancelled() || !ref.mounted) return _unavailable;
      // 在线先确认当前音色配置，离线使用该缓存最近确认的配置。
      final local = await repository.cachedServerPronunciation(path, configuration: configuration);
      if (cancelled() || !ref.mounted) return _unavailable;
      if (local != null) return (asset: local, repository: repository, offerConsent: false, quiet: false);
      if (!online) return _unavailable;

      final generate = !guest && path.startsWith('/v1/community/');
      if (!guest) {
        final consent = ref.listen(privacyControllerProvider, (_, _) {});
        try {
          final view = await ref.read(privacyControllerProvider.future);
          if (!view.granted('external_tts', view.policy.purposeVersions['external_tts'] ?? '')) {
            return (asset: null, repository: null, offerConsent: generate, quiet: false);
          }
        } finally {
          consent.close();
        }
      }

      if (cancelled() || !ref.mounted) return _unavailable;
      final asset = await repository.fetchServerPronunciation(
        path,
        configuration: configuration,
        generate: generate,
        cancelled: cancelled,
      );
      return (asset: asset, repository: repository, offerConsent: false, quiet: false);
    } on ApiException catch (error) {
      final capped = error.code == 'speech_daily_cap' || error.code == 'speech_monthly_cap';
      return (asset: null, repository: null, offerConsent: false, quiet: capped);
    } catch (_) {
      return _unavailable;
    }
  };
});
