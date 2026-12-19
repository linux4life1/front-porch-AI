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

import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/models/zonos_accent.dart';
import 'package:front_porch_ai/services/character_store/character_editor_write.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/chat/chat.dart' show Pockets;
import 'package:front_porch_ai/ui/character_creator/creator_profile.dart';
import 'package:front_porch_ai/ui/character_creator/creator_state.dart';
import 'package:front_porch_ai/ui/character_creator/creator_state_engine.core.dart';

import 'package:front_porch_ai/ui/character_creator/creator_state_engine.greetings.dart';
import 'package:front_porch_ai/ui/character_creator/creator_state_engine.modes.dart';
import 'package:front_porch_ai/ui/character_creator/creator_state_engine.profile.dart';
import 'package:front_porch_ai/ui/character_creator/creator_state_engine.review.dart';
import 'package:front_porch_ai/ui/character_creator/creator_state_engine.tools.dart';

extension CreatorEngine on CreatorState {
  Future<void> generateFromMode({required LLMProvider llmProvider, required StorageService storage, required UserPersonaService personaService}) {
    final modes = CreatorModeAssemblers(this);
    switch (creatorMode) {
      case CreatorMode.quick:
        return modes.quick(llmProvider, storage, personaService);
      case CreatorMode.guided:
        return modes.guided(llmProvider, storage, personaService);
      case CreatorMode.automated:
        return modes.automated(llmProvider, storage, personaService);
    }
  }

  Future<void> continueGeneration({required LLMProvider llmProvider}) => CreatorGenerationCore(this).continueGeneration(llmProvider);

  Future<void> rewriteProfile({required LLMProvider llmProvider}) => CreatorProfileWriter(this).rewriteProfile(llmProvider: llmProvider);

  void stopProfile() => CreatorProfileWriter(this).stopProfile();

  Future<void> rereadFacts({required LLMProvider llmProvider}) => CreatorProfileWriter(this).rereadFacts(llmProvider: llmProvider);

  Future<void> regenerateExampleDialogue({required LLMProvider llmProvider}) => CreatorReviewRewriter(this).regenerateExampleDialogue(llmProvider: llmProvider);

  Future<void> rewriteLorebook({required LLMProvider llmProvider}) => CreatorReviewRewriter(this).rewriteLorebook(llmProvider: llmProvider);

  void stopReviewRewrite(ReviewRewrite kind) => CreatorReviewRewriter(this).stop(kind);

  Future<String?> expandNarrative({required LLMProvider llmProvider, required StorageService storage}) =>
      CreatorFieldTools(this).expandNarrative(llmProvider: llmProvider, storage: storage);

  Future<void> randomizeName({required LLMProvider llmProvider, required StorageService storage}) =>
      CreatorFieldTools(this).randomizeName(llmProvider: llmProvider, storage: storage);

  Future<void> randomizeConcept({required LLMProvider llmProvider, required StorageService storage}) =>
      CreatorFieldTools(this).randomizeConcept(llmProvider: llmProvider, storage: storage);

  Future<void> regenerateGreeting({required LLMProvider llmProvider, required int index}) =>
      CreatorGreetingWriter(this).regenerateGreeting(llmProvider: llmProvider, index: index);

  Future<void> addGreeting({required LLMProvider llmProvider}) => CreatorGreetingWriter(this).addGreeting(llmProvider: llmProvider);

  void deleteAlternate(int index) => CreatorGreetingWriter(this).deleteAlternate(index);

  void stopGreeting() => CreatorGreetingWriter(this).stopGreeting();

  Future<void> rereadOutfit({required LLMProvider llmProvider}) => CreatorGreetingWriter(this).rereadOutfit(llmProvider: llmProvider);

  void keepOutfit() => CreatorGreetingWriter(this).keepOutfit();

  Future<void> rewriteAllGreetings({required LLMProvider llmProvider}) => CreatorGreetingWriter(this).rewriteAll(llmProvider: llmProvider);

  void keepGreetings() => CreatorGreetingWriter(this).keepGreetings();

  CharacterCard prepareCharacterForSave(CharacterCard original, {bool detach = false}) {
    final card = detach ? detachedCharacterForEditorSave(original) : original;
    card.description = descController.text;
    card.personality = personalityController.text;
    card.scenario = scenarioController.text;
    card.firstMessage = firstMessageController.text;
    card.mesExample = exampleDialogueController.text;
    card.systemPrompt = systemPromptController.text;
    final greetingPairs = compactGreetingPairs([for (final c in altGreetingControllers) c.text], greetingSeeds);
    card.alternateGreetings = greetingPairs.greetings;

    final fpExt = FrontPorchExtensions(
      realismEnabled: realismStepEnabled,
      shortTermBond: realismShortTermBond,
      longTermBond: realismLongTermBond,
      trustLevel: realismTrustLevel,
      dayCount: realismDayCount,
      timeOfDay: realismTimeOfDay,
      storyStartDate: realismStoryStartDate,
      storyStartTime: realismStoryStartTime,
      characterEmotion: realismEmotion,
      emotionIntensity: realismEmotionIntensity,
      afterglowEnabled: realismAfterglow,
      chaosModeEnabled: realismChaosMode,
      needsSimEnabled: realismNeedsSim,
      pocketsEnabled: realismPocketsEnabled,
      enjoysLowHygiene: realismEnjoysLowHygiene,
      ambitions: realismAmbitions,
      traitKit: realismTraitKit,
      boonsBogiesChoice: realismBoonsBogiesChoice,
      planLines: realismPlanLines,
      currentTask: realismCurrentTask,
      occupation: realismOccupation,
      occupationBrief: realismOccupationBrief,
      hours: realismHours,
      workDays: realismWorkDays,
      birthday: realismBirthday,
      likes: realismLikes,
      dislikes: realismDislikes,
      intimateInto: realismIntimateInto,
      intimateNotInto: realismIntimateNotInto,
      sex: normalizeCharacterSex(sexController.text),
      recovery: realismRecovery,
      inventory: Pockets.cardJsonFrom(worn: realismWorn, carrying: realismCarrying),
      realismVerificationEnabled: realismVerificationEnabled,
      realismVerificationMaxReprocesses: realismVerificationMaxReprocesses,
      realismVerificationStrictness: realismVerificationStrictness,
      realismNeedsDirectorAuthority: realismNeedsDirectorAuthority,
      needsBaselineHunger: needsBaselineHunger,
      needsBaselineBladder: needsBaselineBladder,
      needsBaselineEnergy: needsBaselineEnergy,
      needsBaselineSocial: needsBaselineSocial,
      needsBaselineFun: needsBaselineFun,
      needsBaselineHygiene: needsBaselineHygiene,
      needsBaselineComfort: needsBaselineComfort,
      needsPace: needsPace,
      needsOff: needsOff,
      greetingSeeds: greetingPairs.seeds,
    );
    final prior = card.frontPorchExtensions;
    fpExt.stableId = prior?.stableId;
    fpExt.favoriteAvatarId = prior?.favoriteAvatarId;
    fpExt.ensureStableId();
    card.frontPorchExtensions = fpExt;

    final paused = profile.paused;
    if (paused != null) stampCreatorInputs(card, paused.inputs, '');

    final lore = card.lorebook;
    if (lore != null && lorebookEntryEnabled.isNotEmpty) {
      final filtered = <LorebookEntry>[];
      for (int i = 0; i < lore.entries.length; i++) {
        if (lorebookEntryEnabled[i] ?? true) filtered.add(lore.entries[i]);
      }
      card.lorebook = Lorebook(entries: filtered);
    }
    return detach ? detachedCharacterForEditorSave(card) : card;
  }

  Future<bool> saveCharacter({
    required CharacterRepository repo,
    required StorageService storage,
    String? voiceOverride,
    String? voiceBaseline,
    ({ZonosAccent? baseline})? accentEdit,
    CharacterCard? prepared,
    Uint8List? portraitBytes,
  }) async {
    final card = prepared ?? generatedCard;
    if (card == null) return false;
    final previousVoice = card.ttsVoice;
    try {
      if (prepared == null) prepareCharacterForSave(card);
      // Controllers keep the authored values when a portrait write merges
      // another editor's changes. Compare the next submission with those
      // controls, never with the merged data that was not shown to the author.
      final authored = detachedCharacterForEditorSave(card);
      if (voiceOverride != null) card.ttsVoice = voiceOverride.isEmpty ? null : voiceOverride;
      if (card.dbId == null) {
        final charDir = storage.charactersDir;
        if (!charDir.existsSync()) charDir.createSync(recursive: true);
        final epoch = DateTime.now().millisecondsSinceEpoch;
        final safeName = card.name.replaceAll(RegExp(r'[^\w\s]'), '').replaceAll(' ', '_');
        final imagePath = p.join(charDir.path, '${safeName}_$epoch.png');
        card.imagePath = imagePath;
        await repo.saveNewCharacter(card, prepared == null ? portraitSourcePath : null, portraitBytes: portraitBytes);
      } else {
        await repo.updateCharacter(
          card,
          voiceEdit: (
            original: reviewBaseline?.dbId == card.dbId ? reviewBaseline : null,
            baseline: voiceBaseline ?? previousVoice,
            useCurrent: voiceOverride == null,
            accentEdit: accentEdit,
          ),
        );
      }
      reviewBaseline = authored..dbId = card.dbId;
      await clearSavedFormPrefsAfterSave();
      return true;
    } catch (e, st) {
      card.ttsVoice = previousVoice;
      debugPrint('CharacterCreator: save failed: $e\n$st');
      engineError = 'Failed to save character: $e';
      notify();
      return false;
    }
  }

  Future<CharacterCard?> saveCharacterForPortrait({required CharacterRepository repo, required StorageService storage}) =>
      serializeCharacterEditorWrite(this, () async {
        final draft = generatedCard;
        if (draft == null) return null;
        final card = prepareCharacterForSave(draft, detach: true);
        final portrait = card.dbId == null ? await readOptionalEditorPortrait(portraitSourcePath) : null;
        if (!await saveCharacter(repo: repo, storage: storage, prepared: card, portraitBytes: portrait)) return null;
        // Keep the authored lorebook and its original entry indices on the draft.
        draft
          ..dbId = card.dbId
          ..imagePath = card.imagePath
          ..ttsVoice = card.ttsVoice
          ..rawExtensions = card.rawExtensions
          ..frontPorchExtensions = card.frontPorchExtensions;
        return card;
      });

  String buildPortraitPromptSeed() {
    final llmPrompt = imagePrompt;
    if (llmPrompt != null && llmPrompt.isNotEmpty) {
      String clean = llmPrompt;
      final charName = nameController.text.trim();
      if (charName.isNotEmpty) {
        clean = clean.replaceAll(RegExp(RegExp.escape(charName), caseSensitive: false), '').trim();
        for (final part in charName.split(RegExp(r'\s+'))) {
          if (part.length > 2) {
            clean = clean.replaceAll(RegExp('\\b${RegExp.escape(part)}\\b', caseSensitive: false), '').trim();
          }
        }
        clean = clean.replaceAll(RegExp(r',\s*,'), ',').replaceAll(RegExp(r'\s{2,}'), ' ').trim();
        if (clean.startsWith(',')) clean = clean.substring(1).trim();
      }
      return '$clean, $artStyle style';
    }
    final tags = <String>['character portrait', '$artStyle style'];
    final sex = sexController.text.trim();
    final age = ageController.text.trim();
    if (sex.isNotEmpty) tags.add(sex.toLowerCase());
    if (age.isNotEmpty) tags.add('$age years old');
    if (guidedAppearanceController.text.trim().isNotEmpty) {
      tags.add(guidedAppearanceController.text.trim());
    }
    if (guidedHairController.text.trim().isNotEmpty) {
      tags.add(guidedHairController.text.trim());
    }
    if (guidedFeaturesController.text.trim().isNotEmpty) {
      tags.add(guidedFeaturesController.text.trim());
    }
    if (guidedRaceController.text.trim().isNotEmpty) {
      tags.add(guidedRaceController.text.trim());
    }
    if (tags.length <= 4 && descController.text.trim().isNotEmpty) {
      final snippet = descController.text.trim();
      tags.add(snippet.length > 150 ? snippet.substring(0, 150) : snippet);
    }
    return tags.join(', ');
  }
}
