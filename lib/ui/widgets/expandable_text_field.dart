import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/widgets/app_text_field.dart';
import 'package:front_porch_ai/ui/widgets/expanded_editor_dialog.dart';
import 'package:front_porch_ai/ui/widgets/styled_text_controller.dart';

/// A labelled multiline field whose trailing expander opens the shared
/// full-page editor. The parent owns the controller; Apply commits the
/// editor's draft through the normal controller/change path and Save remains
/// the form's responsibility.
class ExpandableTextField extends StatelessWidget {
  const ExpandableTextField({
    super.key,
    required this.controller,
    required this.label,
    this.maxLines = 3,
    this.enabled = true,
    this.hint,
    this.help,
    this.onChanged,
    this.maxLength,
    this.inputFormatters,
    this.validator,
  });

  final TextEditingController controller;
  final String label;
  final int maxLines;
  final bool enabled;
  final String? hint;
  final String? help;
  final ValueChanged<String>? onChanged;
  final int? maxLength;
  final List<TextInputFormatter>? inputFormatters;
  final String? Function(String?)? validator;

  Future<void> _openExpandedEditor(BuildContext context) async {
    final before = controller.text;
    final result = await showExpandedTextEditor(
      context: context,
      title: label,
      initialText: before,
      hintText: hint ?? 'Enter $label...',
      styledPreset: controller is StyledTextController
          ? (controller as StyledTextController).preset
          : null,
      initialSelection: controller.selection,
      maxLength: maxLength,
      inputFormatters: inputFormatters,
      validator: validator,
      helperText: help,
    );
    if (result == null || result == before) return;
    controller.value = TextEditingValue(
      text: result,
      selection: TextSelection.collapsed(offset: result.length),
    );
    onChanged?.call(result);
  }

  @override
  Widget build(BuildContext context) {
    final inputDecoration = InputDecoration(
      hintText: hint ?? 'Enter $label...',
      hintStyle: TextStyle(
        color: AppColors.textTertiary(context),
        fontSize: 13,
      ),
      helperText: help,
      helperMaxLines: 3,
      filled: true,
      fillColor: AppColors.backgroundOf(context),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(
          color: AppColors.borderOf(context).withValues(alpha: 0.45),
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(
          color: AppColors.borderOf(context).withValues(alpha: 0.45),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: AppColors.formAccentOf(context)),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: InkColors.washOf(context, 0.04, 0.04)),
      ),
      contentPadding: const EdgeInsets.all(14),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: ExcludeSemantics(
                child: Text(
                  label,
                  style: TextStyle(
                    color: AppColors.textSecondary(context),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
            if (enabled)
              IconButton(
                onPressed: () => _openExpandedEditor(context),
                tooltip: 'Expand $label',
                icon: Icon(
                  Icons.open_in_full,
                  size: 16,
                  color: AppColors.iconSecondary(context),
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                visualDensity: VisualDensity.compact,
              ),
          ],
        ),
        const SizedBox(height: 4),
        Semantics(
          label: label,
          child: AppTextField(
            controller: controller,
            maxLines: maxLines,
            enabled: enabled,
            maxLength: maxLength,
            inputFormatters: inputFormatters,
            onChanged: onChanged,
            style: TextStyle(
              color: enabled
                  ? AppColors.textPrimary(context)
                  : AppColors.textTertiary(context),
              fontSize: 14,
            ),
            decoration: inputDecoration,
          ),
        ),
      ],
    );
  }
}
