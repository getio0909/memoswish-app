import 'package:flutter/material.dart';

/// 用名字首字代替头像，不加载外部图片。
class NameAvatar extends StatelessWidget {
  const NameAvatar({super.key, required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final initial = name.trim().characters.firstOrNull;
    return ExcludeSemantics(
      child: Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: scheme.primaryContainer, shape: BoxShape.circle),
        child: initial == null
            ? Icon(Icons.person, color: scheme.onPrimaryContainer)
            : Text(
                initial.toUpperCase(),
                textScaler: TextScaler.noScaling,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(color: scheme.onPrimaryContainer),
              ),
      ),
    );
  }
}
