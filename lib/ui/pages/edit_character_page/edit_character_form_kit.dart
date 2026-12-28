// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Front Porch AI is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with Front Porch AI. If not, see <https://www.gnu.org/licenses/>.

import 'package:flutter/material.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';

class EditCharacterFormKit {
  final BuildContext context;

  const EditCharacterFormKit(this.context);

  Widget sectionCard({
    required IconData icon,
    required String title,
    required Color color,
    required List<Widget> children,
    Widget? trailing,
    bool collapsed = false,
  }) {
    final header = Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: color, size: 18),
        ),
        const SizedBox(width: 10),
        Text(
          title,
          style: TextStyle(
            color: color,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (trailing != null) ...[const Spacer(), trailing],
      ],
    );

    if (collapsed) {
      return Material(
        color: AppColors.cardOf(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: AppColors.borderOf(context).withValues(alpha: 0.45),
          ),
        ),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 4,
            ),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            leading: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: color, size: 18),
            ),
            title: Text(
              title,
              style: TextStyle(
                color: color,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            iconColor: AppColors.iconSecondary(context),
            collapsedIconColor: AppColors.iconSecondary(context),
            children: children,
          ),
        ),
      );
    }

    return Material(
      color: AppColors.cardOf(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: AppColors.borderOf(context).withValues(alpha: 0.45),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [header, const SizedBox(height: 16), ...children],
        ),
      ),
    );
  }

  Widget disclaimer(String text) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.formAccentOf(context).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.formAccentOf(context).withValues(alpha: 0.2),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('😉', style: TextStyle(fontSize: 18)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: AppColors.formAccentOf(context).withValues(alpha: 0.8),
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget expandableField({
    required TextEditingController controller,
    required String label,
    int maxLines = 3,
    bool enabled = true,
    String? hint,
    String? help,
    ValueChanged<String>? onChanged,
  }) {
    return ExpandableTextField(
      controller: controller,
      label: label,
      maxLines: maxLines,
      enabled: enabled,
      hint: hint,
      help: help,
      onChanged: onChanged,
    );
  }

  Widget styledField({
    required TextEditingController controller,
    required String label,
    int maxLines = 1,
    bool expandable = false,
    bool enabled = true,
    String? hint,
    String? help,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            ExcludeSemantics(child: fieldLabel(label)),
            if (expandable) ...[
              const SizedBox(width: 8),
              InkWell(
                onTap: () => showExpandedEditorDialog(
                  context: context,
                  title: label,
                  controller: controller,
                  hintText: 'Enter $label...',
                ),
                borderRadius: BorderRadius.circular(4),
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Tooltip(
                    message: 'Expand $label',
                    child: Icon(
                      Icons.open_in_full,
                      size: 14,
                      color: InkColors.washOf(context, 0.25, 0.25),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        Semantics(
          label: label,
          child: AppTextField(
            controller: controller,
            maxLines: maxLines,
            enabled: enabled,
            style: TextStyle(
              color: enabled
                  ? AppColors.textPrimary(context)
                  : AppColors.textTertiary(context),
              fontSize: 14,
            ),
            decoration: inputDecoration(
              hint ?? 'Enter $label...',
            ).copyWith(helperText: help, helperMaxLines: 3),
          ),
        ),
      ],
    );
  }

  Widget fieldLabel(String text) {
    return Text(
      text,
      style: TextStyle(
        color: AppColors.textSecondary(context),
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.5,
      ),
    );
  }

  InputDecoration inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(
        color: AppColors.textTertiary(context),
        fontSize: 13,
      ),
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
  }
}
