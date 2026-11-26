import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../../domain/domain.dart';
import '../providers.dart';
import 'privacy_controller.dart';

// 每次读取私有内容时核对原始截止，不能把 provider 缓存当成当前时间证据。
bool localRecoveryCredentialsValid(Session session, DateTime now) =>
    !session.isExpired(now) && session.accountCredentials?.expired(now) != true;

// 本地缓存与恢复阅读路由共用准入；不旋转凭据、不改变撤销责任或 outbox。
final localRecoverySessionProvider = Provider.autoDispose<Session?>((ref) {
  final session = ref.watch(sessionProvider);
  if (session == null || session.isAccountOnly || session.rotationPending || session.mode == ConnectionMode.demo) {
    return null;
  }
  final policy = ref.watch(publicPrivacyPolicyProvider(session.baseUrl));
  if (!policy.isLoading && policy.error is! NetworkException) return null;

  final clock = ref.watch(clockProvider);
  final now = clock.nowUtc();
  if (!localRecoveryCredentialsValid(session, now)) return null;

  // 直接使用已保存的凭据截止，不添加宽限、轮询预算或本地租约。
  final deadlines = [session.expiresAt, session.accountCredentials?.expiresAt].nonNulls.toList()..sort();
  if (deadlines.isNotEmpty) {
    final expiry = ref.watch(schedulerProvider).schedule(deadlines.first.difference(now), ref.invalidateSelf);
    ref.onDispose(expiry.cancel);
  }
  // 应用恢复时重读墙上时间，避免后台调度延迟或系统改时保留旧准入。
  final lifecycle = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(lifecycle.dispose);
  return session;
});
