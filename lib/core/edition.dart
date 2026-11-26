/// 宿主提供的纯 Dart 发行身份，与服务器、租户和账户身份分开。
class EditionConfiguration {
  const EditionConfiguration({
    required this.name,
    required this.applicationId,
    required this.callbackScheme,
    required this.namespace,
    this.officialCloud = false,
  });

  static const community = EditionConfiguration(
    name: 'community',
    applicationId: 'com.memoswish.app',
    callbackScheme: 'com.memoswish.app',
    namespace: '',
  );
  static const commercial = EditionConfiguration(
    name: 'commercial',
    officialCloud: true,
    applicationId: 'com.memoswish.app.commercial',
    callbackScheme: 'com.memoswish.app.commercial',
    namespace: 'commercial',
  );

  final bool officialCloud;
  final String name;
  final String applicationId;
  final String callbackScheme;
  // 空命名空间保留社区升级的既有键、目录和安全存储服务。
  final String namespace;

  String get preferencePrefix => namespace.isEmpty ? '' : 'edition.$namespace.';
  String get returnUri => '$callbackScheme:/auth/callback';
  String get assetDirectoryName => namespace.isEmpty ? 'learntok_assets' : 'learntok_assets_$namespace';
  String get exportPrefix => namespace.isEmpty ? 'learntok-account-export' : 'learntok-$namespace-account-export';
  String get credentialKey => '${preferencePrefix}ltk.secure_session.v1';

  void validate() {
    final identifier = RegExp(r'^[a-z][a-z0-9_.-]*$');
    final scheme = RegExp(r'^[a-z][a-z0-9+.-]*$');
    if (!identifier.hasMatch(name) ||
        !identifier.hasMatch(applicationId) ||
        !scheme.hasMatch(callbackScheme) ||
        (namespace.isNotEmpty && !RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(namespace))) {
      throw StateError('Invalid edition configuration');
    }
    if (namespace.isNotEmpty &&
        (name == community.name ||
            applicationId == community.applicationId ||
            callbackScheme == community.callbackScheme)) {
      throw StateError('Edition must have an isolated identity');
    }
    if (namespace.isEmpty &&
        (name != community.name ||
            applicationId != community.applicationId ||
            callbackScheme != community.callbackScheme)) {
      throw StateError('Legacy storage is reserved for community');
    }
  }
}
