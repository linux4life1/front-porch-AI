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

import '../../dialogs/create_voice_button.dart';
import '../../widgets/warm_dialog.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:front_porch_ai/services/tts_service.dart';
import 'package:front_porch_ai/ui/widgets/character_voice_picker.dart';
import 'package:front_porch_ai/ui/widgets/zonos_accent_fields.dart';
import 'package:front_porch_ai/ui/widgets/zonos_voice_import_button.dart';
import 'package:front_porch_ai/ui/widgets/scenario_card_type_field.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

import 'create_character_draft.dart';
import 'creator_form_fields.dart';
import 'creator_wizard_chrome.dart';

class CreatorIdentityStep extends StatelessWidget {
  const CreatorIdentityStep({super.key, required this.draft, required this.onChanged, required this.onGoToStep});

  final CreateCharacterDraft draft;
  final VoidCallback onChanged;
  final ValueChanged<int> onGoToStep;

  void _addTag(String value) {
    final tag = value.trim();
    if (tag.isNotEmpty && !draft.tags.contains(tag)) {
      draft.tags.add(tag);
      onChanged();
      draft.tagController.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    Future<void> changeVoice({DesktopVoiceSelection? selection, String? voice}) async {
      if (voice != null && draft.pendingVoiceRestored && draft.voiceForSave == null) {
        draft.ttsVoice = voice;
        onChanged();
        return;
      }
      if (draft.changingVoice) {
        selection?.discard();
        return;
      }
      final previous = draft.pendingVoice;
      if (previous != null) {
        draft.changingVoice = true;
        onChanged();
        try {
          if (selection != null && draft.voiceForSave == null) {
            final replace = await showWarmDialogOf<bool>(
              context,
              builder: (dialog) => WarmDialog(
                title: 'Replace recovered voice?',
                content: Text('Replace “${previous.name}” with “${selection.name}”? Undo won’t restore the recovered voice.'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Keep recovered voice')),
                  FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Replace recovered voice')),
                ],
              ),
            );
            if (replace != true || !context.mounted || !identical(previous, draft.pendingVoice)) {
              selection.discard();
              return;
            }
          }
          if (!await confirmPendingVoiceRelease(context, previous)) {
            selection?.discard();
            return;
          }
        } finally {
          draft.changingVoice = false;
          if (context.mounted) onChanged();
        }
      }
      if (!context.mounted || !identical(previous, draft.pendingVoice)) {
        selection?.discard();
        return;
      }
      draft.replacePendingVoice(selection, alreadyReleased: true);
      if (voice != null) draft.ttsVoice = voice;
      onChanged();
    }

    return CreatorStepFrame(
      children: [
        const CreatorStepTitle('Character Identity'),
        const SizedBox(height: 8),
        const CreatorStepLead(
          'Set your character\'s name and tags. Portrait and avatars '
          'come in the final step, after your writing is safely saved.',
        ),
        const SizedBox(height: 32),

        const CreatorInputLabel('Character Name', required: true),
        const SizedBox(height: 8),
        TextFormField(
          controller: draft.nameController,
          style: TextStyle(color: AppColors.textPrimary(context), fontSize: 16),
          decoration: creatorInputDecoration(context, 'Enter character name'),
        ),
        const SizedBox(height: 24),

        ScenarioCardTypeField.all(
          mode: draft.cardMode,
          onModeChanged: (value) {
            draft.cardMode = value;
            onChanged();
          },
        ),
        const SizedBox(height: 20),

        if (context.watch<TtsService?>() case final tts?) ...[
          const CreatorInputLabel('Text-to-speech voice', required: false),
          const SizedBox(height: 8),
          if (draft.voiceForSave == null)
            CharacterVoicePicker(
              value: draft.ttsVoice,
              onChanged: (voice) => changeVoice(voice: voice),
            ),
          const SizedBox(height: 8),
          if (draft.voiceForSave == null) ZonosVoiceImportButton(onVoiceSelected: (id) => changeVoice(voice: id)),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: draft.nameController,
            builder: (context, value, _) {
              final name = value.text.trim().isEmpty ? 'New character' : value.text.trim();
              return CreateVoiceButton(
                pending: draft.voiceForSave,
                accent: draft.zonosAccent,
                characterName: name,
                voiceFor: draft.isScenario ? '$name (Scenario facilitator)' : name,
                saveAction: 'Create Character',
                onSelected: (voice) => changeVoice(selection: voice),
              );
            },
          ),
          if (draft.pendingVoice case final pending?)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${pending.name} · ${draft.voiceForSave == null ? 'Recovered voice' : 'Pending save'}'),
              subtitle: draft.pendingVoiceRestored
                  ? const Text('Re-enter any unsaved card edits before saving.')
                  : pending.undoLabel(draft.ttsVoice, 'Create Character'),
              trailing: Wrap(
                children: [
                  if (draft.voiceForSave == null)
                    TextButton(
                      onPressed: () {
                        draft.useRecoveredVoice = true;
                        onChanged();
                      },
                      child: const Text('Use recovered voice'),
                    ),
                  TextButton(onPressed: () => changeVoice(), child: Text(draft.voiceForSave == null ? 'Discard' : 'Undo')),
                ],
              ),
            ),
          if (tts.supportsZonos || draft.zonosAccent != null)
            ZonosAccentFields(
              value: draft.zonosAccent,
              voiceKey: draft.ttsVoice,
              pendingVoice: draft.voiceForSave,
              onChanged: (accent) {
                draft.zonosAccent = accent;
                onChanged();
              },
            ),
          const SizedBox(height: 20),
        ],
        const CreatorInputLabel('Tags', required: false),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ...draft.tags.map(
              (tag) => Chip(
                label: Text(tag, style: TextStyle(color: AppColors.textPrimary(context), fontSize: 12)),
                backgroundColor: AppColors.surfaceContainerOf(context),
                side: BorderSide.none,
                deleteIcon: Icon(Icons.close, size: 14, color: AppColors.iconSecondary(context)),
                onDeleted: () {
                  draft.tags.remove(tag);
                  onChanged();
                },
                visualDensity: VisualDensity.compact,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: draft.tagController,
                style: TextStyle(color: AppColors.textPrimary(context), fontSize: 14),
                decoration: creatorInputDecoration(context, 'Add a tag...'),
                onSubmitted: _addTag,
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              onPressed: () => _addTag(draft.tagController.text),
              icon: Icon(Icons.add_circle, color: AppColors.formAccentOf(context)),
              tooltip: 'Add tag',
            ),
          ],
        ),

        CreatorNavButtons(currentStep: 0, nameController: draft.nameController, onGoToStep: onGoToStep),
      ],
    );
  }
}
