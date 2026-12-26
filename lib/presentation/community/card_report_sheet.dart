import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../accessibility/motion.dart';
import '../l10n/app_localizations.dart';
import '../l10n/localization.dart';
import '../layout/app_sheet.dart';
import '../layout/confirm.dart';
import '../layout/labeled_field.dart';
import '../layout/reading_layout.dart';
import '../privacy/privacy_controller.dart';
import '../providers.dart';
import 'community_common.dart';
import 'community_providers.dart';

const _noteLimit = 500;

/// 报告原因的线上取值与界面文案；作者报告清单复用同一映射。
Map<String, String> cardReportReasonLabels(AppLocalizations s) => {
  'incorrect_content': s.cardReportIncorrect,
  'unclear': s.cardReportUnclear,
  'licence_attribution': s.cardReportLicence,
  'copyright': s.cardReportCopyright,
  'privacy': s.cardReportPrivacy,
  'abuse': s.cardReportAbuse,
  'spam': s.cardReportSpam,
  'unsafe': s.cardReportUnsafe,
  'other': s.cardReportOther,
};
final _control = RegExp(r'[\x00-\x1f\x7f-\x9f]');

Future<bool> confirmGuestCardReport(BuildContext context) {
  return confirmAction(
    context,
    title: (s) => s.cardReportAction,
    message: (s) => s.cardReportSignIn,
    action: (s) => s.login,
    danger: false,
  );
}

Future<void> openCardReport(BuildContext context, WidgetRef ref, CommunityCardTarget target) async {
  if (ref.read(studyAccessProvider) != StudyAccess.confirmed) return;
  final scope = ref.read(accountScopeProvider);
  final supported = await ref.read(communityCardReportsProvider.future).onError((_, _) => false);
  if (!context.mounted || ref.read(accountScopeProvider) != scope) return;
  if (!supported) {
    communityToast(context, stringsOf(context).cardReportUnavailable);
    return;
  }
  if (scope == null) return;
  final sent = await showModalBottomSheet<bool>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: false,
    sheetAnimationStyle: motionStyleOf(context),
    builder: (sheet) => _CardReportForm(target: target, scope: scope),
  );
  if (sent == true && context.mounted && ref.read(accountScopeProvider) == scope) {
    communityToast(context, stringsOf(context).cardReportSent);
  }
}

class _CardReportForm extends ConsumerStatefulWidget {
  const _CardReportForm({required this.target, required this.scope});

  final CommunityCardTarget target;
  final AccountScope scope;

  @override
  ConsumerState<_CardReportForm> createState() => _CardReportFormState();
}

class _CardReportFormState extends ConsumerState<_CardReportForm> {
  String? _reason;
  String _note = '';
  String? _error;
  bool _sending = false;

  bool get _validNote => _note.runes.length <= _noteLimit && !_control.hasMatch(_note);

  Future<void> _send() async {
    final reason = _reason;
    if (reason == null || _sending || !_validNote) return;
    if (ref.read(accountScopeProvider) != widget.scope || ref.read(studyAccessProvider) != StudyAccess.confirmed) {
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    final target = widget.target;
    try {
      await ref
          .read(communityRepositoryProvider)
          .report(
            CommunityReport(
              publicDeckId: target.publicDeckId,
              publicVersion: target.publicVersion,
              cardId: target.cardId,
              reason: reason,
              note: _note.trim().isEmpty ? null : _note.trim(),
            ),
          );
      if (mounted && ModalRoute.isCurrentOf(context) == true) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = communityError(context, error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = stringsOf(context);
    final allowed =
        ref.watch(accountScopeProvider) == widget.scope && ref.watch(studyAccessProvider) == StudyAccess.confirmed;
    final reasons = cardReportReasonLabels(s);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SheetHeader(title: s.cardReportAction, inset: 20),
              if (allowed) ...[
                Wrap(
                  spacing: ReadingLayout.gap,
                  runSpacing: 4,
                  children: [
                    for (final entry in reasons.entries)
                      ChoiceChip(
                        label: Text(entry.value),
                        selected: _reason == entry.key,
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        visualDensity: VisualDensity.standard,
                        onSelected: _sending
                            ? null
                            : (selected) => setState(() => _reason = selected ? entry.key : null),
                      ),
                  ],
                ),
                const SizedBox(height: ReadingLayout.gap),
                LabeledField(
                  label: s.cardReportNote,
                  helper: s.cardReportNotePrivacy,
                  error: _validNote ? null : s.cardReportInvalidNote,
                  child: TextField(
                    enabled: !_sending,
                    minLines: 2,
                    maxLines: 5,
                    maxLength: _noteLimit,
                    buildCounter: LabeledField.counter,
                    keyboardType: TextInputType.text,
                    textInputAction: TextInputAction.done,
                    // 服务端只收一段文字，粘贴来的换行改成空格。
                    onChanged: (value) => setState(() => _note = value.replaceAll(RegExp(r'\s+'), ' ')),
                  ),
                ),
                if (_error case final error?) Semantics(liveRegion: true, child: FieldNote(error, error: true)),
                const SizedBox(height: 16),
                FilledButton(
                  style: ReadingLayout.buttonStyle,
                  onPressed: _reason != null && _validNote && !_sending ? _send : null,
                  child: Text(_sending ? s.loading : s.cardReportSend),
                ),
              ] else
                Text(s.communityUnavailable),
            ],
          ),
        ),
      ),
    );
  }
}
