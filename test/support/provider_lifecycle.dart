import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:memoswish/presentation/providers.dart';

/// 释放 provider 后等待其异步资源排空，再允许测试删除临时目录。
Future<void> disposeSessionContainer(ProviderContainer container) async {
  // onDispose 只发起异步关闭，必须在注销回调前捕获完整的排空屏障。
  final draining = container.read(sessionResourcesProvider).retire();
  container.dispose();
  await draining;
}
