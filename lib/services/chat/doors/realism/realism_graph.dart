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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/controls/controls_door.dart';
import 'package:front_porch_ai/services/chat/doors/realism/chat_lore.dart';
import 'package:front_porch_ai/services/chat/doors/realism/chat_places.dart';
import 'package:front_porch_ai/services/chat/doors/realism/chat_weather.dart';
import 'package:front_porch_ai/services/chat/doors/realism/core_wiring.dart';
import 'package:front_porch_ai/services/chat/doors/realism/eval_transport.dart';
import 'package:front_porch_ai/services/chat/doors/realism/eval_wiring.dart';
import 'package:front_porch_ai/services/chat/doors/realism/injection_wiring.dart';
import 'package:front_porch_ai/services/chat/doors/realism/judge_wiring.dart';
import 'package:front_porch_ai/services/chat/doors/realism/memory_wiring.dart';
import 'package:front_porch_ai/services/chat/doors/realism/needs_seeds.dart';
import 'package:front_porch_ai/services/chat/doors/realism/milestone_surface.dart';
import 'package:front_porch_ai/services/chat/growth_kit_additions.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_deps.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_restores.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_state.dart';
import 'package:front_porch_ai/services/chat/doors/realism/regen_baseline.dart';
import 'package:front_porch_ai/services/chat/doors/realism/relationship_wiring.dart';
import 'package:front_porch_ai/services/chat/doors/realism/scalar_carries.dart';
import 'package:front_porch_ai/services/chat/doors/realism/today_planner.dart';
import 'package:front_porch_ai/services/chat/llm_lanes.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/prompt_injection.dart';
import 'package:front_porch_ai/utils/utils.dart';

export 'package:front_porch_ai/services/chat/doors/realism/chat_lore.dart';
export 'package:front_porch_ai/services/chat/doors/realism/core_wiring.dart';
export 'package:front_porch_ai/services/chat/doors/realism/eval_wiring.dart';
export 'package:front_porch_ai/services/chat/doors/realism/injection_wiring.dart';
export 'package:front_porch_ai/services/chat/doors/realism/judge_wiring.dart';
export 'package:front_porch_ai/services/chat/doors/realism/memory_wiring.dart';
export 'package:front_porch_ai/services/chat/doors/realism/relationship_wiring.dart';
export 'package:front_porch_ai/services/chat/doors/realism/chat_places.dart';
export 'package:front_porch_ai/services/chat/doors/realism/chat_weather.dart';
export 'package:front_porch_ai/services/chat/doors/realism/eval_transport.dart';
export 'package:front_porch_ai/services/chat/doors/realism/needs_seeds.dart';
export 'package:front_porch_ai/services/chat/doors/realism/realism_deps.dart';
export 'package:front_porch_ai/services/chat/doors/realism/realism_restores.dart';
export 'package:front_porch_ai/services/chat/doors/realism/realism_state.dart';
export 'package:front_porch_ai/services/chat/doors/realism/milestone_surface.dart';
export 'package:front_porch_ai/services/chat/doors/realism/regen_baseline.dart';
export 'package:front_porch_ai/services/chat/doors/realism/scalar_carries.dart';
export 'package:front_porch_ai/services/chat/doors/realism/today_planner.dart';

class RealismGraph {
  RealismGraph(this.deps);

  final RealismDeps deps;

  ChatSessionState get session => deps.session;

  ControlsDoor get controls => deps.doors.controls();

  LlmLanes get lanes => deps.services.lanes;

  final RealismRegisters registers = RealismRegisters();

  late final RealismEvalStatus evalStatus = RealismEvalStatus(deps.notify);

  Pockets? hostPockets;

  bool growthPassRunning = false;

  /// Group-presence POC: the speaking member's view of the transcript for
  /// the turn being generated. Realism helper prompts read this instead of
  /// the raw transcript so a scene the member missed cannot score them.
  /// Null outside a flagged group turn. Background memory writers (Journal,
  /// Growth, MilestoneFeed) read the full `session.messages` instead so their
  /// cursors and citation positions stay aligned with the shared chat.
  List<ChatMessage>? turnTranscript;

  late final TimeService time = buildTime();
  late final StoryClockScope clockScope = buildClockScope();
  late final StoryClockReader clockReader = StoryClockReader(clockScope);
  late final StoryClockWriter clockWriter = buildClockWriter();
  late final EpisodeCrumbMinter episodeCrumbs = buildEpisodeCrumbs();
  late final BirthdaySync birthdays = buildBirthdays();
  late final GroupRealismStore groups = buildGroups();

  late final RealismScope scope = buildScope();
  late final ChaosModeService chaos = buildChaos();
  late final NsfwService nsfw = buildNsfw();
  late final NeedsSimulation needs = buildNeeds();
  late final NeedsPass needsPass = buildNeedsPass();
  late final NeedsRewinds needsRewinds = buildNeedsRewinds();
  late final NeedsReprocess needsReprocess = buildNeedsReprocess();
  late final StandingMood standingMood = buildStandingMood();
  late final MoodRegisters mood = buildMood();
  late final RealismSnapshot snapshot = buildSnapshot();
  late final RelationshipService relationship = buildRelationship();
  late final ExpressionService expression = buildExpression();

  late final EvalTransport transport = buildTransport();
  late final ToolSupportTester toolSupportTester = buildToolSupportTester();
  late final LlmEvalEngine llmEvalEngine = buildLlmEvalEngine();
  late final RealismVerification verifier = buildVerifier();
  late final NeedsImpactEvaluator needsImpact = buildNeedsImpact();
  late final RealismEvals evals = buildEvals();
  late final ObjectiveProposal objectiveProposal = buildObjectiveProposal();
  late final CastFeelingsJudge castFeelingsJudge = buildCastFeelingsJudge();
  late final RealismJudges judges = buildJudges();
  late final RealismDance dance = buildDance();

  late final PocketsLedger pocketsLedger = buildPocketsLedger();
  late final PocketsRewinds pocketsRewinds = buildPocketsRewinds();
  late final PocketsPass pocketsPass = buildPocketsPass();
  late final ItemCardJournal itemCards = buildItemCards();
  late final ReplyFacts replyFacts = buildReplyFacts();
  late final AfterglowPass afterglow = buildAfterglow();
  late final AfterglowDesireJudge afterglowDesire = buildAfterglowDesire();

  late final JournalStore journalStore = buildJournalStore();
  late final PorchMemoryImportService porchImport = buildPorchImport();
  late final JournalReview journalReview = buildJournalReview();
  late final JournalMaintenance journalMaintenance = buildJournalMaintenance();
  late final MilestoneFeed milestoneFeed = buildMilestoneFeed();
  late final GrowthStore growthStore = buildGrowthStore();
  late final GrowthReview growthReview = buildGrowthReview();
  late final GrowthMilestones growthMilestones = GrowthMilestones(
    store: growthStore,
    getDb: deps.services.db,
  );
  late final MilestoneSurface milestoneSurface = MilestoneSurface(
    milestones: growthMilestones,
    sessionId: () => session.currentSessionId,
    userMessageCount: () => session.messages.where((m) => m.isUser).length,
    popupsOn: () => deps.services.storage.memorySettings.milestonePopupsLive,
    replyOwed: () =>
        (session.messages.isNotEmpty && session.messages.last.isUser) ||
        deps.doors.turn().isTurnBusy ||
        evalStatus.evaluating ||
        deps.doors.objectives().inObjectiveTurn,
    onDecided: () => growthDesk.refreshCache(),
    notify: deps.notify,
  );
  late final GrowthKitAdditions kitAdditions = GrowthKitAdditions(
    store: growthStore,
    getDb: deps.services.db,
    featureOn: () {
      final m = deps.services.storage.memorySettings;
      return m.characterEvolutionEnabled && m.boonsBogiesEnabled;
    },
    openSessionId: () => session.currentSessionId,
    openBbFor: (id) => controls.bbEnabledFor(id),
    refreshOpen: () async {
      await growthDesk.refreshCache();
      deps.notify();
    },
  );
  late final GrowthService growthService = buildGrowthService();
  late final GrowthDesk growthDesk = buildGrowthDesk();
  late final TimelineInvalidator timeline = buildTimeline();
  late final AmbitionService ambitions = buildAmbitions();
  late final PromiseDebtService promiseDebt = buildPromiseDebt();
  late final DreamService dreams = buildDreams();

  late final AuthorNoteBuilder authorNotes = buildAuthorNotes();
  late final RelationshipInjection relationshipInjection =
      buildRelationshipInjection();
  late final EmotionInjection emotionInjection = buildEmotionInjection();
  late final BehavioralInjection behavioralInjection =
      buildBehavioralInjection();
  late final TimeInjection timeInjection = TimeInjection(timeService: time);
  late final WeatherInjection weatherInjection = buildWeatherInjection();
  late final AmbitionInjection ambitionInjection = buildAmbitionInjection();
  late final PlanInjection planInjection = buildPlanInjection();

  late final PreferencesInjection preferencesInjection =
      buildPreferencesInjection();

  late final InventoryInjection inventoryInjection = buildInventoryInjection();
  late final PromiseDebtInjection promiseDebtInjection =
      buildPromiseDebtInjection();
  late final NsfwInjection nsfwInjection = buildNsfwInjection();
  late final ChaosInjection chaosInjection = buildChaosInjection();
  late final NeedsInjection needsInjection = buildNeedsInjection();
  late final RealismStateInjection realismStateInjection =
      buildRealismStateInjection();
  late final JournalInjection journalInjection = buildJournalInjection();

  late final ChatLore lore = ChatLore(this);

  late final ChatPlaces places = ChatPlaces(this);

  late final ChatWeather weather = ChatWeather(this);

  late final RealismRestores restores = RealismRestores(this);

  late final RegenBaseline regenBaseline = RegenBaseline(this);

  late final ScalarCarries carries = ScalarCarries(this);

  late final NeedsSeeds seeds = NeedsSeeds(this);

  late final TodayPlanner planner = TodayPlanner(this);

  bool get realismActiveThisMode =>
      controls.realismEnabled &&
      !deps.doors.cast().idle.autoResponseInProgress &&
      (session.activeGroup == null ||
          !deps.doors.entry().director.observerMode);

  bool get _seededPassageOfTime => derivedPassageOfTimeEnabled(
    porchLifeDefault:
        deps.services.storage.realismSettings.passageOfTimeDefault,
  );

  void applySeededPassageOfTime() {
    time.setPassageOfTimeEnabled(_seededPassageOfTime);
    time.markClockGateSource('porch_life');
  }

  bool pocketsEnabledFor(String characterId) =>
      deps.services.storage.realismSettings.pocketsEnabled &&
      pocketsLedger.pocketsEnabledFor(characterId);

  void setPocketsFor(String characterId, Pockets p) =>
      pocketsLedger.setPocketsFor(characterId, p);

  void seedPocketsFromCards() {
    if (!deps.services.storage.realismSettings.pocketsEnabled) return;
    pocketsLedger.seedPocketsFromCards();
  }

  void seedGroupPocketsSwitches() {
    final group = session.activeGroup;
    if (group == null) return;
    pocketsLedger.seedMemberSwitchDefaults(
      groupDefault: groupPocketsIn(group.defaultMemberRealismState),
    );
    seedGroupMemberSwitches();
  }

  void seedGroupMemberSwitches() => controls.memberSwitches.seedMissing();

  Iterable<CharacterCard> clockCast() => session.activeGroup != null
      ? session.groupCharacters
      : [session.activeCharacter].whereType<CharacterCard>();
}
