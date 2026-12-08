import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/ai/byo_ai_client.dart';
import '../../data/ai/byo_ai_service.dart';
import '../accessibility/motion.dart';
import '../l10n/app_localizations.dart';
import '../l10n/localization.dart';
import '../layout/reading_layout.dart';
import 'ai_providers.dart';

String byoAiError(AppLocalizations s, Object? error) => switch (error) {
  ByoAiFailure.invalidSettings => s.byoAiInvalid,
  ByoAiFailure.dailyLimit => s.byoAiLimitReached,
  ByoAiFailure.storage => s.secureUnavailable,
  _ => s.byoAiUnavailable,
};

class AiSettingsScreen extends ConsumerWidget {
  const AiSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = stringsOf(context);
    final state = ref.watch(byoAiSettingsProvider);
    return Scaffold(
      appBar: ReadingLayout.appBar(context, title: s.byoAiTitle),
      body: state.when(
        data: (initial) => _AiSettingsForm(initial: initial),
        error: (_, _) => const _AiSettingsForm(initial: ByoAiSettings(), readFailed: true),
        loading: () => const Center(child: CircularProgressIndicator()),
      ),
    );
  }
}

enum _SettingsAction { save, models, test, withdraw, delete }

class _AiSettingsForm extends ConsumerStatefulWidget {
  const _AiSettingsForm({required this.initial, this.readFailed = false});
  final ByoAiSettings initial;
  final bool readFailed;

  @override
  ConsumerState<_AiSettingsForm> createState() => _AiSettingsFormState();
}

class _AiSettingsFormState extends ConsumerState<_AiSettingsForm>
    implements TextSelectionGestureDetectorBuilderDelegate {
  late final _base = TextEditingController(text: widget.initial.baseUrl);
  late final _model = TextEditingController(text: widget.initial.model);
  late final _cap = TextEditingController(text: widget.initial.dailyCap.toString());
  final _key = TextEditingController();
  final _keyFocus = FocusNode();
  @override
  final editableTextKey = GlobalKey<EditableTextState>();
  late final _keyGestures = TextSelectionGestureDetectorBuilder(delegate: this);

  @override
  bool get forcePressEnabled => Theme.of(context).platform == TargetPlatform.iOS;

  @override
  bool get selectionEnabled => true;

  late bool _enabled = widget.initial.enabled;
  String? _approvedOrigin;
  _SettingsAction? _busy;
  _SettingsAction? _success;
  Object? _error;

  @override
  void didUpdateWidget(covariant _AiSettingsForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.initial, widget.initial)) return;
    _base.text = widget.initial.baseUrl;
    _model.text = widget.initial.model;
    _cap.text = widget.initial.dailyCap.toString();
    _key.clear();
    _approvedOrigin = null;
    _enabled = widget.initial.enabled;
  }

  @override
  void dispose() {
    _keyFocus.dispose();
    for (final controller in [_base, _model, _cap, _key]) {
      controller.dispose();
    }
    super.dispose();
  }

  bool _sameOrigin(ByoAiEndpoint endpoint) =>
      widget.initial.hasKey && endpoint.origin == ByoAiEndpoint.parse(widget.initial.baseUrl).origin;

  bool get _canProbe {
    try {
      return _key.text.trim().isNotEmpty || _sameOrigin(ByoAiEndpoint.parse(_base.text.trim()));
    } on ByoAiFailure {
      return false;
    }
  }

  Future<bool> _approve(ByoAiEndpoint endpoint) async {
    if (_approvedOrigin == endpoint.origin || (widget.initial.consented && _sameOrigin(endpoint))) return true;
    final result = await showModalBottomSheet<bool>(
      context: context,
      sheetAnimationStyle: motionStyleOf(context),
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) {
        final s = stringsOf(context);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              spacing: 12,
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(s.byoAiConsentTitle, style: Theme.of(context).textTheme.titleLarge),
                ),
                Text(endpoint.origin),
                Text(s.byoAiConsentText),
                if (endpoint.cleartext) Text(s.byoAiCleartextWarning),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    TextButton(
                      style: ReadingLayout.buttonStyle,
                      onPressed: () => Navigator.pop(context, false),
                      child: Text(s.cancelAction),
                    ),
                    FilledButton(
                      style: ReadingLayout.buttonStyle,
                      onPressed: () => Navigator.pop(context, true),
                      child: Text(s.byoAiAgree),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
    if (result == true && mounted) _approvedOrigin = endpoint.origin;
    return result == true;
  }

  Future<void> _perform(_SettingsAction action) async {
    if (_busy != null) return;
    setState(() {
      _busy = action;
      _success = null;
      _error = null;
      _lastFailureWasModelList = false;
    });
    try {
      final service = ref.read(byoAiServiceProvider);
      switch (action) {
        case _SettingsAction.delete:
          await service.delete();
        case _SettingsAction.withdraw:
          await service.withdraw();
        default:
          final endpoint = ByoAiEndpoint.parse(_base.text.trim());
          final cap = int.tryParse(_cap.text.trim()) ?? 0;
          final model = _model.text.trim();
          final key = _key.text.trim();
          if (cap < 1 || cap > 200 || (action != _SettingsAction.models && !validByoModel(model))) {
            throw ByoAiFailure.invalidSettings;
          }
          final requiresConsent = action != _SettingsAction.save || _enabled;
          final approved = requiresConsent && await _approve(endpoint);
          if (!mounted || (requiresConsent && !approved)) return;
          switch (action) {
            case _SettingsAction.save:
              await service.save(
                endpoint,
                newKey: key,
                model: model,
                dailyCap: cap,
                enabled: _enabled,
                approved: approved,
              );
            case _SettingsAction.models:
              final models = await service.models(
                endpoint,
                newKey: key,
                dailyCap: cap,
                approved: approved,
                current: () => mounted,
              );
              if (!mounted) return;
              final selected = await _selectModel(models);
              if (mounted && selected != null) _model.text = selected;
            case _SettingsAction.test:
              await service.testConnection(
                endpoint,
                newKey: key,
                dailyCap: cap,
                approved: approved,
                current: () => mounted,
                model: model,
              );
            default:
              break;
          }
      }
      if (!mounted) return;
      if (action == _SettingsAction.save || action == _SettingsAction.withdraw || action == _SettingsAction.delete) {
        _key.clear();
        ref.invalidate(byoAiSettingsProvider);
      }
      setState(() => _success = action);
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _error = error is ByoAiFailure ? error : ByoAiFailure.unavailable;
          _lastFailureWasModelList =
              action == _SettingsAction.models &&
              (_error == ByoAiFailure.unavailable || _error == ByoAiFailure.invalidResponse);
        });
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<String?> _selectModel(List<String> models) => showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(stringsOf(context).byoAiModel),
      children: [
        for (final model in models)
          ListTile(minTileHeight: 48, title: Text(model), onTap: () => Navigator.pop(context, model)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final theme = Theme.of(context);
    final idle = _busy == null;
    final editable = idle && !widget.readFailed;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(s.byoAiEnable),
          subtitle: Text(s.byoAiSettingsHint),
          value: _enabled,
          onChanged: editable ? (value) => setState(() => _enabled = value) : null,
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('byo-ai-base'),
          controller: _base,
          enabled: editable,
          keyboardType: TextInputType.url,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(labelText: s.byoAiBase, border: const OutlineInputBorder()),
          onChanged: (_) => setState(() => _approvedOrigin = null),
        ),
        const SizedBox(height: 12),
        IgnorePointer(
          ignoring: !editable,
          child: _keyGestures.buildGestureDetector(
            behavior: HitTestBehavior.translucent,
            child: ListenableBuilder(
              key: const ValueKey('byo-ai-key'),
              listenable: _keyFocus,
              builder: (context, child) => InputDecorator(
                isEmpty: _key.text.isEmpty,
                isFocused: _keyFocus.hasFocus,
                decoration: InputDecoration(
                  enabled: editable,
                  label: ExcludeSemantics(child: Text(s.byoAiKey)),
                  hintText: widget.initial.hasKey ? s.byoAiKeySaved : null,
                  border: const OutlineInputBorder(),
                ),
                child: child,
              ),
              child: ExcludeFocus(
                excluding: !editable,
                child: Semantics(
                  label: s.byoAiKey,
                  child: _ApiKeyEditableText(
                    key: editableTextKey,
                    controller: _key,
                    focusNode: _keyFocus,
                    readOnly: !editable,
                    style: theme.textTheme.bodyLarge!,
                    cursorColor: theme.colorScheme.primary,
                    backgroundCursorColor: theme.colorScheme.onSurfaceVariant,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('byo-ai-model'),
          controller: _model,
          enabled: editable,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(labelText: s.byoAiModel, border: const OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('byo-ai-cap'),
          controller: _cap,
          enabled: editable,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: s.byoAiDailyCap,
            helperText: s.byoAiCapHint,
            helperMaxLines: 3,
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              style: ReadingLayout.buttonStyle,
              onPressed: editable && _canProbe ? () => _perform(_SettingsAction.models) : null,
              child: Text(s.byoAiFetchModels),
            ),
            OutlinedButton(
              style: ReadingLayout.buttonStyle,
              onPressed: editable && _canProbe ? () => _perform(_SettingsAction.test) : null,
              child: Text(s.byoAiTest),
            ),
            FilledButton(
              style: ReadingLayout.buttonStyle,
              onPressed: editable ? () => _perform(_SettingsAction.save) : null,
              child: Text(s.byoAiSave),
            ),
          ],
        ),
        if (widget.initial.consented)
          TextButton(
            style: ReadingLayout.buttonStyle,
            onPressed: idle ? () => _perform(_SettingsAction.withdraw) : null,
            child: Text(s.byoAiWithdraw),
          ),
        if (widget.initial.hasKey || widget.readFailed)
          TextButton(
            style: ReadingLayout.buttonStyle,
            onPressed: idle ? () => _perform(_SettingsAction.delete) : null,
            child: Text(s.byoAiDelete),
          ),
        if (_busy != null) Semantics(liveRegion: true, child: Text(s.loading)),
        if (_error != null || widget.readFailed)
          Semantics(
            liveRegion: true,
            child: Text(
              _busy == null && _error != null && _canProbe && _lastFailureWasModelList
                  ? s.byoAiModelsUnavailable
                  : byoAiError(s, _error ?? ByoAiFailure.storage),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (_success case final action? when action != _SettingsAction.models)
          Semantics(
            liveRegion: true,
            child: Text(switch (action) {
              _SettingsAction.test => s.byoAiConnected,
              _SettingsAction.delete => s.byoAiDeleted,
              _SettingsAction.withdraw => s.byoAiWithdrawn,
              _ => s.byoAiSaved,
            }),
          ),
      ],
    );
  }

  bool _lastFailureWasModelList = false;
}

class _ApiKeyEditableText extends EditableText {
  _ApiKeyEditableText({
    super.key,
    required super.controller,
    required super.focusNode,
    required super.readOnly,
    required super.style,
    required super.cursorColor,
    required super.backgroundCursorColor,
    required super.onChanged,
  }) : super(
         obscureText: true,
         autocorrect: false,
         enableSuggestions: false,
         enableInlinePrediction: false,
         enableIMEPersonalizedLearning: false,
         autofillHints: null,
         stylusHandwritingEnabled: false,
         // 将触摸手势交给外层的文本选择检测器。
         rendererIgnoresPointer: true,
         selectionControls: materialTextSelectionHandleControls,
         contextMenuBuilder: (_, state) => AdaptiveTextSelectionToolbar.editableText(editableTextState: state),
       );

  @override
  EditableTextState createState() => _ApiKeyEditableTextState();
}

class _ApiKeyEditableTextState extends EditableTextState {
  // 保留平台安全输入和无障碍遮挡，但不绘制系统允许短暂显示的末位字符。
  @override
  TextSpan buildTextSpan() =>
      TextSpan(style: widget.style, text: widget.obscuringCharacter * widget.controller.text.length);
}
