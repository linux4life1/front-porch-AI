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

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:front_porch_ai/services/chat/scenario_opening.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/chat/chat.dart' show Pockets;
import 'package:front_porch_ai/services/character_store/character_editor_write.dart';

import 'package:front_porch_ai/models/zonos_accent.dart';
import 'create_character_draft.dart';

FrontPorchExtensions extensionsForManualDraft(CreateCharacterDraft draft) {
  final fpExt = FrontPorchExtensions(
    realismEnabled: draft.realismEnabled,
    shortTermBond: draft.realismShortTermBond,
    longTermBond: draft.realismLongTermBond,
    trustLevel: draft.realismTrustLevel,
    dayCount: draft.realismDayCount,
    timeOfDay: draft.realismTimeOfDay,
    storyStartDate: draft.realismStoryStartDate,
    storyStartTime: draft.realismStoryStartTime,
    characterEmotion: draft.realismEmotion,
    emotionIntensity: draft.realismEmotionIntensity,
    nsfwCooldownEnabled: draft.realismNsfwCooldown,
    passageOfTimeEnabled: true, // default on; user can toggle later
    chaosModeEnabled: draft.realismChaosMode,
    afterglowEnabled: draft.realismAfterglow,
    needsSimEnabled: draft.realismNeedsSim,
    pocketsEnabled: draft.realismPocketsEnabled,
    enjoysLowHygiene: draft.realismEnjoysLowHygiene,
    ambitions: draft.realismAmbitions,
    traitKit: draft.realismTraitKit,
    boonsBogiesChoice: draft.realismBoonsBogiesChoice,
    planLines: draft.realismPlanLines,
    occupation: draft.realismOccupation,
    occupationBrief: draft.realismOccupationBrief,
    hours: draft.realismHours,
    workDays: draft.realismWorkDays,
    birthday: draft.realismBirthday,
    likes: draft.realismLikes,
    dislikes: draft.realismDislikes,
    intimateInto: draft.realismIntimateInto,
    intimateNotInto: draft.realismIntimateNotInto,
    recovery: draft.realismRecovery,
    inventory: Pockets.cardJsonFrom(worn: draft.realismWorn, carrying: draft.realismCarrying),
    realismVerificationEnabled: draft.realismVerificationEnabled,
    realismVerificationMaxReprocesses: draft.realismVerificationMaxReprocesses,
    realismVerificationStrictness: draft.realismVerificationStrictness,
    realismNeedsDirectorAuthority: draft.realismNeedsDirectorAuthority,
    needsBaselineHunger: draft.needsBaselineHunger,
    needsBaselineBladder: draft.needsBaselineBladder,
    needsBaselineEnergy: draft.needsBaselineEnergy,
    needsBaselineSocial: draft.needsBaselineSocial,
    needsBaselineFun: draft.needsBaselineFun,
    needsBaselineHygiene: draft.needsBaselineHygiene,
    needsBaselineComfort: draft.needsBaselineComfort,
    needsPace: draft.needsPace,
    needsOff: draft.needsOff,
    greetingSeeds: compactGreetingPairs([for (final c in draft.altGreetingControllers) c.text], draft.altGreetingSeeds).seeds,
  );
  fpExt.ensureStableId();
  return fpExt;
}

class CreateCharacterSaver {
  const CreateCharacterSaver({required this.repo, required this.storage});

  final CharacterRepository repo;
  final StorageService storage;

  Future<CharacterCard> save(CreateCharacterDraft draft, String name) async {
    final pending = draft.voiceForSave;
    final proposed = _buildCard(draft, name);
    final portraitPath = draft.portraitSourcePath;
    if (pending == null) return _persist(proposed, portraitPath: portraitPath);

    // Freeze the card and the portrait input before publication can suspend.
    final card = detachedCharacterForEditorSave(proposed);
    final fields = draft.fingerprint();
    final pixels = await readOptionalEditorPortrait(portraitPath);
    final portraitDigest = pixels == null ? null : sha256.convert(pixels).toString();
    final saved = await pending.save(
      (voice) {
        card.ttsVoice = voice;
        return _persist(card, portraitBytes: pixels);
      },
      saved: (_) => true,
      createIntent: jsonEncode([name, fields, portraitDigest]),
      replay: (receipt) async {
        final card = await repo.getActiveCharacterCardById(receipt.id);
        if (card == null) throw StateError('The saved character no longer exists.');
        return card;
      },
    );
    if (identical(draft.pendingVoice, pending)) draft.replacePendingVoice(null);
    return saved;
  }

  CharacterCard _buildCard(CreateCharacterDraft draft, String name) {
    final fpExt = extensionsForManualDraft(draft);

    final card = CharacterCard(
      name: name,
      ttsVoice: draft.ttsVoice.isEmpty ? null : draft.ttsVoice,
      description: draft.descriptionController.text,
      personality: draft.personalityController.text,
      scenario: draft.scenarioController.text,
      firstMessage: draft.firstMessageController.text,
      mesExample: draft.exampleDialogueController.text,
      systemPrompt: draft.systemPromptController.text,
      postHistoryInstructions: draft.postHistoryController.text,
      alternateGreetings: compactGreetingPairs([for (final c in draft.altGreetingControllers) c.text], draft.altGreetingSeeds).greetings,
      tags: List.from(draft.tags),
      lorebook: draft.lorebookEntries.isNotEmpty ? Lorebook(entries: List.from(draft.lorebookEntries)) : null,
      frontPorchExtensions: fpExt,
    );

    if (draft.zonosAccent != null) card.zonosAccent = draft.zonosAccent;
    if (draft.isScenario) {
      card.voiceCast = draft.voiceCast;
      pruneCastOpening(card);
    }
    card.setCardMode(draft.cardMode, draft.isBot ? draft.behaviorController.text : draft.facilitationController.text);
    return card;
  }

  Future<CharacterCard> _persist(CharacterCard card, {String? portraitPath, Uint8List? portraitBytes}) async {
    final charDir = storage.charactersDir;
    final dirExists = charDir.existsSync(); // io-ok: save action
    if (!dirExists) charDir.createSync(recursive: true); // io-ok: save action
    final epoch = DateTime.now().millisecondsSinceEpoch;
    final safeName = card.name.replaceAll(RegExp(r'[^\w\s]'), '').replaceAll(' ', '_');
    final imagePath = p.join(charDir.path, '${safeName}_$epoch.png');
    card.imagePath = imagePath;
    await repo.saveNewCharacter(card, portraitPath, portraitBytes: portraitBytes);
    final fpExt = card.frontPorchExtensions!;
    debugPrint(
      '[CreateCharacter] Saved PNG with extensions: '
      'realism=${fpExt.realismEnabled}, bond=${fpExt.shortTermBond}, '
      'trust=${fpExt.trustLevel}, emotion=${fpExt.characterEmotion}',
    );

    return card;
  }
}
