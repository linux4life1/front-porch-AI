// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:front_porch_ai/ui/theme/studio_colors.dart';

class CreatorInputLabel extends StatelessWidget {
  final String text;
  final bool required;

  final Color? color;

  const CreatorInputLabel(this.text, {super.key, this.required = false, this.color});

  static String upper(String text) =>
      text.splitMapJoin(RegExp(r'\{\{[^}]*\}\}'), onMatch: (m) => m[0]!, onNonMatch: (s) => s.toUpperCase());

  static TextStyle styleOf(BuildContext context, {Color? color}) => TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.4,
    color: color ?? StudioColors.mutedOf(context),
  );

  @override
  Widget build(BuildContext context) {
    final style = styleOf(context, color: color);
    return Text.rich(
      TextSpan(
        text: upper(text),
        children: [
          if (required)
            TextSpan(
              text: ' *',
              style: style.copyWith(color: StudioColors.amberOf(context)),
            ),
        ],
      ),
      style: style,
    );
  }
}
