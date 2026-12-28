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

import '../../dialogs/cast_voices.dart';
import 'package:front_porch_ai/ui/widgets/bot_card_type_field.dart';
import 'package:front_porch_ai/ui/widgets/scenario_card_type_field.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/widgets/greeting_seed_form.dart';

import 'create_character_draft.dart';
import 'creator_form_fields.dart';
import 'creator_wizard_chrome.dart';

class CreatorDialogueStep extends StatelessWidget {
  const CreatorDialogueStep({super.key, required this.draft, required this.onChanged, required this.onGoToStep});

  final CreateCharacterDraft draft;
  final VoidCallback onChanged;
  final ValueChanged<int> onGoToStep;

  @override
  Widget build(BuildContext context) {
    return CreatorStepFrame(
      children: [
        const CreatorStepTitle('Dialogue & Greetings'),
        const SizedBox(height: 8),
        CreatorStepLead(
          draft.isBot
              ? 'Write an opening and examples of the Bot’s replies.'
              : draft.isScenario
              ? 'Write an opening for the scene and examples of its replies.'
              : 'Configure the character\'s opening message and example dialogue.'),
        const SizedBox(height: 32),

        CreatorExpandableField(
          (draft.isBot || draft.isScenario) ? 'Opening message' : 'First Message',
          draft.firstMessageController,
          hint: draft.isBot
              ? 'Greet the user or ask what they would like to work on...'
              : draft.isScenario
              ? 'Open the scene or ask where to begin...'
              : 'The character\'s opening message when a conversation starts...',
          help: draft.isBot ? botOpeningHelp : draft.isScenario ? scenarioOpeningHelp : null,
          maxLines: 6,
        ),
        if (draft.isScenario)
          CastEditorButton(
            cast: draft.voiceCast,
            opening: draft.firstMessageController,
            name: draft.nameController,
            setting: draft.scenarioController,
            description: draft.descriptionController,
            personality: draft.personalityController,
            narrator: draft.ttsVoice,
            accent: draft.zonosAccent,
            onChanged: (value) {
              draft.voiceCast = value;
              onChanged();
            },
          ),
        const SizedBox(height: 24),

        Row(
          children: [
            const CreatorInputLabel('Alternate Greetings', required: false),
            const Spacer(),
            TextButton.icon(
              onPressed: () {
                draft.addAltGreeting();
                onChanged();
              },
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Add Greeting'),
              style: TextButton.styleFrom(foregroundColor: AppColors.formAccentOf(context)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ...draft.altGreetingControllers.asMap().entries.map((entry) {
          final idx = entry.key;
          final ctrl = entry.value;
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: CreatorExpandableField('Greeting ${idx + 1}', ctrl, hint: 'Alternative opening message...', maxLines: 4)),
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: () {
                        draft.removeAltGreeting(idx);
                        onChanged();
                      },
                      icon: Icon(Icons.remove_circle_outline, color: StatusColors.dangerOf(context), size: 20),
                      tooltip: 'Remove greeting',
                    ),
                  ],
                ),
                if (!draft.isScenario)
                  GreetingSeedForm(
                  seed: draft.altGreetingSeedAt(idx),
                  showNeeds: true,
                  showInventory: true,
                  onChanged: (next) {
                    draft.setAltGreetingSeed(idx, next);
                    onChanged();
                  },
                ),
              ],
            ),
          );
        }),
        const SizedBox(height: 20),

        CreatorExpandableField(
          (draft.isBot || draft.isScenario) ? 'Reply examples' : 'Example Dialogue', draft.exampleDialogueController, hint: draft.isBot
              ? 'Show how the Bot addresses the user in a typical reply.'
              : draft.isScenario
              ? 'For example, describe what the player can observe and leave a choice open.'
              : '<START>\n{{user}}: Hello!\n{{char}}: *smiles warmly*', maxLines: 6),

        CreatorNavButtons(currentStep: 2, nameController: draft.nameController, onGoToStep: onGoToStep),
      ],
    );
  }
}
