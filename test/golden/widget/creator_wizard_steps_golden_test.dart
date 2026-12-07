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

// T2 batch B, row 7 — the AI character creator's wizard screens: the four
// pipeline steps (mode select, quick config, realism, review) plus the two
// streaming steps' rest/writing states and the three inline hint rows.
// test/golden/COVERAGE.md. The pre-#788 versions of these live in git history
// as four separate files (creator_steps, creator_greetings, creator_profile,
// manual_creator); this one runs on the REBUILT harness and keeps the three
// orphaned baseline group dirs — `creator_steps`, `creator_greetings`,
// `creator_profile` — so the regenerated PNGs overwrite them in place rather
// than leaving a fourth orphan set beside them (the batch A precedent).
//
// The config/realism/review steps render statically from a seeded CreatorState;
// they only reach for Provider inside button callbacks, which never fire during
// a static pump. The Review step is the exception: its avatar panel and dialogue
// card read LLMProvider, ImageGenService, StorageService and CharacterRepository
// AT BUILD, so that body supplies all four (the timer-free FakeLLMProvider and
// FakeCharacterRepository, a sync StorageService whose async init is irrelevant
// to a static render, and a real ImageGenService over that storage).
//
// Every step owns an editable field, so every body uses settle: false — a
// focused text field's blinking cursor is a perpetual ticker and pumpAndSettle
// would never return.
//
// Quality guard: every body carries its own direct matcher(s) proving the
// surface rendered — `expectThemedGoldens` lives in the harness file and the
// census cannot resolve it cross-file (test/quality/ rule Z).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/models/lorebook.dart';
import 'package:front_porch_ai/services/character_gen/character_gen.dart';
import 'package:front_porch_ai/services/character_repository.dart';
import 'package:front_porch_ai/services/chargen/chargen.dart';
import 'package:front_porch_ai/services/image_gen_service.dart';
import 'package:front_porch_ai/services/llm_provider.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/ui/character_creator/character_creator.dart';
import 'package:front_porch_ai/ui/character_creator/steps/greetings_step.dart';
import 'package:front_porch_ai/ui/character_creator/steps/mode_select_step.dart';
import 'package:front_porch_ai/ui/character_creator/steps/profile_step.dart';
import 'package:front_porch_ai/ui/character_creator/steps/quick_config_step.dart';
import 'package:front_porch_ai/ui/character_creator/steps/realism_step.dart';
import 'package:front_porch_ai/ui/character_creator/steps/review_step.dart';
import 'package:front_porch_ai/ui/character_creator/widgets/widgets.dart';

import '../support/creator_test_support.dart';
import '../support/fakes.dart';
import '../support/golden_app.dart';

/// A sync StorageService (defaults only). Its async init is irrelevant to a
/// static golden and the settings the creator reads have field defaults, so no
/// body here depends on initialized prefs (batch A precedent).
StorageService _storage() {
  SharedPreferences.setMockInitialValues({});
  return StorageService();
}

/// A deterministically seeded CreatorState with a generated card, so the
/// realism/review/greetings/profile screens render their real form (not the
/// empty/error fallback each one shows when `generatedCard` is null).
CreatorState _seedState() {
  final state = CreatorState();
  state.creatorMode = CreatorMode.quick;
  state.nameController.text = 'Aria Vale';
  state.conceptController.text =
      'A lighthouse keeper who collects shipwreck tales.';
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

/// ProfileStep is the RESUME screen for an interrupted profile generation: its
/// build returns the error fallback while `profile.paused` is null, so a paused
/// run is part of the step's contract, not decoration. Seeded with the same
/// shape the production resume path produces.
void _seedPausedRun(CreatorState state) {
  state.profile.paused = GenPausedRun(
    inputs: const GenRunInputs(name: 'Aria Vale', concept: 'A keeper.'),
    card: state.generatedCard!,
    interviewTranscript:
        'Q: What do you do all day?\nA: I keep the light.\n\n'
        'Q: What do you want most?\nA: One quiet winter.',
  );
}

/// The page wraps every step in [CreatorTheme] (fields, chips and menus take
/// the spec's look from it); the goldens do the same.
Widget _themed(Widget child) => CreatorTheme(child: child);

/// A fixed-size stage for a full-height step. The steps are scroll views with
/// a max-width column, so an unbounded height would make them overflow.
Widget _sized(Widget child, {double width = 900, double height = 1160}) =>
    _themed(SizedBox(width: width, height: height, child: child));

void main() {
  setupPathProviderMock();

  // ── The four pipeline steps ────────────────────────────────────────────────

  testWidgets('ModeSelectStep — three mode cards', (tester) async {
    final state = _seedState();
    addTearDown(state.dispose);
    await expectThemedGoldens(
      tester,
      child: _sized(ModeSelectStep(state: state), height: 760),
      group: 'creator_steps',
      name: 'mode_select',
      surface: const Size(940, 800),
      settle: false,
    );
    expect(find.byType(ModeSelectStep), findsOneWidget);
    // All three mode cards render — the step is not a placeholder.
    expect(find.text('Automated Creator'), findsOneWidget);
    expect(find.text('Guided Creator'), findsOneWidget);
    expect(find.text('Quick Create'), findsOneWidget);
  });

  testWidgets('QuickConfigStep — concept + options form', (tester) async {
    final state = _seedState();
    addTearDown(state.dispose);
    await expectThemedGoldens(
      tester,
      child: _sized(
        SingleChildScrollView(child: QuickConfigStep(state: state)),
        height: 1100,
      ),
      group: 'creator_steps',
      name: 'quick_config',
      surface: const Size(800, 1140),
      settle: false,
    );
    expect(find.byType(QuickConfigStep), findsOneWidget);
    expect(find.text('Quick Create'), findsOneWidget);
    // The seeded name and concept reached the form fields.
    expect(find.text('Aria Vale'), findsOneWidget);
    expect(
      find.textContaining('lighthouse keeper who collects'),
      findsOneWidget,
    );
  });

  testWidgets('RealismStep — realism/needs form (not a no-op stub)', (
    tester,
  ) async {
    final state = _seedState();
    addTearDown(state.dispose);
    await expectThemedGoldens(
      tester,
      child: _sized(
        SingleChildScrollView(child: RealismStep(state: state)),
        height: 1100,
      ),
      group: 'creator_steps',
      name: 'realism',
      surface: const Size(860, 1140),
      settle: false,
    );
    expect(find.byType(RealismStep), findsOneWidget);
    // The Porch Life header and its explainer are the step's real body; the
    // error fallback (generatedCard == null) is absent.
    expect(find.text('Porch Life'), findsOneWidget);
    expect(
      find.textContaining('Wardrobe, likes, the story clock'),
      findsOneWidget,
    );
    expect(find.text('Try Again'), findsNothing);
  });

  testWidgets('ReviewStep — generated card review', (tester) async {
    final state = _seedState();
    addTearDown(state.dispose);
    final storage = _storage();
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
          // The shared AvatarGenerationPanel reads storage (engine strip / model
          // slots) and the repository (gallery plumbing) at build; the
          // dialogue card reads the LLM provider at build too.
          ChangeNotifierProvider<StorageService>.value(value: storage),
          ChangeNotifierProvider<CharacterRepository>.value(value: repo),
        ],
        child: _sized(ReviewStep(state: state), height: 1100),
      ),
      group: 'creator_steps',
      name: 'review',
      surface: const Size(940, 1140),
      settle: false,
    );
    expect(find.byType(ReviewStep), findsOneWidget);
    // The generated card's own fields reached the review form.
    expect(find.text('Aria Vale'), findsOneWidget);
    expect(find.text('Description'), findsOneWidget);
    expect(find.text('First Message'), findsOneWidget);
    expect(find.text('Example dialogue'), findsOneWidget);
  });

  // ── Greetings step (#370) ──────────────────────────────────────────────────

  testWidgets('GreetingsStep — at rest, a steer typed', (tester) async {
    final state = _seedState();
    addTearDown(state.dispose);
    state.altGreetingControllers = [
      state.newGreetingBox(
        '*Rain hammers the gallery rail. {{char}} hauls you over the last rung '
        'by the collar of your coat.* "Inside, before the wind takes you."',
      ),
    ];
    state.greetings.steerFor(state.altGreetingControllers[0]).text =
        'make it a calm morning instead';
    await expectThemedGoldens(
      tester,
      child: _sized(GreetingsStep(state: state), height: 1160),
      group: 'creator_greetings',
      name: 'step',
      surface: const Size(940, 1200),
      settle: false,
    );
    expect(find.byType(GreetingsStep), findsOneWidget);
    // The seeded first message and the typed steer are both on screen.
    expect(find.textContaining('The lamp turns'), findsOneWidget);
    expect(find.textContaining('calm morning instead'), findsOneWidget);
  });

  testWidgets('GreetingsStep — alternate 1 being written', (tester) async {
    final state = _seedState();
    addTearDown(state.dispose);
    state.altGreetingControllers = [
      state.newGreetingBox('placeholder alternate'),
    ];
    // Index 1 is the first alternate (index 0 is the first message).
    state.greetings
      ..writingIndex = 1
      ..writingText =
          '*Morning light spills across the market square. {{char}} is '
          'haggling over a crate of lamp oil and waves you over without '
          'looking.* "You there.';
    await expectThemedGoldens(
      tester,
      child: _sized(GreetingsStep(state: state), height: 1160),
      group: 'creator_greetings',
      name: 'writing',
      surface: const Size(940, 1200),
      settle: false,
    );
    expect(find.byType(GreetingsStep), findsOneWidget);
    // The streaming branch shows the partial text and the stop affordance.
    expect(find.text('Alternate 1'), findsOneWidget);
    expect(find.textContaining('Morning light spills'), findsOneWidget);
    expect(find.text('Stop'), findsOneWidget);
  });

  testWidgets('OutfitHint — the first message changed', (tester) async {
    await expectThemedGoldens(
      tester,
      child: _themed(
        SizedBox(
          width: 852,
          child: OutfitHint(reading: false, onReread: () {}, onKeep: () {}),
        ),
      ),
      group: 'creator_greetings',
      name: 'outfit_hint',
      surface: const Size(900, 200),
    );
    expect(find.byType(OutfitHint), findsOneWidget);
    expect(find.text('The first message changed'), findsOneWidget);
    expect(find.text('Keep this outfit'), findsOneWidget);
  });

  // ── Profile step (#530) ────────────────────────────────────────────────────

  testWidgets('ProfileStep — at rest', (tester) async {
    final state = _seedState();
    addTearDown(state.dispose);
    _seedPausedRun(state);
    state.adoptProfileBoxes(
      '{{char}} is tall and weathered, with salt-grey braids.',
      '*Dry, patient, slow to warm.* She says "Sit by the stove" instead of hello.',
      '{{user}} climbs the tower stairs at dusk, soaked through.',
    );
    await expectThemedGoldens(
      tester,
      child: _sized(ProfileStep(state: state), height: 2200),
      group: 'creator_profile',
      name: 'step',
      surface: const Size(940, 2240),
      settle: false,
    );
    expect(find.byType(ProfileStep), findsOneWidget);
    // The adopted profile boxes render their seeded text.
    expect(find.text('Description'), findsOneWidget);
    expect(find.text('Personality'), findsOneWidget);
    expect(find.textContaining('salt-grey braids'), findsOneWidget);
  });

  testWidgets('ProfileStep — the rewrite streaming', (tester) async {
    final state = _seedState();
    addTearDown(state.dispose);
    _seedPausedRun(state);
    state.adoptProfileBoxes(
      'old description',
      'old personality',
      'old scenario',
    );
    state.profile
      ..rewriting = true
      ..stream = parseProfileStream(
        '{"description": "{{char}} is tall and storm-worn, braids gone '
        'white at the',
      );
    state.profile.steer.text = 'Does not follow the Tsundere personality type';
    await expectThemedGoldens(
      tester,
      child: _sized(ProfileStep(state: state), height: 2200),
      group: 'creator_profile',
      name: 'writing',
      surface: const Size(940, 2240),
      settle: false,
    );
    expect(find.byType(ProfileStep), findsOneWidget);
    // The streaming branch paints the partial JSON's description text; the
    // steer keeps its typed text (the field is disabled while writing, and
    // the hint that also mentions Tsundere is hidden once the field has text).
    expect(find.textContaining('storm-worn'), findsOneWidget);
    expect(find.textContaining('Tsundere'), findsWidgets);
  });

  testWidgets('ProfileHint — the profile changed', (tester) async {
    await expectThemedGoldens(
      tester,
      child: _themed(
        SizedBox(
          width: 852,
          child: ProfileHint(rewriting: false, onRewrite: () {}, onKeep: () {}),
        ),
      ),
      group: 'creator_profile',
      name: 'hint',
      surface: const Size(900, 200),
    );
    expect(find.byType(ProfileHint), findsOneWidget);
    expect(find.text('The profile changed'), findsOneWidget);
    expect(find.text('Keep them'), findsOneWidget);
  });

  testWidgets('ReviewRewriteRow — the example dialogue steer', (tester) async {
    final steer = TextEditingController(text: 'shorter lines, more bite');
    addTearDown(steer.dispose);
    await expectThemedGoldens(
      tester,
      child: _themed(
        SizedBox(
          width: 852,
          child: ReviewRewriteRow(
            id: 'review-dialogue',
            steer: steer,
            hint: 'Steer it (optional), e.g. shorter lines, more bite',
            action: 'Regenerate',
            writing: false,
            onRun: () {},
            onStop: () {},
          ),
        ),
      ),
      group: 'creator_profile',
      name: 'review_rewrite',
      surface: const Size(900, 120),
    );
    expect(find.byType(ReviewRewriteRow), findsOneWidget);
    expect(find.text('Regenerate'), findsOneWidget);
    expect(find.textContaining('shorter lines, more bite'), findsWidgets);
  });
}
