import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:front_porch_ai/ui/theme/app_colors.dart';
import 'package:front_porch_ai/ui/widgets/app_text_field.dart';
import 'package:front_porch_ai/ui/widgets/styled_text_controller.dart';

/// Opens the shared full-page text editor and returns the committed draft.
///
/// A null result means the user cancelled (or dismissed with Escape/back);
/// an applied empty string is returned as `''`. Callers must use that
/// distinction instead of treating an empty draft as cancellation.
Future<String?> showExpandedTextEditor({
  required BuildContext context,
  required String title,
  required String initialText,
  String hintText = '',
  StyledTextPreset? styledPreset,
  TextSelection? initialSelection,
  int? maxLength,
  List<TextInputFormatter>? inputFormatters,
  String? Function(String?)? validator,
  String? helperText,
  bool autofocus = true,
}) {
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => _ExpandedTextEditorDialog(
      title: title,
      initialText: initialText,
      hintText: hintText,
      styledPreset: styledPreset,
      initialSelection: initialSelection,
      maxLength: maxLength,
      inputFormatters: inputFormatters,
      validator: validator,
      helperText: helperText,
      autofocus: autofocus,
    ),
  );
}

class _ExpandedTextEditorDialog extends StatefulWidget {
  const _ExpandedTextEditorDialog({
    required this.title,
    required this.initialText,
    required this.hintText,
    required this.styledPreset,
    required this.initialSelection,
    required this.maxLength,
    required this.inputFormatters,
    required this.validator,
    required this.helperText,
    required this.autofocus,
  });

  final String title;
  final String initialText;
  final String hintText;
  final StyledTextPreset? styledPreset;
  final TextSelection? initialSelection;
  final int? maxLength;
  final List<TextInputFormatter>? inputFormatters;
  final String? Function(String?)? validator;
  final String? helperText;
  final bool autofocus;

  @override
  State<_ExpandedTextEditorDialog> createState() =>
      _ExpandedTextEditorDialogState();
}

class _ExpandedTextEditorDialogState extends State<_ExpandedTextEditorDialog> {
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final selection = widget.initialSelection;
    final validSelection =
        selection != null &&
        selection.isValid &&
        selection.start <= widget.initialText.length &&
        selection.end <= widget.initialText.length;
    final value = TextEditingValue(
      text: widget.initialText,
      selection: validSelection
          ? selection
          : TextSelection.collapsed(offset: widget.initialText.length),
    );
    final preset = widget.styledPreset;
    if (preset != null) {
      _controller = StyledTextController(
        text: widget.initialText,
        preset: preset,
      )..value = value;
    } else {
      _controller = TextEditingController.fromValue(value);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _cancel() => Navigator.maybePop(context);

  void _apply() {
    final draft = _controller.text;
    final error = widget.validator?.call(draft);
    if (error != null) {
      setState(() => _errorText = error);
      return;
    }
    Navigator.pop(context, draft);
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _cancel},
      child: Dialog(
        insetPadding: const EdgeInsets.all(16),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        backgroundColor: AppColors.surfaceOf(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: SizedBox(
          width: double.infinity,
          height: double.infinity,
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surfaceContainerOf(context),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(16),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.edit_note,
                      color: AppColors.textSecondary(context),
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        widget.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textPrimary(context),
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton.icon(
                      icon: const Icon(Icons.close, size: 16),
                      label: const Text('Cancel'),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.textTertiary(context),
                      ),
                      onPressed: _cancel,
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      icon: const Icon(Icons.check, size: 16),
                      label: const Text('Apply'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.formAccentOf(context),
                        foregroundColor: AppColors.onAccentOf(context),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                      ),
                      onPressed: _apply,
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: AppColors.borderOf(context)),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: AppTextField(
                    controller: _controller,
                    maxLines: null,
                    expands: true,
                    autofocus: widget.autofocus,
                    maxLength: widget.maxLength,
                    inputFormatters: widget.inputFormatters,
                    textAlignVertical: TextAlignVertical.top,
                    style: TextStyle(
                      color: AppColors.textPrimary(context),
                      fontSize: 14,
                      height: 1.6,
                    ),
                    onChanged: (_) {
                      if (_errorText != null) setState(() => _errorText = null);
                    },
                    decoration: InputDecoration(
                      hoverColor: Colors.transparent,
                      hintText: widget.hintText.isNotEmpty
                          ? widget.hintText
                          : null,
                      hintStyle: TextStyle(
                        color: AppColors.textSecondary(context),
                      ),
                      helperText: widget.helperText,
                      helperMaxLines: 3,
                      errorText: _errorText,
                      errorMaxLines: 3,
                      filled: true,
                      fillColor: AppColors.surfaceContainerOf(context),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: AppColors.formAccentOf(context),
                        ),
                      ),
                      contentPadding: const EdgeInsets.all(16),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showExpandedEditorDialog({
  required BuildContext context,
  required String title,
  required TextEditingController controller,
  String hintText = '',
}) async {
  final result = await showExpandedTextEditor(
    context: context,
    title: title,
    initialText: controller.text,
    hintText: hintText,
    styledPreset: controller is StyledTextController ? controller.preset : null,
    initialSelection: controller.selection,
    autofocus: false,
  );
  if (result == null) return;
  controller.value = TextEditingValue(
    text: result,
    selection: TextSelection.collapsed(offset: result.length),
  );
}
