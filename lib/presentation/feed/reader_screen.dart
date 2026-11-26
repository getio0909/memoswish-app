import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/card.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';
import '../providers.dart';
import 'widgets/code_block.dart';

/// 使用当前卡片快照离线阅读，不请求解析或下载远程内嵌图片。
class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({super.key, required this.card});
  final LearnCard card;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  bool _plain = false;
  bool _retired = false;
  late final SessionResources _resources;

  @override
  void initState() {
    super.initState();
    _resources = ref.read(sessionResourcesProvider);
    _resources.register(_retire);
  }

  Future<void> _retire() async {
    if (mounted) {
      FocusScope.of(context).unfocus();
      setState(() => _retired = true);
    }
  }

  @override
  void dispose() {
    _resources.unregister(_retire);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_retired) return const Scaffold();
    final s = stringsOf(context);
    final faces = [widget.card.front, widget.card.back];
    return Scaffold(
      appBar: AppBar(title: Text(s.readFullContent)),
      body: SelectionArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: ReadingLayout.maxWidth),
            child: ListView(
              key: const ValueKey('reader-scroll'),
              padding: ReadingLayout.padding(MediaQuery.sizeOf(context).width),
              children: [
                SwitchListTile(
                  title: Text(s.plainSource),
                  value: _plain,
                  onChanged: (value) => setState(() => _plain = value),
                ),
                for (var i = 0; i < faces.length; i++) ...[
                  Semantics(header: true, child: Text(i == 0 ? s.frontFace : s.backFace)),
                  const SizedBox(height: 12),
                  Text(faces[i].title, style: Theme.of(context).textTheme.headlineMedium),
                  if (faces[i].subtitle != null) Text(faces[i].subtitle!),
                  if (i == 0 && widget.card.tts != null) Text(widget.card.tts!.text),
                  for (final block in faces[i].blocks)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: _plain
                          ? PlainSource(contentBlockSource(block))
                          : ContentBlockView(
                              block: block,
                              accent: Theme.of(context).colorScheme.secondary,
                              textAlign: TextAlign.start,
                            ),
                    ),
                  const SizedBox(height: 24),
                ],
                for (final tag in widget.card.tags) Text('#$tag'),
                for (final attribute in widget.card.attributes.entries) Text('${attribute.key}: ${attribute.value}'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
