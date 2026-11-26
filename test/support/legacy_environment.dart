/// 运行时测试工具在创建夹具或连接服务前拒绝旧环境名称。
void rejectLegacyEnvironment(Map<String, String> environment) {
  for (final key in environment.keys) {
    if (!key.startsWith('LEARNTOK_')) continue;
    final suffix = key.substring('LEARNTOK_'.length);
    if (RegExp(r'^[A-Z0-9_]+$').hasMatch(suffix)) {
      throw StateError('Legacy environment variable LEARNTOK_$suffix is unsupported. Use MEMOSWISH_$suffix.');
    }
    throw StateError('Legacy LEARNTOK_* environment variables are unsupported. Use MEMOSWISH_* replacements.');
  }
}
