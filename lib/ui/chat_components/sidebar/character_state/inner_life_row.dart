// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

// Match the Material theme used by the app shell and its inherited widgets.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

class InnerLifeRow extends StatelessWidget {
  const InnerLifeRow({super.key, required this.lines});
  final List<String> lines;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    dense: true,
    minTileHeight: 40,
    title: const Text(
      'Inner Life',
      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
    ),
    shape: const Border(),
    expandedCrossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final line
          in lines.isEmpty ? const ['No other feelings right now.'] : lines)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: SizedBox(
            width: double.infinity,
            child: Text(
              line,
              style: TextStyle(
                fontSize: 12,
                height: 1.4,
                color: AppColors.textSecondary(context),
              ),
            ),
          ),
        ),
    ],
  );
}
