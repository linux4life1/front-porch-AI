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
import '../../../models/zonos_accent.dart';
import '../../widgets/character_voice_picker.dart';
import '../../widgets/zonos_accent_fields.dart';
import '../../widgets/zonos_voice_import_button.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/character/trait_kit.dart';
import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/avatar_creation/avatar_generation_panel.dart';
import 'package:front_porch_ai/ui/character_creator/character_creator.dart';
import 'package:front_porch_ai/ui/character_creator/widgets/widgets.dart';
import 'package:front_porch_ai/ui/widgets/greeting_seed_form.dart';
import 'package:front_porch_ai/ui/theme/studio_colors.dart';

class ReviewStep extends StatelessWidget {
  final CreatorState state;

  const ReviewStep({
    super.key,
    required this.state,
    this.voice,
    this.accent,
    this.onAccentChanged,
    this.pendingVoice,
    this.onCreatedVoice,
    this.onVoiceSelected,
    this.onClearVoice,
    this.voiceOpenerFocus,
    this.clearVoiceFocus,
    this.ensurePortraitCardSaved,
    this.serializePortraitWrite,
  });

  final String? voice;
  final ZonosAccent? accent;
  final ValueChanged<ZonosAccent?>? onAccentChanged;
  final DesktopVoiceSelection? pendingVoice;
  final ValueChanged<DesktopVoiceSelection>? onCreatedVoice;
  final ValueChanged<String>? onVoiceSelected;
  final VoidCallback? onClearVoice;
  final FocusNode? voiceOpenerFocus;
  final FocusNode? clearVoiceFocus;
  final Future<CharacterCard?> Function()? ensurePortraitCardSaved;
  final Future<bool> Function(Future<bool> Function())? serializePortraitWrite;

  Color _accent(BuildContext context) => StudioColors.amberOf(context);

  @override
  Widget build(BuildContext context) {
    if (state.generatedCard == null) {
      return Center(
        key: const ValueKey('review-error'),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: StudioColors.badOf(context)),
            const SizedBox(height: 16),
            Text('Generation failed. The LLM did not produce valid output.', style: TextStyle(color: StudioColors.proseOf(context), fontSize: 16)),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () {
                state.generationPreview = '';
                state.currentStep = 2;
              },
              icon: const Icon(Icons.arrow_back),
              label: const Text('Try Again'),
              style: ElevatedButton.styleFrom(backgroundColor: _accent(context), foregroundColor: StudioColors.amberInkOf(context)),
            ),
          ],
        ),
      );
    }

    final card = state.generatedCard!;
    return SingleChildScrollView(
      key: const ValueKey('review'),
      padding: const EdgeInsets.all(32),
      child: _ReviewColumns(
        identity: Column(
          children: [
            AvatarGenerationPanel(
              ensureCardSaved:
                  ensurePortraitCardSaved ??
                  () async {
                    if (!context.mounted) return null;
                    return state.saveCharacterForPortrait(
                      repo: Provider.of<CharacterRepository>(context, listen: false),
                      storage: Provider.of<StorageService>(context, listen: false),
                    );
                  },
              initialPrompt: state.buildPortraitPromptSeed(),
              existingPortraitPath: state.portraitSourcePath,
              serializePortraitWrite: serializePortraitWrite,
            ),
            if (onVoiceSelected case final update?) ...[
              const SizedBox(height: 12),
              const Align(alignment: Alignment.centerLeft, child: Text('Voice')),
              if (pendingVoice == null) CharacterVoicePicker(value: voice ?? card.ttsVoice ?? '', onChanged: update),
              if (pendingVoice == null) ZonosVoiceImportButton(onVoiceSelected: update),
              if (onCreatedVoice case final change?)
                CreateVoiceButton(
                  pending: pendingVoice,
                  characterName: card.name.trim(),
                  accent: accent,
                  voiceFor: card.name.trim().isEmpty ? 'New character' : card.name.trim(),
                  saveAction: 'Save & Finish',
                  onSelected: change,
                  focusNode: voiceOpenerFocus,
                ),
              if (pendingVoice case final pending?)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${pending.name} · Pending save'),
                  subtitle: pending.undoLabel(voice ?? card.ttsVoice ?? '', 'Save & Finish'),
                  trailing: TextButton(focusNode: clearVoiceFocus, onPressed: onClearVoice, child: const Text('Undo')),
                ),
              if (onAccentChanged != null && (context.watch<TtsService?>()?.supportsZonos == true || accent != null))
                ZonosAccentFields(value: accent, voiceKey: voice ?? card.ttsVoice, pendingVoice: pendingVoice, onChanged: onAccentChanged!),
            ],
            const SizedBox(height: 16),
            Text(
              card.name,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: StudioColors.inkOf(context)),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            if (card.tags.isNotEmpty)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: card.tags
                    .map(
                      (tag) => Chip(
                        label: Text(tag, style: TextStyle(fontSize: 11, color: StudioColors.proseOf(context))),
                        backgroundColor: StudioColors.raiseOf(context),
                        side: BorderSide.none,
                        visualDensity: VisualDensity.compact,
                      ),
                    )
                    .toList(),
              ),
          ],
        ),
        details: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Review',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: StudioColors.inkOf(context)),
            ),
            const SizedBox(height: 6),
            Text(
              'Everything the creator wrote, in one place. The profile and '
              'greetings are above. Example dialogue and the lorebook take '
              'the same line of direction as the rest.',
              style: TextStyle(color: StudioColors.mutedOf(context), fontSize: 14, height: 1.5),
            ),
            const SizedBox(height: 16),
            if (TraitKitEntry.reviewLine(state.realismTraitKit) case final line?)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(line, style: TextStyle(color: StudioColors.mutedOf(context), fontSize: 14)),
              ),
            if (state.realismBoonsBogiesChoice == false)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(TraitKitEntry.newChatsOffLine, style: TextStyle(color: StudioColors.mutedOf(context), fontSize: 14)),
              ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                CreatorTextCard(title: 'Description', subtitle: 'Who they are, as the card will carry it', controller: state.descController, maxLines: 6),
                CreatorTextCard(title: 'Personality', subtitle: 'How they act and speak', controller: state.personalityController, maxLines: 4),
                CreatorTextCard(title: 'Scenario', subtitle: 'Where the first chat starts', controller: state.scenarioController),
                CreatorTextCard(title: 'First Message', subtitle: 'Opens every new chat', controller: state.firstMessageController, maxLines: 6),
                for (final (idx, alt) in state.altGreetingControllers.indexed)
                  CreatorTextCard(
                    title: 'Alternate greeting ${idx + 1}',
                    controller: alt,
                    maxLines: 4,
                    below: [
                      GreetingSeedForm(
                        seed: idx < state.greetingSeeds.length ? state.greetingSeeds[idx] : null,
                        showNeeds: true,
                        showInventory: true,
                        onChanged: (next) {
                          while (state.greetingSeeds.length <= idx) {
                            state.greetingSeeds.add(null);
                          }
                          state.greetingSeeds[idx] = next;
                          state.notify();
                        },
                      ),
                    ],
                  ),
                _dialogueCard(context),
                CreatorTextCard(title: 'System Prompt', controller: state.systemPromptController, maxLines: 4),
                ReviewLorebookSection(state: state),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _they() {
    final sex = state.sexController.text.trim().toLowerCase();
    if (RegExp(r'^(f|female|woman|girl|she)\b').hasMatch(sex)) return 'she';
    if (RegExp(r'^(m|male|man|boy|he)\b').hasMatch(sex)) return 'he';
    return 'they';
  }

  String _dialogueSubtitle() {
    final paused = state.profile.paused;
    final had = paused == null || paused.interviewTranscript.trim().isNotEmpty;
    return 'How ${_they()} answer, ${had ? 'learned from the interview' : 'straight from your settings'}';
  }

  Widget _dialogueCard(BuildContext context) {
    const kind = ReviewRewrite.dialogue;
    final r = state.review;
    final writing = r.writing(kind);
    final llm = Provider.of<LLMProvider>(context, listen: false);
    return CreatorTextCard(
      key: const ValueKey('review-dialogue'),
      title: 'Example dialogue',
      subtitle: _dialogueSubtitle(),
      controller: state.exampleDialogueController,
      boxKey: const ValueKey('review-dialogue-box'),
      maxLines: 6,
      writingText: writing ? (r.dialogueText.isEmpty ? state.exampleDialogueController.text : r.dialogueText) : null,
      caret: writing && r.dialogueText.isNotEmpty,
      status: writing ? 'Writing…' : null,
      statusAmber: true,
      below: [
        ReviewRewriteRow(
          id: 'review-dialogue',
          steer: r.dialogueSteer,
          hint: 'Steer it (optional), e.g. shorter lines, more bite',
          action: 'Regenerate',
          writing: writing,
          onRun: () => state.regenerateExampleDialogue(llmProvider: llm),
          onStop: () => state.stopReviewRewrite(kind),
          error: r.errorOf(kind),
        ),
      ],
    );
  }
}

class _ReviewColumns extends StatelessWidget {
  const _ReviewColumns({required this.identity, required this.details});

  final Widget identity;
  final Widget details;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final rail = (MediaQuery.textScalerOf(context).scale(16) * 22.5).clamp(360.0, 480.0);
      if (constraints.maxWidth < rail + 392) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [identity, const SizedBox(height: 24), details]);
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: rail, child: identity),
          const SizedBox(width: 32),
          Expanded(child: details),
        ],
      );
    },
  );
}
