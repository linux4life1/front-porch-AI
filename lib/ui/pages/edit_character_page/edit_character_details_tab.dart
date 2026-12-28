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
import '../../dialogs/cast_voices.dart';

import 'dart:io';

import 'package:front_porch_ai/ui/widgets/zonos_accent_fields.dart';
import 'package:front_porch_ai/ui/widgets/zonos_voice_import_button.dart';

import 'package:flutter/material.dart';
import 'package:front_porch_ai/ui/widgets/bot_card_type_field.dart';
import 'package:front_porch_ai/ui/widgets/scenario_card_type_field.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/chat/chat.dart' show BirthdayMath;
import 'package:front_porch_ai/ui/pages/edit_character_page/edit_character_draft.dart';
import 'package:front_porch_ai/ui/pages/edit_character_page/edit_character_form_kit.dart';
import 'package:front_porch_ai/ui/pages/edit_character_page/editor_tags_field.dart';
import 'package:front_porch_ai/ui/pages/edit_character_page/edit_character_realism_section.dart';
import 'package:front_porch_ai/ui/pages/edit_character_page/group_member_mode.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';

File? editCharacterAvatarFile(BuildContext context, CharacterCard character) {
  try {
    final repo = Provider.of<CharacterRepository>(context, listen: false);
    final cover = repo.coverImageFileFor(character);
    if (cover != null) return cover;
  } on ProviderNotFoundException {
    /* no-op */
  }
  final img = character.imagePath;
  if (img == null || img.isEmpty) return null;
  if (p.isAbsolute(img)) return File(img);
  try {
    final storage = Provider.of<StorageService>(context, listen: false);
    return File(p.join(storage.charactersDir.path, img));
  } on ProviderNotFoundException {
    return File(img);
  }
}

class EditCharacterDetailsTab extends StatelessWidget {
  final CharacterCard character;
  final EditCharacterDraft draft;
  final VoidCallback onChanged;
  final String saveAction;

  final GroupMemberMode? member;
  final GroupMemberValues? memberValues;
  final ValueChanged<GroupMemberValues>? onMemberValuesChanged;

  final List<String> inGroups;

  const EditCharacterDetailsTab({
    super.key,
    required this.character,
    required this.draft,
    required this.onChanged,
    this.saveAction = 'Save',
    this.member,
    this.memberValues,
    this.onMemberValuesChanged,
    this.inGroups = const [],
  });

  void _edit(VoidCallback fn) {
    fn();
    onChanged();
  }

  String get _memberName {
    final typed = draft.nameController.text.trim();
    return typed.isEmpty ? character.name : typed;
  }

  @override
  Widget build(BuildContext context) {
    Future<void> changeVoice({DesktopVoiceSelection? selection, String? voice}) async {
      if (draft.changingVoice) {
        selection?.discard();
        return;
      }
      final previous = draft.pendingVoice;
      if (previous != null) {
        draft.changingVoice = true;
        onChanged();
        try {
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
      _edit(() {
        draft.replacePendingVoice(selection, alreadyReleased: true);
        if (voice != null) draft.ttsVoice = voice;
      });
    }

    final d = draft;
    final labels = _labels(d.cardMode);
    final kit = EditCharacterFormKit(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (member != null) groupMemberNotice(_memberName, member!.groupName) else characterInGroupsNote(_memberName, inGroups),
              Builder(
                builder: (context) {
                  final cover = editCharacterAvatarFile(context, character);
                  return Center(
                    child: Container(
                      width: 160,
                      height: 160,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        color: AppColors.cardOf(context),
                        border: Border.all(color: AppColors.borderOf(context).withValues(alpha: 0.45)),
                        image: cover != null ? DecorationImage(image: FileImage(cover), fit: BoxFit.cover) : null,
                      ),
                      child: cover == null
                          ? Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.person, size: 56, color: InkColors.washOf(context, 0.15, 0.15)),
                                const SizedBox(height: 4),
                                Text('No avatar', style: TextStyle(color: AppColors.textTertiary(context), fontSize: 11)),
                              ],
                            )
                          : null,
                    ),
                  );
                },
              ),
              const SizedBox(height: 20),

              CharacterStatsSection(
                characterId: character.dbId,
                wrap: (content) => Padding(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: kit.sectionCard(
                    icon: Icons.insights_outlined,
                    title: 'Your chats together',
                    color: AppColors.porchAmberOf(context),
                    children: [content],
                  ),
                ),
              ),

              kit.sectionCard(
                icon: Icons.badge_outlined,
                title: 'Identity',
                color: AppColors.formAccentOf(context),
                children: [
                  kit.styledField(controller: d.nameController, label: 'Name'),
                  const SizedBox(height: 16),
                  ScenarioCardTypeField.all(
                    mode: d.cardMode,
                    onModeChanged: (value) {
                      d.cardMode = value;
                      d.updateTokenCount();
                      onChanged();
                    },
                  ),
                  if (!character.hasUnsupportedCardMode) ...[
                    const SizedBox(height: 6),
                    Text(_conversionHelp(character.cardMode, d.cardMode), style: TextStyle(color: AppColors.textSecondary(context), fontSize: 13)),
                    if (!d.isBot && d.behaviorController.text.trim().isNotEmpty)
                      _keepOption(context, 'Keep Bot instructions', d.keepBot, (keep) => d.keepBot = keep),
                    if (!d.isScenario && d.facilitationController.text.trim().isNotEmpty)
                      _keepOption(context, 'Keep Scenario rules', d.keepScenario, (keep) => d.keepScenario = keep),
                  ],
                  if (member != null) const Text(botGroupScopeHelp),
                  const SizedBox(height: 16),
                  if (member == null) ...[
                    kit.styledField(controller: d.titleController, label: 'Title', hint: kCardTitleHint),
                    const SizedBox(height: 6),
                    Text(kCardTitleHelp, style: TextStyle(color: AppColors.textTertiary(context), fontSize: 11)),
                    const SizedBox(height: 16),
                  ],
                  EditorTagsField(tags: d.tags, controller: d.tagController, onChanged: onChanged),
                ],
              ),
              const SizedBox(height: 20),

              kit.sectionCard(
                icon: Icons.record_voice_over_outlined,
                title: 'Voice',
                color: AppColors.porchAmberOf(context),
                children: [
                  kit.fieldLabel('Text-to-speech voice'),
                  const SizedBox(height: 8),
                  if (d.pendingVoice == null)
                    CharacterVoicePicker(
                      value: d.ttsVoice,
                      onChanged: (voice) => changeVoice(voice: voice),
                    ),
                  if (d.pendingVoice == null) ZonosVoiceImportButton(onVoiceSelected: (id) => changeVoice(voice: id)),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: d.nameController,
                    builder: (context, _, _) => CreateVoiceButton(
                      characterName: d.nameController.text.trim(),
                      recovered: d.pendingVoiceRestored ? d.pendingVoice : null,
                      pending: d.pendingVoice,
                      accent: d.zonosAccent,
                      saveAction: saveAction,
                      voiceFor: member != null
                          ? '$_memberName in ${member!.groupName}'
                          : d.isScenario
                          ? '$_memberName (Scenario facilitator)'
                          : _memberName,
                      onSelected: (voice) => changeVoice(selection: voice),
                    ),
                  ),
                  if (d.pendingVoice case final pending?)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${pending.name} · Pending save'),
                      subtitle: d.pendingVoiceRestored
                          ? const Text('Re-enter any unsaved card edits before saving.')
                          : pending.undoLabel(d.ttsVoice, saveAction),
                      trailing: TextButton(onPressed: () => changeVoice(), child: const Text('Undo')),
                    ),
                  if (d.zonosAccent != null || context.watch<TtsService?>()?.supportsZonos == true) ...[
                    const SizedBox(height: 8),
                    ZonosAccentFields(
                      value: d.zonosAccent,
                      voiceKey: d.ttsVoice,
                      pendingVoice: d.pendingVoice,
                      onChanged: (value) => _edit(() {
                        d.zonosAccent = value;
                        d.zonosAccentChanged = true;
                      }),
                    ),
                  ],
                  const SizedBox(height: 6),
                  if (d.isScenario)
                    CastEditorButton(
                      cast: d.voiceCast,
                      opening: d.firstMessageController,
                      name: d.nameController,
                      setting: d.scenarioController,
                      description: d.descriptionController,
                      personality: d.personalityController,
                      narrator: d.ttsVoice,
                      accent: d.zonosAccent,
                      onChanged: (value) => _edit(() => d.voiceCast = value),
                    ),
                  if (d.pendingVoice == null && !d.ttsVoice.startsWith('zonos-ref-'))
                    Text(
                      d.ttsVoice.isEmpty
                          ? 'Following the voice set in Settings → '
                                'Text-to-Speech. Pick one here to give '
                                '${d.nameController.text.trim().isEmpty ? 'this character' : d.nameController.text.trim()} '
                                'their own voice instead.'
                          : 'This character speaks in their own voice — the '
                                'Settings voice does not apply to them. Choose '
                                '"Use the global voice" to follow Settings again.',
                      style: TextStyle(color: AppColors.textTertiary(context), fontSize: 11),
                    ),
                ],
              ),
              const SizedBox(height: 20),

              kit.sectionCard(
                icon: Icons.psychology_outlined,
                title: 'Personality & World',
                color: AppColors.porchHoneyOf(context),
                children: [
                  kit.expandableField(
                    controller: d.descriptionController,
                    label: labels.description,
                    maxLines: 4,
                    hint: d.isBot
                        ? 'For example, a study coach who helps plan practice.'
                        : d.isScenario
                        ? 'World and incidental cast notes...'
                        : 'Physical appearance, backstory, key traits...',
                  ),
                  const SizedBox(height: 16),
                  kit.expandableField(
                    controller: d.personalityController,
                    label: labels.personality,
                    maxLines: 3,
                    hint: d.isBot
                        ? 'Tone, habits, and speaking style...'
                        : d.isScenario
                        ? 'Voice, tense, and text format...'
                        : 'How they act, speak, think...',
                  ),
                  const SizedBox(height: 16),
                  kit.expandableField(
                    controller: d.scenarioController,
                    label: labels.scenario,
                    maxLines: 3,
                    hint: 'The setting, situation, or context...',
                    help: d.isBot
                        ? botScopeHelp
                        : d.isScenario
                        ? scenarioSettingHelp
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: 20),

              if (d.isBot)
                kit.styledField(
                  controller: d.behaviorController,
                  label: 'Behavior instructions',
                  maxLines: 3,
                  hint: 'For example, ask one question at a time.',
                  help: botInstructionsHelp,
                ),
              if (d.isScenario)
                kit.styledField(
                  controller: d.facilitationController,
                  label: 'Facilitation rules',
                  maxLines: 3,
                  hint: 'How to run the scene...',
                  help: scenarioRulesHelp,
                ),

              kit.sectionCard(
                icon: Icons.settings_suggest_outlined,
                title: 'Advanced Prompts',
                color: AppColors.textTertiary(context),
                collapsed: true,
                children: [
                  kit.expandableField(
                    controller: d.systemPromptController,
                    label: 'System Prompt',
                    maxLines: 4,
                    hint: 'Custom system prompt for this character...',
                  ),
                  const SizedBox(height: 16),
                  kit.expandableField(
                    controller: d.postHistoryController,
                    label: 'Post-History Instructions',
                    maxLines: 3,
                    hint: 'Injected after chat history (jailbreak/reminder)...',
                  ),
                ],
              ),
              const SizedBox(height: 20),

              IdentityChipLists(
                ambitions: d.ambitions,
                onAmbitionsChanged: (v) => _edit(() => d.ambitions = v),
                traitKitEditor: TraitKitEditor(
                  values: d.traitKit,
                  onChanged: (v) => _edit(() => d.traitKit = v),
                  newChatEnabled: d.boonsBogiesChoice ?? true,
                  onNewChatEnabledChanged: (on) => _edit(() => d.boonsBogiesChoice = on),
                ),
                planLines: d.planLines,
                onPlanLinesChanged: (v) => _edit(() => d.planLines = v),
                occupation: d.occupation,
                onOccupationChanged: (v) => _edit(() => d.occupation = v),
                occupationBrief: d.occupationBrief,
                onOccupationBriefChanged: (v) => _edit(() => d.occupationBrief = v),
                hours: d.hours,
                onHoursChanged: (v) => _edit(() => d.hours = v),
                workDays: d.workDays,
                onWorkDaysChanged: (v) => _edit(() => d.workDays = v),
                birthday: d.birthday,
                onBirthdayChanged: (v) => _edit(() => d.birthday = v),
                birthdayAgeAsOf: BirthdayMath.ageAsOfStory(d.realismStoryStartDate),
                likes: d.likes,
                onLikesChanged: (v) => _edit(() => d.likes = v),
                dislikes: d.dislikes,
                onDislikesChanged: (v) => _edit(() => d.dislikes = v),
                intimateInto: d.intimateInto,
                onIntimateIntoChanged: (v) => _edit(() => d.intimateInto = v),
                intimateNotInto: d.intimateNotInto,
                onIntimateNotIntoChanged: (v) => _edit(() => d.intimateNotInto = v),
                showIntimate: adultThemesEnabledOf(context),
                worn: d.worn,
                onWornChanged: (v) => _edit(() => d.worn = v),
                carrying: d.carrying,
                onCarryingChanged: (v) => _edit(() => d.carrying = v),
                pocketsEnabled: d.realismPocketsEnabled,
                onPocketsEnabledChanged: (v) => _edit(() {
                  d.realismPocketsEnabled = v;
                  d.realismSettingsModified = true;
                }),
              ),

              EditCharacterRealismSection(
                draft: d,
                onChanged: onChanged,
                member: member,
                memberName: member == null ? null : _memberName,
                lite: member != null && character.isLite,
              ),

              if (member != null && memberValues != null && onMemberValuesChanged != null) ...[
                const SizedBox(height: 20),
                GroupMemberSection(mode: member!, memberName: _memberName, values: memberValues!, onChanged: onMemberValuesChanged!),
              ],

              const SizedBox(height: 80), // Space for token badge
            ],
          ),
        ),
      ),
    );
  }

  Widget _keepOption(BuildContext context, String label, bool keep, ValueChanged<bool> change) => CheckboxListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label, style: Theme.of(context).textTheme.bodyMedium),
    subtitle: Text(keep ? 'Included in exports. Used only when you switch back.' : 'Saving will remove these instructions from the card.'),
    value: keep,
    onChanged: (value) => _edit(() => change(value == true)),
  );
}

({String description, String personality, String scenario}) _labels(CardMode mode) => switch (mode) {
  CardMode.bot => (description: 'Role', personality: 'Personality', scenario: 'Scope'),
  CardMode.scenario => (description: 'Scene notes', personality: 'Narration style', scenario: 'Setting'),
  _ => (description: 'Description', personality: 'Personality', scenario: 'Scenario'),
};

String _conversionHelp(CardMode from, CardMode to) {
  if (from == to) {
    return switch (from) {
      CardMode.scenario => scenarioNewChatHelp,
      CardMode.bot => botNewChatHelp,
      _ => 'Choose Bot or Scenario to convert this card for new chats. You can switch back here.',
    };
  }
  final before = _labels(from);
  final after = _labels(to);
  final changes = [
    '${before.description} → ${after.description}',
    if (before.personality != after.personality) '${before.personality} → ${after.personality}',
    '${before.scenario} → ${after.scenario}',
  ];
  return 'Save to convert ${from.label} to ${to.label} for new chats. '
      'Your text stays in place.\n${changes.join(' · ')}';
}
