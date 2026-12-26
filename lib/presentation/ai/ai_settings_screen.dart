import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/ai/byo_ai_client.dart';
import '../../data/ai/byo_ai_service.dart';
import '../accessibility/motion.dart';
import '../l10n/app_localizations.dart';
import '../l10n/localization.dart';
import '../layout/app_sheet.dart';
import '../layout/confirm.dart';
import '../layout/form_page.dart';
import '../layout/labeled_field.dart';
import '../layout/section_card.dart';
import '../layout/setting_row.dart';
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
    return state.when(
      data: (initial) => _AiSettingsForm(initial: initial),
      error: (_, _) => const _AiSettingsForm(initial: ByoAiSettings(), readFailed: true),
      loading: () => FormPage(title: s.byoAiTitle, busy: true, children: const []),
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

  /// 正在等用户回答，进度条先停下。
  bool _asking = false;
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
    setState(() => _asking = true);
    final approved = await confirmAction(
      context,
      title: (s) => s.byoAiConsentTitle,
      message: (s) =>
          [endpoint.origin, s.byoAiConsentText, if (endpoint.cleartext) s.byoAiCleartextWarning].join('\n\n'),
      action: (s) => s.byoAiAgree,
      danger: false,
    );
    if (mounted) {
      setState(() => _asking = false);
      if (approved) _approvedOrigin = endpoint.origin;
    }
    return approved;
  }

  Future<void> _perform(_SettingsAction action) async {
    if (_busy != null) return;
    setState(() {
      _busy = action;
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
              setState(() => _asking = true);
              final selected = await _selectModel(models);
              if (!mounted) return;
              setState(() => _asking = false);
              if (selected != null) _model.text = selected;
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
      if (action != _SettingsAction.models) {
        ScaffoldMessenger.of(context).showMotionSnackBar(
          SnackBar(
            content: LocalizedText(
              (s) => switch (action) {
                _SettingsAction.test => s.byoAiConnected,
                _SettingsAction.delete => s.byoAiDeleted,
                _SettingsAction.withdraw => s.byoAiWithdrawn,
                _ => s.byoAiSaved,
              },
            ),
          ),
          tone: MessageTone.success,
        );
      }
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

  Future<String?> _selectModel(List<String> models) async => (await showChoiceSheet<String>(
    context,
    title: stringsOf(context).byoAiModel,
    selected: _model.text.trim(),
    options: [for (final model in models) SheetOption(model, model)],
  ))?.value;

  Future<void> _delete() async {
    final confirmed = await confirmAction(
      context,
      title: (s) => s.byoAiDeleteTitle,
      message: (s) => s.byoAiDeleteMessage,
      action: (s) => s.byoAiDelete,
      actionKey: const ValueKey('byo-ai-delete-confirm'),
    );
    if (confirmed && mounted) await _perform(_SettingsAction.delete);
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final theme = Theme.of(context);
    final idle = _busy == null;
    final editable = idle && !widget.readFailed;
    final keyField = LabeledField(
      label: s.byoAiKey,
      helper: s.byoAiKeyHint,
      child: IgnorePointer(
        ignoring: !editable,
        child: _keyGestures.buildGestureDetector(
          behavior: HitTestBehavior.translucent,
          child: ListenableBuilder(
            key: const ValueKey('byo-ai-key'),
            listenable: _keyFocus,
            builder: (context, child) => InputDecorator(
              isEmpty: _key.text.isEmpty,
              isFocused: _keyFocus.hasFocus,
              decoration: InputDecoration(enabled: editable, hintText: widget.initial.hasKey ? s.byoAiKeySaved : null),
              child: child,
            ),
            child: ExcludeFocus(
              excluding: !editable,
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
    );
    return FormPage(
      title: s.byoAiTitle,
      busy: !idle && !_asking,
      error: _error == null && !widget.readFailed
          ? null
          : idle && _error != null && _canProbe && _lastFailureWasModelList
          ? s.byoAiModelsUnavailable
          : byoAiError(s, _error ?? ByoAiFailure.storage),
      primary: FilledButton(
        onPressed: editable ? () => _perform(_SettingsAction.save) : null,
        child: Text(s.byoAiSave),
      ),
      children: [
        Text(s.byoAiSettingsHint),
        SectionCard.rows(
          children: [
            SettingSwitch(
              icon: Icons.auto_awesome_outlined,
              title: s.byoAiEnable,
              value: _enabled,
              onChanged: editable ? (value) => setState(() => _enabled = value) : null,
            ),
          ],
        ),
        SectionCard(
          title: s.byoAiProvider,
          padding: const EdgeInsets.all(16),
          spacing: 16,
          children: [
            LabeledField(
              label: s.byoAiBase,
              helper: s.byoAiBaseHint,
              child: TextField(
                key: const ValueKey('byo-ai-base'),
                controller: _base,
                enabled: editable,
                keyboardType: TextInputType.url,
                autocorrect: false,
                enableSuggestions: false,
                onChanged: (_) => setState(() => _approvedOrigin = null),
              ),
            ),
            keyField,
            LabeledField(
              label: s.byoAiModel,
              child: TextField(
                key: const ValueKey('byo-ai-model'),
                controller: _model,
                enabled: editable,
                autocorrect: false,
                enableSuggestions: false,
              ),
            ),
            OutlinedButton(
              onPressed: editable && _canProbe ? () => _perform(_SettingsAction.models) : null,
              child: Text(s.byoAiFetchModels),
            ),
            LabeledField(
              label: s.byoAiDailyCap,
              helper: s.byoAiCapHint,
              child: TextField(
                key: const ValueKey('byo-ai-cap'),
                controller: _cap,
                enabled: editable,
                keyboardType: TextInputType.number,
              ),
            ),
            OutlinedButton(
              onPressed: editable && _canProbe ? () => _perform(_SettingsAction.test) : null,
              child: Text(s.byoAiTest),
            ),
          ],
        ),
        if (widget.initial.consented || widget.initial.hasKey || widget.readFailed)
          SectionCard.rows(
            children: [
              if (widget.initial.consented)
                SettingRow(
                  title: s.byoAiWithdraw,
                  hint: s.byoAiWithdrawHint,
                  enabled: idle,
                  trailing: const SizedBox.shrink(),
                  onTap: () => _perform(_SettingsAction.withdraw),
                ),
              if (widget.initial.hasKey || widget.readFailed)
                SettingRow(title: s.byoAiDelete, danger: true, enabled: idle, onTap: _delete),
            ],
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
