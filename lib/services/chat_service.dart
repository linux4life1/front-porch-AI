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

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/kobold_service.dart';
import 'package:front_porch_ai/services/llm_service.dart';
import 'package:front_porch_ai/services/llm_provider.dart';
import 'package:front_porch_ai/services/user_persona_service.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/storage/settings/appearance_settings.dart';
import 'package:front_porch_ai/services/image_gen_service.dart';
import 'package:front_porch_ai/services/tts_service.dart';
import 'package:front_porch_ai/services/character_repository.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/chat_bindings.dart';
import 'package:front_porch_ai/services/chat/composer_draft_store.dart';
import 'package:front_porch_ai/services/chat/chat_lifetime.dart';
import 'package:front_porch_ai/services/chat/chat_wiring.dart';
import 'package:front_porch_ai/services/chat/doors/actions/actions_door.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';
import 'package:front_porch_ai/services/chat/doors/media/media_door.dart';
import 'package:front_porch_ai/services/chat/doors/transfer/transfer.dart';
import 'package:front_porch_ai/services/chat/doors/controls/controls_door.dart';
import 'package:front_porch_ai/utils/character_id.dart';
import 'package:front_porch_ai/services/chat/doors/objectives/objectives_door.dart';
import 'package:front_porch_ai/services/chat/doors/edits/edits_door.dart';
import 'package:front_porch_ai/services/chat/doors/entry/entry_door.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/chat/doors/turn/prompt_assembler.dart';
import 'package:front_porch_ai/services/chat/doors/turn/send_spine.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';
import 'package:front_porch_ai/services/world_repository.dart';
import 'package:front_porch_ai/services/memory_service.dart';
import 'package:front_porch_ai/database/database.dart' hide AvatarImage, World;
import 'package:front_porch_ai/services/live_gen_progress.dart';

export 'chat/realism_snapshot.dart' show kSpatialStancePreTurn, kWithUserPreTurn;
export 'chat/doors/actions/actions_api.dart';
export 'chat/doors/cast/cast_api.dart';
export 'chat/doors/media/media_api.dart';
export 'chat/doors/transfer/transfer_api.dart';
export 'chat/doors/objectives/objectives_api.dart';
export 'chat/doors/edits/edits_api.dart';
export 'chat/doors/session/session_api.dart';
export 'chat/doors/entry/entry_api.dart';
export 'chat/doors/realism/realism_api.dart';
export 'chat/planner_today_fate.dart';
export 'chat/chat_defaults.dart';
export 'chat/doors/controls/controls_api.dart';
export 'chat/doors/turn/prompt_api.dart';
export 'chat/doors/turn/turn_api.dart';
export 'chat/doors/turn/send_api.dart';

class ChatService extends ChangeNotifier {
  final KoboldService _koboldService;
  final UserPersonaService _userPersonaService;
  final StorageService _storageService;
  final WorldRepository _worldRepository;

  final _bound = BoundServices();
  late final _life = ChatLifetime(_koboldService);

  late final _session = ChatSessionState(onChatOpened: _life.chatOpened);
  late final _wiring = ChatWiring(
    kobold: _koboldService,
    personas: _userPersonaService,
    storage: _storageService,
    worlds: _worldRepository,
    bound: _bound,
    session: _session,
    life: _life,
    service: this,
    notify: notifyListeners,
  );

  late final _bindings = ChatBindings(kobold: _koboldService, storage: _storageService, bound: _bound, life: _life, wiring: _wiring, notify: notifyListeners);

  MediaDoor get mediaDoor => _wiring.mediaDoor;

  CastDoor get castDoor => _wiring.castDoor;
  ActionsDoor get actionsDoor => _wiring.actionsDoor;
  List<String> get suggestedActions => actionsDoor.suggestedActions;
  bool get isGeneratingActions => actionsDoor.isGeneratingActions;

  ObjectivesDoor get objectivesDoor => _wiring.objectivesDoor;
  Objective? get primaryObjective => objectivesDoor.primaryObjective;
  List<Objective> get secondaryObjectives => objectivesDoor.secondaryObjectives;
  ObjectiveTally get objectiveTally => objectivesDoor.objectiveTally;
  bool get isCheckingCompletion => objectivesDoor.isCheckingCompletion;
  void skipObjectiveCheck() => objectivesDoor.completion.skip();

  Future<void> addGeneratedImageMessage(String path, String prompt, {String? senderName, String? characterId}) =>
      mediaDoor.addGeneratedImageMessage(path, prompt, senderName: senderName, characterId: characterId);

  ControlsDoor get controlsDoor => _wiring.controlsDoor;

  bool get callMode => controlsDoor.callMode;
  set callMode(bool value) => controlsDoor.setCallMode(value);

  List<Objective> getObjectivesForGroupCharacter(CharacterCard character) => objectivesDoor.getObjectivesForGroupCharacter(character);

  RealismGraph get realism => _wiring.realism;
  Biome get activeChatBiome => realism.weather.activeChatBiome;

  DailyWeather? get currentWeather => realism.weather.currentWeather;

  DailyWeather? get upcomingWeather => realism.weather.upcomingWeather;

  SegmentWeather? get currentSegmentWeather => realism.weather.currentSegmentWeather;

  List<({String text, int progress})> ambitionsFor(CharacterCard card) => realism.ambitionsFor(card);

  Pockets? pocketsFor(String characterId) => realism.pocketsLedger.pocketsFor(characterId);

  bool get chatSlopCheck => _storageService.realismSettings.chatSlopCheck;
  bool get pocketsFeatureEnabled => _storageService.realismSettings.pocketsEnabled;

  String characterIdFor(CharacterCard c) => _session.characterIdFor(c);

  JournalReview get journalReview => realism.journalReview;

  JournalStore get journalStore => realism.journalStore;
  MilestoneFeed get milestoneFeed => realism.milestoneFeed;

  CharacterCard? get activeCharacter => _session.activeCharacter;
  List<ChatMessage> get messages => List.unmodifiable(_session.messages);

  bool get isGenerating => turnEngine.progress.isGenerating;
  bool get isImporting => chatImporter.isImporting;

  ChatImporter get chatImporter => _wiring.chatImporter;
  ChatPackager get chatPackager => _wiring.chatPackager;

  bool get isTurnBusy => turnEngine.isTurnBusy;
  String? get currentSessionId => _session.currentSessionId;

  String? get composerDraftOwnerId {
    final group = activeGroup;
    if (group != null) return composerDraftOwnerForGroup(group.id);
    final card = activeCharacter;
    if (card == null) return null;
    return composerDraftOwnerForCharacter(card.stableGroupId);
  }

  SendSpine get sendSpine => _wiring.sendSpine;

  TurnEngine get turnEngine => _wiring.turnEngine;
  double get generationProgress => turnEngine.progress.generationProgress;
  int get tokensGenerated => turnEngine.progress.tokensGenerated;
  int get maxTokens => turnEngine.progress.maxTokens;
  GenerationPhase get generationPhase => turnEngine.progress.generationPhase;

  double get prefillElapsedSeconds => turnEngine.progress.prefillElapsedSeconds;

  Map<String, dynamic>? get lastPerfData => turnEngine.progress.lastPerfData;

  LiveGenProgress? get activeLiveProgress => _bound.llmProvider?.activeLiveProgress ?? _koboldService.liveProgress;

  int get prefillPromptTokens => turnEngine.progress.prefillPromptTokens;

  bool get prefillMetricsAreMeasured => _bound.llmProvider?.isLocal ?? true;

  EntryDoor get entryDoor => _wiring.entryDoor;
  bool get isGroupMode => _session.groupManager?.isActive ?? false;
  GroupChat? get activeGroup => _session.groupManager?.activeGroup;
  bool get observerMode => _session.groupManager?.observerMode ?? false;
  List<CharacterCard> get groupCharacters => _session.groupManager?.characters ?? const <CharacterCard>[];

  List<ChatParticipant> get cast => castDoor.participants;

  /// The card whose turn is running right now, if any. Set for group turns, a
  /// 1:1 host turn and a scene guest's turn alike.
  CharacterCard? get turnSpeaker => _session.turnSpeaker;

  /// The member the chat surfaces follow when the user has not pinned one: the
  /// character speaking now, else the member whose reply landed last, else the
  /// host (or the first member). Null only when the cast is empty.
  ChatParticipant? get activeSpeaker {
    final cast = castDoor.participants;
    if (cast.isEmpty) return null;

    ChatParticipant? forCard(CharacterCard card) {
      for (final p in cast) {
        if (identical(p.card, card)) return p;
        if (card.dbId != null && p.card.dbId == card.dbId) return p;
      }
      return null;
    }

    final turn = _session.turnSpeaker;
    if (turn != null) {
      final p = forCard(turn);
      if (p != null) return p;
    }
    for (final m in _session.messages.reversed) {
      if (m.isUser) continue;
      final id = m.characterId;
      if (id != null && id.isNotEmpty) {
        for (final p in cast) {
          if (characterIdFor(p.card) == id) return p;
        }
      }
      final named = cast.where((p) => p.name == m.sender).toList();
      if (named.length == 1) return named.first;
    }
    return cast.firstWhere((p) => p.isHost, orElse: () => cast.first);
  }

  double get tokensPerSecond => turnEngine.progress.tokensPerSecond;

  String get scenarioPlayerName => _userPersonaService.persona.name;
  int get greetingIndex => castDoor.greetings.greetingIndex;

  ChatService(this._koboldService, this._userPersonaService, this._storageService, this._worldRepository) {
    _bindings.init();
  }

  SessionStore get sessionStore => _wiring.sessionStore;
  String get authorNote => sessionStore.authorNote;
  int get authorNoteStrength => sessionStore.authorNoteStrength;
  bool get authorNoteEnabled => sessionStore.authorNoteEnabled;
  int get historyBasePosition => sessionStore.history.basePosition;
  String? get todaySentence => sessionStore.today.todaySentence;
  String? get todayLine => sessionStore.today.todayLine;
  void setTodaySentence(String? v) => sessionStore.today.setTodaySentence(v);
  void abandonToday() => sessionStore.today.abandonToday();

  PromptAssembler get promptAssembler => _wiring.promptAssembler;
  String? innerLifePromptNote(ContextViewerSnapshot? reply) {
    final snapshot = reply ?? (promptBudgetSource == ContextBudgetSource.lastSend ? promptAssembler.budget.store.lastSend : null);
    if (snapshot == null || (!realism.mood.allowed && snapshot.innerLifeCueSent != true)) return null;
    return snapshot.innerLifeNote;
  }

  Map<String, int> get lastPromptBudget => promptAssembler.budget.budget;
  Map<String, String> get lastPromptSections => promptAssembler.budget.sections;
  ContextBudgetSource get promptBudgetSource => promptAssembler.budget.source;
  DateTime? get promptBudgetAssembledAt => promptAssembler.budget.assembledAt;
  int get promptDroppedMessages => promptAssembler.budget.droppedMessages;
  Future<void> estimateContextBudgetNow() => promptAssembler.budget.estimateNow();
  int get contextSize => promptAssembler.contextSize;

  ChatGenerationSettings get sessionGenSettings => sessionStore.genSettings;
  set sessionGenSettings(ChatGenerationSettings value) => sessionStore.setGenSettings(value);

  ChatThemeOverrides get sessionThemeOverrides => sessionStore.themeOverrides;
  set sessionThemeOverrides(ChatThemeOverrides value) => sessionStore.setThemeOverrides(value);
  void refreshActiveCharacterCard(CharacterCard card) => entryDoor.refreshActiveCharacterCard(card);

  String get summary => sessionStore.summary;
  bool get summaryPaused => sessionStore.summaryPaused;
  int get summaryLastIndex => sessionStore.summaryLastIndex;
  bool get isSummaryGenerating => sessionStore.isSummaryGenerating;
  RelationshipService get relationshipService => realism.relationship;
  TimeService get timeService => realism.time;
  NsfwService get nsfwService => realism.nsfw;
  ChaosModeService get chaosModeService => realism.chaos;
  WebSearchService get webSearchService => mediaDoor.webSearchService;
  bool get webSearchEnabled => mediaDoor.webSearchService.isActive;
  WikiSearchService get wikiSearchService => mediaDoor.wikiSearchService;
  String get wikiBaseUrl => mediaDoor.wikiBaseUrl;
  Future<void> setWikiBaseUrl(String url) => mediaDoor.setWikiBaseUrl(url);
  NeedsSimulation get needsSimulation => realism.needs;
  Future<void> setNeedsSimEnabled(bool on) => controlsDoor.setNeedsSimEnabled(on);
  bool get realismEnabled => _realismEnabled;

  bool get _realismEnabled => controlsDoor.realismEnabled;
  bool get realismChatSwitch => controlsDoor.realismChatSwitch;
  bool get realismAllowed => _storageService.realismSettings.realismAllowed;
  String spatialStanceForGroupCharacter(CharacterCard c) => entryDoor.reads.spatialStanceForGroupCharacter(c);
  bool? withUserForGroupCharacter(CharacterCard c) => entryDoor.reads.withUserForGroupCharacter(c);
  bool awayHeldForGroupCharacter(CharacterCard c) => entryDoor.reads.awayHeldForGroupCharacter(c);
  bool get objectivesActive => controlsDoor.objectivesActive;
  bool get afterglowChatSwitch => controlsDoor.afterglowChatSwitch;
  Future<void> setAfterglowEnabled(bool on) => controlsDoor.setAfterglowEnabled(on);

  bool get pocketsChatSwitch => controlsDoor.pocketsChatSwitch;
  bool get bbChatSwitch => controlsDoor.bbChatSwitch;
  GrowthMomentData? get milestoneShowing => realism.milestoneSurface.showing;

  bool pocketsSwitchFor(String memberId) => controlsDoor.pocketsSwitchFor(memberId);
  Future<void> setPocketsEnabled(bool on) => controlsDoor.setPocketsEnabled(on);
  Future<void> setMemberPocketsEnabled(String memberId, bool on) => controlsDoor.setMemberPocketsEnabled(memberId, on);
  MemoryService? get memoryService => _bound.memory;

  Map<String, dynamic>? get lastRagReceipt => lastRagReceiptIn(messages);
  String get standingMoodSummary => realism.standingMood.summary;

  bool get isEvaluatingRealism => realism.evalStatus.evaluating;
  bool get isProcessingGreeting => castDoor.baseline.isProcessingGreeting;

  bool get isVerifyingRealism => realism.evalStatus.verifying;
  int get verificationPass => realism.evalStatus.verificationPass;
  int get verificationMaxPasses => realism.evalStatus.verificationMaxPasses;

  String get realismEvalStreamTextClean => realism.evalStatus.streamTextClean;
  String get characterEmotion => realism.registers.emotion;
  String get emotionIntensity => realism.registers.intensity;
  String get emotionCause => realism.registers.cause;
  int get emotionHeldTurns => realism.registers.heldTurns;
  String get moodLine => realism.mood.displayLine;

  bool get needsSimEnabled => controlsDoor.needsSimEnabled;
  bool get needsActive => realism.needsPass.active;

  Future<void> setPassageOfTimeEnabled(bool enabled) => controlsDoor.setPassageOfTimeEnabled(enabled);

  Future<void> setMemberAfterglowEnabled(CharacterCard member, bool on) => entryDoor.members.setMemberAfterglowEnabled(member, on);

  Future<void> setMemberPocketsDefault(CharacterCard member, bool on) => entryDoor.members.setMemberPocketsDefault(member, on);

  bool get chaosNsfwEnabled => realism.chaos.chaosNsfwEnabled;

  EditsDoor get editsDoor => _wiring.editsDoor;
  int? get regenerableHostBelowGuestsIndex => editsDoor.regen.hostBelowGuestsIndex;
  void editMessage(int index, String newText) => editsDoor.editor.edit(index, newText);
  bool get isGrowthPassRunning => realism.growthPassRunning;

  Future<List<Objective>> getActiveObjectivesFor(CharacterCard character) => objectivesDoor.getActiveObjectivesFor(character);

  AppearanceSettings get appearance => _storageService.appearance;

  String? get absenceBannerPhrase => _storageService.realismSettings.absenceBannerEnabled ? sessionStore.absencePhrase : null;

  Future<void> commitChatLorebookEdit() async {
    notifyListeners();
    await sessionStore.save();
  }

  void updateDatabase(AppDatabase db) => _bindings.updateDatabase(db);

  void setDatabase(AppDatabase db) => updateDatabase(db);

  void setCharacterRepository(CharacterRepository repo) => _bindings.setCharacterRepository(repo);
  void setLLMProvider(LLMProvider provider) => _bindings.setLLMProvider(provider);
  void setTtsService(TtsService service) => _bound.tts = service;
  void setMemoryService(MemoryService service) => _bound.memory = service;
  void setImageGenService(ImageGenService service) => _bound.imageGen = service;

  void chatScreenOpened() => _life.screenOpened(_session.currentSessionId);
  void chatScreenClosed() => _life.screenClosed();

  @visibleForTesting
  LLMService? get testLlmServiceOverride => _bound.testMouth;
  @visibleForTesting
  set testLlmServiceOverride(LLMService? v) => _bound.testMouth = v;
  @visibleForTesting
  bool get testIsLocalOverride => _bound.testIsLocal;
  @visibleForTesting
  set testIsLocalOverride(bool v) => _bound.testIsLocal = v;
  @visibleForTesting
  LLMService? get testWorkerLlmServiceOverride => _bound.testWorker;
  @visibleForTesting
  set testWorkerLlmServiceOverride(LLMService? v) => _bound.testWorker = v;

  @override
  void notifyListeners() {
    if (_life.disposed) return;
    super.notifyListeners();
  }

  @override
  void dispose() {
    _bindings.dispose();
    super.dispose();
  }
}
