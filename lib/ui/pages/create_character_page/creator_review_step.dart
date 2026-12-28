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
import 'package:provider/provider.dart';
import 'package:front_porch_ai/services/macro_resolver.dart';
import 'package:front_porch_ai/services/user_persona_service.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';
import 'package:front_porch_ai/ui/chat_components/bubbles/styled_chat_message.dart';
import 'package:front_porch_ai/ui/widgets/greeting_seed_form.dart';
import 'package:front_porch_ai/ui/widgets/bot_card_type_field.dart';
import 'package:front_porch_ai/ui/widgets/scenario_card_type_field.dart';

import 'create_character_draft.dart';
import 'creator_form_fields.dart';
import 'creator_review_summary.dart';

class CreatorReviewStep extends StatelessWidget {
  const CreatorReviewStep({super.key, required this.draft, required this.onChanged, required this.onCreate, required this.onBackToEdit, this.saving = false});

  final CreateCharacterDraft draft;
  final VoidCallback onChanged;
  final VoidCallback onCreate;
  final VoidCallback onBackToEdit;
  final bool saving;

  @override
  Widget build(BuildContext context) {
    final d = draft;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CreatorReviewSummary(draft: d, onCreate: onCreate, onBackToEdit: onBackToEdit, saving: saving),
          const SizedBox(width: 32),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Review & Edit',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.textPrimary(context)),
                ),
                const SizedBox(height: 4),
                Text(
                  'Review your character card. All fields are still editable before saving.',
                  style: TextStyle(color: AppColors.textTertiary(context), fontSize: 13),
                ),
                const SizedBox(height: 12),
                Text('Card type · ${d.cardMode.label}'),
                const SizedBox(height: 12),
                CreatorReviewField(
                  d.isBot ? 'Role' : d.isScenario ? 'Scene notes' : 'Description', d.descriptionController, maxLines: 4),
                CreatorReviewField(
                  d.isScenario ? 'Narration style' : 'Personality', d.personalityController, maxLines: 3),
                CreatorReviewField(
                  d.isBot ? 'Scope' : d.isScenario ? 'Setting' : 'Scenario', d.scenarioController,
                  help: d.isBot ? botScopeHelp : d.isScenario ? scenarioSettingHelp : null,
                  maxLines: 3,
                ),
                if (d.isBot)
                  CreatorReviewField(
                    'Behavior instructions',
                    d.behaviorController,
                    help: botInstructionsHelp, maxLines: 3),
                if (d.isScenario)
                  CreatorReviewField(
                    'Facilitation rules',
                    d.facilitationController,
                    help: scenarioRulesHelp, maxLines: 3),
                CreatorReviewField(
                  (d.isScenario || d.isBot) ? 'Opening message' : 'First Message', d.firstMessageController,
                  help: d.isBot ? botOpeningHelp : d.isScenario ? scenarioOpeningHelp : null, maxLines: 5),
                if (d.isBot)
                  ListenableBuilder(
                    listenable: Listenable.merge([
                      d.nameController,
                      d.firstMessageController,
                      ...d.altGreetingControllers,
                    ]),
                    builder: (context, _) {
                      final opening = [
                        d.firstMessageController.text,
                        ...d.altGreetingControllers.map((controller) => controller.text),
                      ].where((text) => text.trim().isNotEmpty).firstOrNull;
                      if (opening == null) {
                        return const SizedBox.shrink();
                      }
                      final user = context.watch<UserPersonaService?>()?.persona.name ?? 'User';
                      final preview = MacroResolver().resolveOpening(
                        opening,
                        character: d.nameController.text.trim(),
                        user: user,
                      );
                      return ExpansionTile(
                        title: const Text('Opening preview'),
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(d.nameController.text),
                                const SizedBox(height: 4),
                                StyledChatMessage(
                                  text: preview,
                                  isUser: false,
                                  plainProse: true,
                                  onPage: true,
                                  externalImagesAllowed: false,
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    }),
                if (d.isScenario || d.exampleDialogueController.text.isNotEmpty) CreatorReviewField(
                    (d.isScenario || d.isBot) ? 'Reply examples' : 'Example Dialogue', d.exampleDialogueController, maxLines: 4),
                if (d.isScenario || d.systemPromptController.text.isNotEmpty) CreatorReviewField('System Prompt', d.systemPromptController, maxLines: 3),
                if (d.isScenario || d.postHistoryController.text.isNotEmpty) CreatorReviewField('Post-History Instructions', d.postHistoryController, maxLines: 3),

                if (d.isBot)
                  Row(
                    children: [
                      const CreatorInputLabel('Alternate Greetings', required: false),
                      const SizedBox(width: 12),
                      TextButton.icon(
                        onPressed: () {
                          d.addAltGreeting();
                          onChanged();
                        },
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Add Greeting'),
                      ),
                    ],
                  ),
                ...d.altGreetingControllers.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final field = CreatorReviewField(
                    d.isBot ? 'Alternate greeting ${idx + 1}' : 'Alt Greeting ${idx + 1}',
                    entry.value,
                    maxLines: 3,
                  );
                  return Column(
                    key: ObjectKey(entry.value),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (d.isBot)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: field),
                            IconButton(
                              onPressed: () {
                                d.removeAltGreeting(idx);
                                onChanged();
                              },
                              icon: const Icon(Icons.remove_circle_outline),
                              tooltip: 'Remove greeting ${idx + 1}',
                            ),
                          ],
                        )
                      else
                        field,
                      if (!d.isScenario) GreetingSeedForm(
                        seed: d.altGreetingSeedAt(idx),
                        showNeeds: true,
                        showInventory: true,
                        onChanged: (next) {
                          d.setAltGreetingSeed(idx, next);
                          onChanged();
                        },
                      ),
                    ],
                  );
                }),

                if (d.lorebookEntries.isNotEmpty) ...[
                  Divider(color: AppColors.borderOf(context), height: 32),
                  Row(
                    children: [
                      Icon(Icons.menu_book, color: AppColors.formAccentOf(context), size: 18),
                      const SizedBox(width: 8),
                      Text(
                        'Lorebook Entries',
                        style: TextStyle(color: AppColors.formAccentOf(context), fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                      const Spacer(),
                      Text('${d.lorebookEntries.length} entries', style: TextStyle(color: AppColors.textTertiary(context), fontSize: 11)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ...d.lorebookEntries.map(
                    (entry) => Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.cardOf(context),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.formAccentOf(context).withValues(alpha: 0.2)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entry.displayName,
                            style: TextStyle(color: AppColors.textPrimary(context), fontSize: 13, fontWeight: FontWeight.bold),
                          ),
                          if (entry.key.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text('Keys: ${entry.key}', style: TextStyle(color: AppColors.formAccentOf(context), fontSize: 11)),
                          ],
                          if (entry.content.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(entry.content, style: TextStyle(color: AppColors.textSecondary(context), fontSize: 12, height: 1.4)),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
