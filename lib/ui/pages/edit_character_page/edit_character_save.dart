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

import 'package:front_porch_ai/services/chat/scenario_opening.dart';
import 'package:front_porch_ai/models/zonos_accent.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/world_store/world_store.dart';
import 'package:front_porch_ai/services/chat/chat.dart' show Pockets;
import 'package:front_porch_ai/ui/pages/edit_character_page/edit_character_draft.dart';

List<String> _trimmed(List<String> items) => [
  for (final a in items)
    if (a.trim().isNotEmpty) a.trim(),
];

class EditCharacterCardWriter {
  final CharacterCard character;
  final EditCharacterDraft draft;

  const EditCharacterCardWriter({required this.character, required this.draft});

  ({List<String> worldIds, List<String>? loreWorldIds}) get worldFields => groupWorldFieldsToSave(
    storedWorldIds: draft.initialWorldNames,
    storedLoreWorldIds: draft.initialLoreWorldNames,
    chosen: draft.worldChoice,
    asLoaded: draft.worldsAsLoaded,
  );

  ({List<String> setting, List<String>? lore}) get addedWorlds {
    final before = {...draft.initialWorldNames, ...?draft.initialLoreWorldNames, ?draft.worldsAsLoaded.settingId, ...draft.worldsAsLoaded.loreIds};
    final f = worldFields;
    return (
      setting: [
        for (final r in f.worldIds)
          if (!before.contains(r)) r,
      ],
      lore: f.loreWorldIds == null
          ? null
          : [
              for (final r in f.loreWorldIds!)
                if (!before.contains(r)) r,
            ],
    );
  }

  void writeFields() {
    final d = draft;
    // A conflicting extension can reject the conversion. Check it before editing shared fields.
    character.saveCardType(
      d.cardMode,
      behavior: d.isBot || d.keepBot ? d.behaviorController.text : '',
      facilitation: d.isScenario || d.keepScenario ? d.facilitationController.text : '',
      keepInactiveRules: true,
    );
    character.name = d.nameController.text;
    character.title = d.titleController.text.trim();
    character.description = d.descriptionController.text;
    character.personality = d.personalityController.text;
    character.scenario = d.scenarioController.text;
    if (d.isScenario && (!d.voiceCast.empty || !character.voiceCast.empty)) character.voiceCast = d.voiceCast;
    character.firstMessage = d.firstMessageController.text;
    if (d.isScenario) pruneCastOpening(character);
    character.mesExample = d.mesExampleController.text;
    character.systemPrompt = d.systemPromptController.text;
    character.postHistoryInstructions = d.postHistoryController.text;
    final greetingPairs = compactGreetingPairs([for (final c in d.altGreetingControllers) c.text], d.altGreetingSeeds);
    character.alternateGreetings = greetingPairs.greetings;
    character.tags = List.from(d.tags);
    character.ttsVoice = d.ttsVoice.isEmpty ? null : d.ttsVoice;
    if (d.zonosAccentChanged) character.zonosAccent = d.zonosAccent;
    final worlds = worldFields;
    character.worldNames = worlds.worldIds;
    character.loreWorldNames = worlds.loreWorldIds;

    final hasIdentityContent =
        d.ambitions.isNotEmpty ||
        d.traitKit.any((e) => e.text.trim().isNotEmpty) ||
        d.planLines.isNotEmpty ||
        d.occupation.trim().isNotEmpty ||
        d.occupationBrief.trim().isNotEmpty ||
        d.hours.trim().isNotEmpty ||
        d.birthday.trim().isNotEmpty ||
        d.likes.isNotEmpty ||
        d.dislikes.isNotEmpty ||
        d.intimateInto.isNotEmpty ||
        d.intimateNotInto.isNotEmpty ||
        d.worn.isNotEmpty ||
        d.carrying.isNotEmpty;

    final hasGreetingSeeds = compactGreetingSeeds(d.altGreetingSeeds).isNotEmpty;
    if (d.realismEnabled || d.realismSettingsModified || hasIdentityContent || hasGreetingSeeds || character.frontPorchExtensions != null) {
      debugPrint('[_saveCharacter] Saving realism: enabled=${d.realismEnabled}, modified=${d.realismSettingsModified}');
      _writeExtensions(greetingPairs.seeds);
    }
  }

  void _writeExtensions(List<GreetingRealismSeed?> greetingSeeds) {
    final d = draft;
    final base = character.frontPorchExtensions ?? FrontPorchExtensions();
    character.frontPorchExtensions = base.copyWith(
      realismEnabled: d.realismEnabled,
      shortTermBond: d.realismShortTermBond,
      longTermBond: d.realismLongTermBond,
      trustLevel: d.realismTrustLevel,
      dayCount: d.realismDayCount,
      timeOfDay: d.realismTimeOfDay,
      characterEmotion: d.realismEmotion,
      emotionIntensity: d.realismEmotionIntensity,
      nsfwCooldownEnabled: d.realismNsfwCooldown,
      passageOfTimeEnabled: d.realismPassageOfTime,
      chaosModeEnabled: d.realismChaosMode,
      afterglowEnabled: d.realismAfterglow,
      startsAway: d.realismStartsAway,
      needsSimEnabled: d.realismNeedsSim == d.needsSimShownForSilent ? null : d.realismNeedsSim,
      pocketsEnabled: d.realismPocketsEnabled,
      enjoysLowHygiene: d.realismEnjoysLowHygiene,
      ambitions: _trimmed(d.ambitions),
      traitKit: TraitKitEntry.parse([for (final e in d.traitKit) e.toJson()]),
      boonsBogiesChoice: d.boonsBogiesChoice,
      planLines: _trimmed(d.planLines),
      occupation: d.occupation.trim(),
      occupationBrief: d.occupationBrief.trim(),
      hours: d.hours.trim(),
      workDays: d.workDays,
      birthday: d.birthday.trim(),
      likes: _trimmed(d.likes),
      dislikes: _trimmed(d.dislikes),
      intimateInto: _trimmed(d.intimateInto),
      intimateNotInto: _trimmed(d.intimateNotInto),
      sex: normalizeCharacterSex(d.sex),
      recovery: d.recovery,
      inventory: Pockets.cardJsonFrom(worn: d.worn, carrying: d.carrying),
      currentTask: d.realismCurrentTask,
      greetingSeeds: greetingSeeds,
      realismVerificationEnabled: d.realismVerificationEnabled,
      realismVerificationMaxReprocesses: d.realismVerificationMaxReprocesses,
      realismVerificationStrictness: d.realismVerificationStrictness,
      realismNeedsDirectorAuthority: d.realismNeedsDirectorAuthority,
      needsPace: d.needsPace,
      needsOff: d.needsOff,
      needsBaselineHunger: d.needsBaselineHunger,
      needsBaselineBladder: d.needsBaselineBladder,
      needsBaselineEnergy: d.needsBaselineEnergy,
      needsBaselineSocial: d.needsBaselineSocial,
      needsBaselineFun: d.needsBaselineFun,
      needsBaselineHygiene: d.needsBaselineHygiene,
      needsBaselineComfort: d.needsBaselineComfort,
    );
    character.frontPorchExtensions!
      ..storyStartDate = d.realismStoryStartDate
      ..storyStartTime = d.realismStoryStartTime;
    character.frontPorchExtensions!.ensureStableId();
  }

  Future<void> embedPng(StorageService storage) async {
    String? targetPngPath;
    if (character.imagePath != null && character.imagePath!.isNotEmpty) {
      final img = character.imagePath!;
      targetPngPath = p.isAbsolute(img) ? img : p.join(storage.charactersDir.path, img);
    }

    if (targetPngPath == null) {
      debugPrint('[_saveCharacter] WARNING: targetPngPath is null, skipping PNG save!');
      return;
    }
    try {
      debugPrint('[_saveCharacter] About to save PNG with extensions: ${character.frontPorchExtensions != null}');
      await V2CardService().saveCardAsPng(character, targetPngPath, targetPngPath);
      debugPrint('[_saveCharacter] PNG saved successfully for ${character.name} to $targetPngPath');

      try {
        final reloaded = await V2CardService().readCard(targetPngPath);
        if (reloaded?.frontPorchExtensions != null) {
          debugPrint('[_saveCharacter] ✓ PNG verification successful: extensions found in saved file');
        } else {
          debugPrint('[_saveCharacter] ✗ PNG verification FAILED: no extensions in saved file!');
        }
      } catch (verifyError) {
        debugPrint('[_saveCharacter] PNG verification read failed: $verifyError');
      }
    } catch (e) {
      debugPrint('Failed to embed V2 card data: $e');
    }
  }

  void writeLorebook() {
    if (character.lorebook == null) {
      character.lorebook = Lorebook(entries: draft.loreEntries);
    } else {
      character.lorebook!.entries = draft.loreEntries;
    }
  }
}
