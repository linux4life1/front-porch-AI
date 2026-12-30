// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'package:flutter/material.dart';

import 'package:front_porch_ai/ui/pages/repository/stoop_glass.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';

class StoopTagSelector extends StatelessWidget {
  final List<String> pool;
  final List<String> selected;
  final int max;
  final TextEditingController controller;
  final ValueChanged<String> onToggle;

  final ValueChanged<String> onAdd;

  final InputDecoration Function(String hint) decorate;

  const StoopTagSelector({
    super.key,
    required this.pool,
    required this.selected,
    required this.max,
    required this.controller,
    required this.onToggle,
    required this.onAdd,
    required this.decorate,
  });

  void _handleChanged(String value) {
    if (!value.contains(',')) return;
    final parts = value.split(',');
    for (var i = 0; i < parts.length - 1; i++) {
      final t = parts[i].trim();
      if (t.isNotEmpty) onAdd(t);
    }
    final remainder = parts.last;
    controller.value = TextEditingValue(
      text: remainder,
      selection: TextSelection.collapsed(offset: remainder.length),
    );
  }

  void _handleSubmitted(String value) {
    for (final part in value.split(',')) {
      final t = part.trim();
      if (t.isNotEmpty) onAdd(t);
    }
    controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    final accent = stoopTealText(context);
    final atCap = selected.length >= max;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Tags',
              style: TextStyle(color: stoopCream2(context), fontSize: 13, fontWeight: FontWeight.w500),
            ),
            const SizedBox(width: 8),
            Text(
              '${selected.length}/$max',
              style: TextStyle(color: atCap ? accent : stoopFaint(context), fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        if (pool.length > max) ...[
          const SizedBox(height: 4),
          Text(
            'This character has ${pool.length} tags — pick the $max to show on '
            'the Stoop.',
            style: TextStyle(color: stoopMute(context), fontSize: 12),
          ),
        ],
        const SizedBox(height: 10),
        if (pool.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in pool)
                if (ThemeChrome.isEmbossed(context))
                  Semantics(
                    selected: selected.contains(t),
                    child: OutlinedButton(
                      onPressed: selected.contains(t) || !atCap ? () => onToggle(t) : null,
                      style: selected.contains(t) ? Theme.of(context).filledButtonTheme.style : ThemeChrome.neutralButtonStyle(context),
                      child: Text(t),
                    ),
                  )
                else
                  FilterChip(
                    label: Text(t),
                    selected: selected.contains(t),
                    showCheckmark: false,
                    onSelected: (selected.contains(t) || !atCap) ? (_) => onToggle(t) : null,
                    backgroundColor: stoopBg1(context),
                    selectedColor: stoopTealSoft(context),
                    labelStyle: TextStyle(
                      color: selected.contains(t) ? stoopTealText(context) : stoopMute(context),
                      fontWeight: selected.contains(t) ? FontWeight.w600 : FontWeight.normal,
                    ),
                    side: BorderSide(
                      color: selected.contains(t) ? AppColors.journalAccentOf(context).withValues(alpha: 0.45) : stoopBorderHi(context),
                    ),
                  ),
            ],
          ),
        if (pool.isNotEmpty) const SizedBox(height: 10),
        TextField(
          controller: controller,
          enabled: !atCap,
          style: TextStyle(color: stoopCream(context)),
          decoration: decorate(atCap ? 'Tag limit reached ($max)' : 'Type tags, separated by commas'),
          onChanged: _handleChanged,
          onSubmitted: _handleSubmitted,
        ),
      ],
    );
  }
}
