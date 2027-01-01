// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

/// Overlay on the transcript, independent of the lazily built chat rows.
class TranscriptLatestButton extends StatelessWidget {
  const TranscriptLatestButton({super.key, required this.visible, required this.onPressed});

  final ValueListenable<bool> visible;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: visible,
    builder: (context, show, _) => show
        ? ElevatedButton.icon(
            key: const ValueKey('jump-to-latest'),
            onPressed: onPressed,
            icon: const Icon(Icons.arrow_downward, size: 16),
            label: const Text('Jump to latest'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.cardOf(context),
              foregroundColor: AppColors.formAccentOf(context),
              elevation: 3,
              minimumSize: const Size(0, 38),
              visualDensity: VisualDensity.standard,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: BorderSide(color: AppColors.borderOf(context)),
              ),
            ),
          )
        : const SizedBox.shrink(),
  );
}
