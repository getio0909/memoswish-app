import 'dart:io';

String get testDaemonPath {
  final path = Platform.environment['MEMOSWISH_E2E_BINARY'];
  if (path == null || path.trim().isEmpty || !File(path).existsSync()) {
    throw StateError('Integration prerequisite missing: set MEMOSWISH_E2E_BINARY to the built memoswishd binary');
  }
  return File(path).absolute.path;
}
