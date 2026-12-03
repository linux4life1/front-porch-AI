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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';

import 'message_bubble.realism.dart';

class MessageRealismChipLayout extends StatelessWidget {
  const MessageRealismChipLayout({
    super.key,
    required this.chips,
    required this.needsChips,
    required this.message,
    required this.index,
    required this.chatService,
    required this.onReprocess,
  });

  final List<Widget> chips;

  final List<Widget> needsChips;
  final ChatMessage message;
  final int index;
  final ChatService? chatService;

  final VoidCallback onReprocess;

  @override
  Widget build(BuildContext context) {
    final classicRow = Wrap(spacing: 10, runSpacing: 4, children: chips);
    final classicBox = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: InkColors.chipWellOf(context),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: InkColors.faintLineOf(context)),
      ),
      child: classicRow,
    );

    final pills = _reprocessPills(context);

    if (needsChips.isEmpty) {
      if (chips.isEmpty && pills.isEmpty) return const SizedBox.shrink();
      if (pills.isEmpty) {
        return Padding(padding: const EdgeInsets.only(top: 10), child: classicBox);
      }
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [if (chips.isNotEmpty) classicBox, ...pills],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (chips.isNotEmpty) classicBox,

          if (chips.isNotEmpty) const SizedBox(height: 4),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: InkColors.chipWellOf(context, dark: InkColors.dim(0.07)),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: InkColors.faintLineOf(context)),
            ),
            child: Wrap(spacing: 8, runSpacing: 4, children: needsChips),
          ),

          ...pills,
        ],
      ),
    );
  }

  List<Widget> _reprocessPills(BuildContext context) {
    final chat = chatService;
    if (chat == null ||
        index != chat.messages.length - 1 ||
        message.isUser ||
        chat.isGenerating ||
        chat.isEvaluatingRealism) {
      return const <Widget>[];
    }
    final meta = message.activeMetadata;
    final canReprocess = chat.reprocessNeedsTargetFor(index) != null || chat.reprocessFeelingsTargetFor(index) != null;
    final canRevert =
        (chat.isGroupMode ? chat.reprocessNeedsTargetFor(index) != null : chat.needsActive) &&
        meta != null &&
        meta['needs_deltas_pre_reprocess'] is Map;
    if (!canReprocess && !canRevert) return const <Widget>[];

    return [
      if (canReprocess) ...[
        const SizedBox(height: 6),
        Tooltip(
          message: 'Redo the Needs or the Feelings for this reply',
          preferBelow: false,
          textStyle: RealismColors.tooltipText(context),
          decoration: RealismColors.tooltipDecoration(context),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onReprocess,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.optionalAccentOf(context).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.optionalAccentOf(context).withValues(alpha: 0.4)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.rate_review, size: 12, color: AppColors.optionalAccentOf(context)),
                    const SizedBox(width: 6),
                    Text(
                      'Manual Reprocess',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: AppColors.optionalAccentOf(context),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
      if (canRevert) ...[
        const SizedBox(height: 4),
        Tooltip(
          message: 'Restore previous Needs deltas and live state before the last reprocess',
          preferBelow: false,
          textStyle: RealismColors.tooltipText(context),
          decoration: RealismColors.tooltipDecoration(context),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () async {
                try {
                  await chat.revertNeedsReprocess(index);
                } catch (e) {
                  debugPrint('[Realism:Needs] revert error: $e');
                }
              },
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.optionalAccentOf(context).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.optionalAccentOf(context).withValues(alpha: 0.35)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.undo, size: 11, color: AppColors.optionalAccentOf(context)),
                    SizedBox(width: 4),
                    Text(
                      'Revert reprocess',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                        color: AppColors.optionalAccentOf(context),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    ];
  }
}
