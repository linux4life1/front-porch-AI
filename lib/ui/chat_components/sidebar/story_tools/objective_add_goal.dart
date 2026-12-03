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

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';

InputDecoration objectiveFieldDecoration(BuildContext context, String hint) {
  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: AppColors.textTertiary(context), fontSize: 11),
    filled: true,
    fillColor: AppColors.surfaceContainerOf(context),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
  );
}

class ObjectiveAddGoal extends StatefulWidget {
  final ChatService chatService;

  const ObjectiveAddGoal({super.key, required this.chatService});

  @override
  State<ObjectiveAddGoal> createState() => _ObjectiveAddGoalState();
}

class _ObjectiveAddGoalState extends State<ObjectiveAddGoal> {
  final _goalController = TextEditingController();

  @override
  void dispose() {
    _goalController.dispose();
    super.dispose();
  }

  Future<void> _submitGoal({required bool isPrimary}) async {
    final text = _goalController.text.trim();
    if (text.isEmpty) return;
    await widget.chatService.setObjective(text, isPrimary: isPrimary);
    _goalController.clear();
  }

  @override
  Widget build(BuildContext context) {
    final chatService = widget.chatService;
    final hasNoQuest = chatService.primaryObjective == null && chatService.secondaryObjectives.isEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        if (hasNoQuest) ...[
          Text(
            'STARTING QUEST',
            style: TextStyle(
              fontSize: 9,
              color: AppColors.taskAccentOf(context),
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Give them something to be working on, or leave it — they will '
            'propose their own goals as the story moves.',
            style: TextStyle(fontSize: 10.5, height: 1.35, color: AppColors.textSecondary(context)),
          ),
          const SizedBox(height: 6),
        ],
        AppTextField(
          controller: _goalController,
          style: TextStyle(color: AppColors.textPrimary(context), fontSize: 11),
          decoration: objectiveFieldDecoration(context, hasNoQuest ? 'Set a starting quest...' : 'Add new goal...'),
          onSubmitted: (_) => _submitGoal(isPrimary: chatService.primaryObjective == null),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          alignment: WrapAlignment.end,
          children: [
            ElevatedButton(
              onPressed: () => _submitGoal(isPrimary: true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.taskAccentOf(context),
                // theme-keep: ink on the task accent, not the theme accent.
                foregroundColor: AppColors.onChaosAccent,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                minimumSize: const Size(0, 28),
                textStyle: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
              ),
              child: const Text('As Primary'),
            ),
            ElevatedButton(
              onPressed: chatService.secondaryObjectives.length >= kMaxSecondaryObjectives
                  ? null
                  : () => _submitGoal(isPrimary: false),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.surfaceContainerOf(context),
                foregroundColor: AppColors.textPrimary(context),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                minimumSize: const Size(0, 28),
                textStyle: const TextStyle(fontSize: 10),
              ),
              child: const Text('As Side'),
            ),
          ],
        ),
      ],
    );
  }
}
