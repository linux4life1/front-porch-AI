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

@Tags(['golden'])
@TestOn('linux')
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/models/lorebook.dart';
import 'package:front_porch_ai/services/character_repository.dart';
import 'package:front_porch_ai/services/image_gen_service.dart';
import 'package:front_porch_ai/services/llm_provider.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/ui/character_creator/creator_state.dart';
import 'package:front_porch_ai/ui/character_creator/steps/mode_select_step.dart';
import 'package:front_porch_ai/ui/character_creator/steps/quick_config_step.dart';
import 'package:front_porch_ai/ui/character_creator/steps/realism_step.dart';
import 'package:front_porch_ai/ui/character_creator/steps/review_step.dart';

import '../support/creator_test_support.dart';
import '../support/fakes.dart';
import '../support/golden_app.dart';

CreatorState _seedState() {
  final state = CreatorState();
  state.creatorMode = CreatorMode.quick;
  state.nameController.text = 'Aria Vale';
  state.conceptController.text = 'A lighthouse keeper who collects shipwreck tales.';
  state.realismStepEnabled = true;
  state.realismNeedsSim = true;

  final card = CharacterCard(
    name: 'Aria Vale',
    description: '{{char}} is a lighthouse keeper on a wind-scoured cape.',
    personality: 'Patient, observant, dry-humored.',
    scenario: '{{user}} climbs the tower stairs at dusk.',
    firstMessage: 'The lamp turns. "You came, {{user}}."',
    lorebook: Lorebook(
      entries: [
        LorebookEntry(key: 'lighthouse', content: 'The lamp never goes dark.'),
        LorebookEntry(key: 'storm', content: 'A wreck washed in last winter.'),
      ],
    ),
  );
  state.generatedCard = card;
  state.descController.text = card.description;
  state.personalityController.text = card.personality;
  state.scenarioController.text = card.scenario;
  state.firstMessageController.text = card.firstMessage;
  state.lorebookEntryEnabled = {0: true, 1: true};
  return state;
}

void main() {
  setupPathProviderMock();

  testWidgets('ModeSelectStep — three mode cards', (tester) async {
    final state = _seedState();
    addTearDown(state.dispose);
    await expectThemedGoldens(
      tester,
      child: SizedBox(width: 900, height: 760, child: ModeSelectStep(state: state)),
      group: 'creator_steps',
      name: 'mode_select',
      surface: const Size(940, 800),
    );
  });

  testWidgets('QuickConfigStep — concept + options form', (tester) async {
    final state = _seedState();
    addTearDown(state.dispose);
    await expectThemedGoldens(
      tester,
      child: SizedBox(
        width: 760,
        height: 1100,
        child: SingleChildScrollView(child: QuickConfigStep(state: state)),
      ),
      group: 'creator_steps',
      name: 'quick_config',
      surface: const Size(800, 1140),
    );
  });

  testWidgets('RealismStep — realism/needs form (not a no-op stub)', (tester) async {
    final state = _seedState();
    addTearDown(state.dispose);
    await expectThemedGoldens(
      tester,
      child: SizedBox(
        width: 820,
        height: 1100,
        child: SingleChildScrollView(child: RealismStep(state: state)),
      ),
      group: 'creator_steps',
      name: 'realism',
      surface: const Size(860, 1140),
    );
  });

  testWidgets('ReviewStep — generated card review', (tester) async {
    final state = _seedState();
    addTearDown(state.dispose);
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    addTearDown(storage.dispose);
    final llm = FakeLLMProvider();
    addTearDown(llm.dispose);
    final imageService = ImageGenService(storage);
    addTearDown(imageService.dispose);
    final repo = FakeCharacterRepository();
    addTearDown(repo.dispose);
    await expectThemedGoldens(
      tester,
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider<LLMProvider>.value(value: llm),
          ChangeNotifierProvider<ImageGenService>.value(value: imageService),
          ChangeNotifierProvider<StorageService>.value(value: storage),
          ChangeNotifierProvider<CharacterRepository>.value(value: repo),
        ],
        child: SizedBox(width: 900, height: 1100, child: ReviewStep(state: state)),
      ),
      group: 'creator_steps',
      name: 'review',
      surface: const Size(940, 1140),
      settle: false,
    );
  });
}
