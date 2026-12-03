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

import 'package:front_porch_ai/database/database.dart' show GrowthMomentData, Objective;
import 'package:front_porch_ai/services/chat/pockets.dart';
import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/models/chat_generation_settings.dart';
import 'package:front_porch_ai/models/chat_message.dart';
import 'package:front_porch_ai/models/chat_theme_overrides.dart';
import 'package:front_porch_ai/models/chat_participant.dart';
import 'package:front_porch_ai/services/chat/context_viewer_snapshot.dart';
import 'package:front_porch_ai/services/chat/mood_effects.dart';
import 'package:front_porch_ai/services/chat/mood_physics.dart';
import 'package:front_porch_ai/services/chat/objective_rewards.dart';
import 'package:front_porch_ai/services/chat/doors/objectives/objectives_door.dart';
import 'package:front_porch_ai/services/chat/doors/edits/edits_door.dart';
import 'package:front_porch_ai/services/chat/doors/entry/entry_door.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/chat/doors/turn/prompt_assembler.dart';
import 'package:front_porch_ai/services/chat/doors/turn/send_spine.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';
import 'package:front_porch_ai/services/chat/chat_lifetime.dart';
import 'package:front_porch_ai/services/chat/session_state.dart';
import 'package:front_porch_ai/services/chat/weather_biomes.dart';
import 'package:front_porch_ai/services/chat/weather_engine.dart';
import 'package:front_porch_ai/services/chat/weather_segments.dart';
import 'package:front_porch_ai/services/live_gen_progress.dart';
import 'package:front_porch_ai/utils/character_linked_world.dart';
import 'package:front_porch_ai/models/group_chat.dart';
import 'package:front_porch_ai/providers/app_state.dart';
import 'package:front_porch_ai/services/character_repository.dart';
import 'package:front_porch_ai/services/chat_service.dart';
import 'package:front_porch_ai/services/chat/doors/transfer/transfer.dart';
import 'package:front_porch_ai/services/chat/chaos_mode_service.dart';
import 'package:front_porch_ai/services/chat/doors/actions/actions_door.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';
import 'package:front_porch_ai/services/chat/doors/controls/controls_door.dart';
import 'package:front_porch_ai/services/chat/llm_lanes.dart';
import 'package:front_porch_ai/services/macro_resolver.dart';
import 'package:front_porch_ai/services/chat/doors/media/media_door.dart';
import 'package:front_porch_ai/services/chat/web_search_service.dart';
import 'package:front_porch_ai/services/chat/wiki_search_service.dart';
import 'package:front_porch_ai/services/chat/needs_simulation.dart';
import 'package:front_porch_ai/services/chat/nsfw_service.dart';
import 'package:front_porch_ai/services/chat/relationship_service.dart';
import 'package:front_porch_ai/services/chat/time_service.dart';
import 'package:front_porch_ai/services/folder_service.dart';
import 'package:front_porch_ai/services/group_chat_repository.dart';
import 'package:front_porch_ai/models/world.dart' as world_model;
import 'package:front_porch_ai/services/world_chain.dart';
import 'package:front_porch_ai/services/llm_provider.dart';
import 'package:front_porch_ai/services/llm_service.dart';
import 'package:front_porch_ai/services/memory_service.dart';
import 'package:front_porch_ai/services/stt_service.dart';
import 'package:front_porch_ai/services/tts_service.dart';
import 'package:front_porch_ai/services/tts_voice_info.dart';
import 'package:front_porch_ai/services/update_service.dart';
import 'package:front_porch_ai/services/user_persona_service.dart';
import 'package:front_porch_ai/services/world_repository.dart';

import 'fakes_storage.dart';

class FakeLLMProvider extends ChangeNotifier implements LLMProvider {
  FakeLLMProvider({this.activeBackend = BackendType.kobold});

  @override
  final BackendType activeBackend;

  @override
  bool get isLocal => activeBackend == BackendType.kobold;

  @override
  bool get hasManagedProcess => activeBackend == BackendType.kobold;

  @override
  bool get hasAnyManagedProcessRunning => false;

  @override
  BackendType? get workerBackend => null;

  @override
  bool get workerConfigured => false;

  @override
  bool get workerRefusedDualLocal => false;

  @override
  LLMService? get workerService => null;

  @override
  LLMService get sideLaneService => activeService;

  @override
  bool get sideLaneIsKobold => false;

  @override
  String? get workerUnreadyMessage => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Never _noDoorDep() => throw UnsupportedError('Golden fakes have no database or model.');

class FakeChatService extends ChangeNotifier implements ChatService {
  FakeChatService({
    this.realismEnabled = true,
    this.isGenerating = false,
    this.authorNote = '',
    this.authorNoteStrength = 3,
    this.authorNoteEnabled = true,
    this.summary = '',
    this.summaryLastIndex = 0,
    this.summaryPaused = false,
    this.isSummaryGenerating = false,
    this.needsSimEnabled = true,
    this.characterEmotion = 'neutral',
    this.emotionIntensity = 'moderate',
    this.isGrowthPassRunning = false,
    this.todaySentence,
    this.activeCharacter,
    List<ChatMessage> messages = const [],
    this.generationPhase = GenerationPhase.idle,
    this.generationProgress = 0.0,
    this.tokensGenerated = 0,
    this.maxTokens = 0,
    this.tokensPerSecond = 0.0,
    this.prefillElapsedSeconds = 0.0,
    this.prefillPromptTokens = 0,
    this.prefillMetricsAreMeasured = true,
    this.lastPerfData,
    this.isVerifyingRealism = false,
    this.verificationPass = 0,
    this.verificationMaxPasses = 1,
    this.isEvaluatingRealism = false,
    this.isProcessingGreeting = false,
    String timeOfDay = 'evening',
    int dayCount = 3,
    int shortTermBond = 120,
    int longTermBond = 60,
    int trustLevel = 40,
    Map<String, int> needs = const {
      'hunger': 70,
      'bladder': 55,
      'energy': 80,
      'social': 45,
      'fun': 65,
      'hygiene': 75,
      'comfort': 60,
    },
  }) : _messages = messages {
    _time = TimeService(
      onNotify: () {},
      onSaveChat: () async {},
      onSetPendingRealismMetadata: (_, _) {},
      onPatchLastMessageRealismState: (_, _, _) {},
    )..seedFromV2OrExt(timeOfDay: timeOfDay, dayCount: dayCount, storyStartDate: '2026-06-30');
    _nsfw = NsfwService(getGroupInt: (_, _) => 0, getGroupValue: (_, _) => null, setGroupValue: (_, _, _) {});
    _chaos = ChaosModeService(onNotify: () {}, onSaveChat: () async {}, onSetPendingRealismMetadata: (_, _) {});
    _webSearch = WebSearchService(getApiKey: () => '');
    _wikiSearch = WikiSearchService(getBaseUrl: () => '');
    _needs = NeedsSimulation(
      onNotify: () {},
      onSaveChat: () async {},
      getTimeOfDay: () => timeOfDay,
      getRealismEnabled: () => realismEnabled,
      getObserverMode: () => false,
      getCurrentSpeakerIdForRealism: () => '',
      getIsGroupNonObserverMode: () => false,
      getGroupNeeds: (_) => {},
      setGroupNeeds: (_, _) {},
      getEnjoysLowHygiene: () => false,
      getNeedsSimEnabled: () => needsSimEnabled,
    )..restoreFromSnapshot(needs);
    _relationship = RelationshipService(
      onNotify: () {},
      onSaveChat: () async {},
      getIsGroupActive: () => false,
      getObserverMode: () => false,
      getGroupCharacterCount: () => 0,
      getShouldTrackInterCharacterRelationships: () => false,
      getCurrentSpeakerIdForRealism: () => '',
      getCurrentGroupMemberIds: () => <String>{},
      getOtherGroupMemberIds: (_) => const [],
      getOtherGroupMemberIdToLowerName: (_) => const {},
      getRecentExchangeLowerText: () => '',
      getMessageCount: () => 0,
      getIsGroupRealismActive: () => false,
      getGroupAffectionScore: (_, {int defaultValue = 0}) => defaultValue,
      setGroupAffectionScore: (_, _) {},
      getGroupLongTermScore: (_, {int defaultValue = 0}) => defaultValue,
      setGroupLongTermScore: (_, _) {},
      getGroupTrustLevel: (_, {int defaultValue = 0}) => defaultValue,
      setGroupTrustLevel: (_, _) {},
      getGroupFixation: (_, {String defaultValue = ''}) => defaultValue,
      setGroupFixation: (_, _) {},
      getGroupFixationLifespan: (_, {int defaultValue = 0}) => defaultValue,
      setGroupFixationLifespan: (_, _) {},
      getGroupRelationshipTier: (_, {int defaultValue = 0}) => defaultValue,
      setGroupRelationshipTier: (_, _) {},
      getGroupLongTermTier: (_, {int defaultValue = 0}) => defaultValue,
      setGroupLongTermTier: (_, _) {},
      getGroupSpatialStance: (_, {String defaultValue = ''}) => defaultValue,
      setGroupSpatialStance: (_, _) {},
      getGroupInterCharacterRelationships: (_) => <String, int>{},
      setGroupInterCharacterRelationships: (_, _) {},
    )..loadScalars(affectionScore: shortTermBond, longTermScore: longTermBond, trustLevel: trustLevel);
  }

  final List<ChatMessage> _messages;
  late final TimeService _time;
  late final NsfwService _nsfw;
  late final ChaosModeService _chaos;
  late final WebSearchService _webSearch;
  late final WikiSearchService _wikiSearch;
  late final NeedsSimulation _needs;
  late final RelationshipService _relationship;

  @override
  final bool realismEnabled;

  @override
  bool get realismChatSwitch => realismEnabled;
  @override
  bool get realismAllowed => true;

  @override
  bool get objectivesActive => true;

  @override
  bool get afterglowChatSwitch => _nsfw.storedNsfwCooldownEnabled;

  @override
  String get standingMoodSummary => '';

  @override
  final bool isGenerating;
  @override
  final String authorNote;
  @override
  final int authorNoteStrength;
  @override
  final bool authorNoteEnabled;
  @override
  final String summary;
  @override
  final int summaryLastIndex;
  @override
  int get historyBasePosition => 0;
  @override
  final bool summaryPaused;
  @override
  final bool isSummaryGenerating;
  @override
  final bool needsSimEnabled;
  @override
  bool get needsActive => realismEnabled && needsSimEnabled;
  @override
  final String characterEmotion;
  @override
  final String emotionIntensity;

  @override
  String get emotionCause => '';
  @override
  int get emotionHeldTurns => 0;
  @override
  String get moodLine => moodDisplayLine(MoodState(label: characterEmotion, intensity: emotionIntensity));
  @override
  final bool isGrowthPassRunning;
  @override
  String? todaySentence;
  @override
  String? get todayLine => todaySentence;
  @override
  void setTodaySentence(String? value) {
    final next = value?.trim();
    todaySentence = (next == null || next.isEmpty) ? null : next;
    notifyListeners();
  }

  @override
  void abandonToday() {
    setTodaySentence(null);
  }

  @override
  final CharacterCard? activeCharacter;

  @override
  final GenerationPhase generationPhase;
  @override
  final double generationProgress;
  @override
  final int tokensGenerated;
  @override
  final int maxTokens;
  @override
  final double tokensPerSecond;
  @override
  final double prefillElapsedSeconds;
  @override
  final int prefillPromptTokens;
  @override
  final bool prefillMetricsAreMeasured;
  @override
  final Map<String, dynamic>? lastPerfData;

  @override
  LiveGenProgress? get activeLiveProgress => null;

  @override
  final bool isVerifyingRealism;
  @override
  final int verificationPass;
  @override
  final int verificationMaxPasses;
  @override
  final bool isEvaluatingRealism;
  @override
  final bool isProcessingGreeting;

  @override
  String get realismEvalStreamTextClean => '';

  @override
  TimeService get timeService => _time;

  @override
  Future<void> setPassageOfTimeEnabled(bool enabled) async {
    _time.setPassageOfTimeEnabled(enabled);
    notifyListeners();
  }

  @override
  NsfwService get nsfwService => _nsfw;
  @override
  ChaosModeService get chaosModeService => _chaos;
  @override
  WebSearchService get webSearchService => _webSearch;
  @override
  bool get webSearchEnabled => _webSearch.isActive;
  @override
  WikiSearchService get wikiSearchService => _wikiSearch;
  @override
  String get wikiBaseUrl => '';
  @override
  Future<void> setWikiBaseUrl(String url) async {}
  @override
  NeedsSimulation get needsSimulation => _needs;
  @override
  RelationshipService get relationshipService => _relationship;

  @override
  MemoryService? get memoryService => null;

  @override
  Map<String, dynamic>? get lastRagReceipt => null;

  @override
  GroupChat? get activeGroup => null;
  @override
  bool get chaosNsfwEnabled => _chaos.chaosNsfwEnabled;

  @override
  List<ChatParticipant> get cast => const [];
  @override
  bool get observerMode => false;
  @override
  List<Objective> getObjectivesForGroupCharacter(CharacterCard character) => const [];

  @override
  String characterIdFor(CharacterCard c) => c.name;
  @override
  Pockets? pocketsFor(String characterId) => null;
  @override
  bool get pocketsFeatureEnabled => false;

  @override
  bool pocketsSwitchFor(String memberId) => true;
  @override
  Future<void> setPocketsEnabled(bool on) async {}
  @override
  Future<void> setMemberPocketsEnabled(String memberId, bool on) async {}

  @override
  bool get bbChatSwitch => true;

  @override
  GrowthMomentData? get milestoneShowing => null;

  @override
  Objective? get primaryObjective => null;
  @override
  List<Objective> get secondaryObjectives => const [];
  @override
  bool get isCheckingCompletion => false;
  @override
  ObjectiveTally get objectiveTally => ObjectiveTally.none;

  @override
  late final ObjectivesDoor objectivesDoor = ObjectivesDoor(
    ObjectiveDeps(
      session: ChatSessionState(),
      database: _noDoorDep,
      personas: _noDoorDep,
      storage: _noDoorDep,
      characterIdFor: (c) => c.name,
      saveChat: () async {},
      proposal: _noDoorDep,
      mood: _noDoorDep,
      journal: _noDoorDep,
      time: _noDoorDep,
      maxSecondaryObjectives: 4,
      hooks: ObjectiveShellHooks(
        objectivesActive: () => true,
        nextSpeaker: () => null,
        hasChatModel: () => false,
        pendingMetadata: _noDoorDep,
        historyBase: () => 0,
        realismActiveThisMode: () => false,
        setStatus: (_) {},
        zeroSessionFlags: () {},
        groupRepository: () => null,
        rebindToday: () async {},
        clearToday: () {},
        holdToday: (_) async {},
        releaseToday: (_) async {},
        revertToday: (_) async {},
      ),
    ),
  );

  @override
  Map<String, int> get lastPromptBudget => const {};
  @override
  Map<String, String> get lastPromptSections => const {};
  @override
  ContextBudgetSource get promptBudgetSource => ContextBudgetSource.none;
  @override
  DateTime? get promptBudgetAssembledAt => null;
  @override
  Future<void> estimateContextBudgetNow() async {}
  @override
  int get contextSize => 8192;

  @override
  Future<List<Objective>> getActiveObjectivesFor(CharacterCard _) async => const [];

  @override
  ChatGenerationSettings get sessionGenSettings => ChatGenerationSettings(bannedPhrases: const <String>[]);
  @override
  set sessionGenSettings(ChatGenerationSettings _) {}

  @override
  ChatThemeOverrides get sessionThemeOverrides => ChatThemeOverrides();
  @override
  set sessionThemeOverrides(ChatThemeOverrides _) {}

  @override
  List<ChatMessage> get messages => List.unmodifiable(_messages);
  @override
  void editMessage(int index, String newText) {
    if (index >= 0 && index < _messages.length) _messages[index].text = newText;
  }

  @override
  bool get isGroupMode => false;
  @override
  List<CharacterCard> get groupCharacters => const [];
  @override
  int get greetingIndex => 0;
  @override
  bool get isGeneratingActions => false;
  @override
  List<String> get suggestedActions => const [];

  @override
  late final MediaDoor mediaDoor = MediaDoor(
    session: ChatSessionState(),
    storage: FakeStorageService(),
    personas: FakeUserPersonaService(),
    worlds: FakeWorldRepository(),
    imageGen: () => null,
    llmProvider: () => null,
    craftLlm: () => null,
    saveChat: () async {},
    isBusy: () => false,
    setStatus: (_, {isError = false, sticky = false}) {},
    sceneChanged: (_) => false,
    guestCards: () => const [],
    characterIdFor: characterIdFor,
    expressionLabel: () => null,
    timeOfDay: () => _time.timeOfDay,
  );
  @override
  late final ActionsDoor actionsDoor = ActionsDoor(
    session: ChatSessionState(),
    personas: FakeUserPersonaService(),
    lanes: LlmLanes(
      kobold: () => throw StateError('goldens run no model'),
      provider: () => null,
      testMouth: () => null,
      testWorker: () => null,
      testIsLocal: () => false,
      isGenerating: () => isGenerating,
      transport: _noDoorDep,
      notify: () {},
    ),
  );

  @override
  ControlsDoor get controlsDoor => _noDoorDep();

  @override
  late final CastDoor castDoor = CastDoor(
    CastDeps(
      session: ChatSessionState(),
      storage: FakeStorageService(),
      personas: FakeUserPersonaService(),
      macros: MacroResolver(),
      database: _noDoorDep,
      characters: () => null,
      groupRepository: () => null,
      imageGen: () => null,
      graph: _noDoorDep,
      realism: _noDoorDep,
      evals: _noDoorDep,
      snapshot: _noDoorDep,
      dance: _noDoorDep,
      judges: _noDoorDep,
      mood: _noDoorDep,
      clockWriter: _noDoorDep,
      chaos: _noDoorDep,
      evalEngine: _noDoorDep,
      journal: _noDoorDep,
      growthStore: _noDoorDep,
      growthDesk: _noDoorDep,
      objectives: () => objectivesDoor,
      prompts: _noDoorDep,
      turn: _noDoorDep,
      send: _noDoorDep,
      edits: _noDoorDep,
      tts: _noDoorDep,
      lanes: _noDoorDep,
      life: _UnwiredLifetime(),
      characterIdFor: characterIdFor,
      saveChat: () async {},
      notify: () {},
      hooks: _UnwiredCastHooks(),
    ),
  );

  @override
  RealismGraph get realism => _noDoorDep();

  @override
  PromptAssembler get promptAssembler => _noDoorDep();

  @override
  TurnEngine get turnEngine => _noDoorDep();

  @override
  late final SendSpine sendSpine = SendSpine(_UnwiredSendDeps());

  @override
  int? get regenerableHostBelowGuestsIndex => null;

  @override
  late final EditsDoor editsDoor = EditsDoor(
    EditDeps(
      session: ChatSessionState(),
      view: EditsView(
        messages: () => messages,
        activeCharacter: () => activeCharacter,
        isGroupMode: () => isGroupMode,
        activeGroup: () => activeGroup,
        groupCharacters: () => groupCharacters,
        observerMode: () => observerMode,
        greetingIndex: () => greetingIndex,
        isGenerating: () => isGenerating,
        isSettlingTurn: () => isSettlingTurn,
        isEvaluatingRealism: () => isEvaluatingRealism,
        realismEnabled: () => realismEnabled,
        needsActive: () => needsActive,
      ),
      services: _UnwiredEditHooks(),
      characterIdFor: characterIdFor,
      saveChat: ({replaceAll = false}) async {},
      notify: notifyListeners,
      engine: _noDoorDep,
      send: _noDoorDep,
      cast: _UnwiredEditHooks(),
      sessions: () => sessionStore,
      prompts: _noDoorDep,
    ),
  );

  DailyWeather? currentWeatherValue;

  @override
  DailyWeather? get currentWeather => currentWeatherValue;

  @override
  DailyWeather? get upcomingWeather => currentWeatherValue == null
      ? null
      : WeatherEngine.weatherFor(
          sessionSeed: currentSessionId!,
          dayCount: _time.dayCount + 1,
          date: _time.clock.add(const Duration(days: 1)),
        );

  @override
  SegmentWeather? get currentSegmentWeather => currentWeatherValue == null
      ? null
      : WeatherSegments.segmentWeatherFor(
          sessionSeed: currentSessionId!,
          dayCount: _time.dayCount,
          date: _time.clock,
          hour: _time.clock.hour,
        );

  @override
  Biome get activeChatBiome => Biome.temperate;

  @override
  String? get currentSessionId => 'golden-session';

  List<({String text, int progress})> ambitionsValue = const [];

  @override
  List<({String text, int progress})> ambitionsFor(CharacterCard card) => ambitionsValue;

  @override
  String spatialStanceForGroupCharacter(CharacterCard character) => '';

  @override
  bool? withUserForGroupCharacter(CharacterCard character) => null;

  @override
  bool awayHeldForGroupCharacter(CharacterCard character) => false;
  @override
  bool get isTurnBusy => false;

  @override
  late final SessionStore sessionStore = SessionStore(
    SessionDeps(
      session: ChatSessionState(),
      services: _UnwiredSessionHooks(),
      hooks: _UnwiredSessionHooks(),
      notify: notifyListeners,
    ),
  );

  @override
  late final EntryDoor entryDoor = EntryDoor(
    EntryDeps(
      session: _UnwiredSession(),
      sessions: () => sessionStore,
      services: _UnwiredEntryHooks(),
      shared: _UnwiredSessionHooks(),
      notify: notifyListeners,
    ),
  );

  @override
  late final ChatImporter chatImporter = ChatImporter(
    ChatSessionState(),
    _UnwiredTransferHost(),
    saveChat: () async {},
    notify: () {},
  );
  @override
  late final ChatPackager chatPackager = ChatPackager(
    ChatSessionState(),
    _UnwiredTransferHost(),
    importer: chatImporter,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnwiredCastHooks implements CastShellHooks {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnwiredLifetime implements ChatLifetime {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnwiredSessionHooks implements SessionServices, SessionShellHooks {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnwiredEntryHooks implements EntryServices {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnwiredSession implements ChatSessionState {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnwiredSendDeps implements SendDeps {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnwiredTransferHost implements TransferHost {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnwiredEditHooks implements EditServices, EditCastHooks {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeTtsService extends ChangeNotifier implements TtsService {
  @override
  bool get isSpeaking => false;
  @override
  bool get isGenerating => false;
  @override
  String? get currentMessageId => null;
  @override
  double get generationProgress => 0.0;
  @override
  List<TtsVoiceInfo> get activeVoices => const [];
  @override
  double get modelDownloadProgress => 0.0;
  @override
  bool get isDownloadingModel => false;
  @override
  String? get lastError => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeSttService extends ChangeNotifier implements SttService {
  FakeSttService({this.available = false, this.transcript});

  final bool available;
  final String? transcript;

  @override
  bool get isAvailable => available;
  @override
  Future<String?> transcribeAudioFile(String audioPath) async => transcript;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeUserPersonaService extends ChangeNotifier implements UserPersonaService {
  @override
  List<UserPersona> get personas => const [];
  @override
  UserPersona get persona => UserPersona(id: 'default');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeCharacterRepository extends ChangeNotifier implements CharacterRepository {
  FakeCharacterRepository([List<CharacterCard> characters = const []]) : _characters = List.unmodifiable(characters);

  final List<CharacterCard> _characters;

  @override
  List<CharacterCard> get characters => _characters;
  @override
  bool get isLoading => false;
  @override
  List<String> get allTags => const [];
  @override
  Future<void> loadCharacters() async {}

  @override
  int get coverEpoch => 0;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeFolderService extends ChangeNotifier implements FolderService {
  @override
  List<CharacterFolder> get folders => const [];
  @override
  List<String> getCharactersInFolder(String folderId) => const [];
  @override
  List<String> getCharactersInFolderRecursive(String folderId) => const [];
  @override
  List<CharacterFolder> getSubfolders(String? parentId) => const [];
  @override
  Set<String> getUnfolderedCharacterPaths() => const {};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeGroupChatRepository extends ChangeNotifier implements GroupChatRepository {
  @override
  List<GroupChat> get groups => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeAppState extends ChangeNotifier implements AppState {
  FakeAppState({this.selectedIndex = 0});

  @override
  final int selectedIndex;

  @override
  void setIndex(int index) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeWorldRepository extends ChangeNotifier implements WorldRepository {
  FakeWorldRepository([List<world_model.World> worlds = const []]) : _worlds = worlds;

  final List<world_model.World> _worlds;

  @override
  List<world_model.World> get worlds => List.unmodifiable(_worlds);
  @override
  bool get isLoading => false;

  @override
  List<world_model.World> get placeWorlds => List.unmodifiable(_worlds.where((w) => !isCharacterLinkedWorld(w)));

  @override
  world_model.World? worldById(String id) {
    for (final w in _worlds) {
      if (w.id == id) return w;
    }
    return null;
  }

  @override
  world_model.World? worldByName(String name) {
    for (final w in _worlds) {
      if (w.name == name) return w;
    }
    return null;
  }

  @override
  List<world_model.World> chainFor(String idOrName) {
    final leaf = worldById(idOrName) ?? worldByName(idOrName);
    if (leaf == null) return const [];
    return worldChain(leaf, worldById);
  }

  @override
  world_model.World? climateAuthorFor(String idOrName) {
    final leaf = worldById(idOrName) ?? worldByName(idOrName);
    if (leaf == null) return null;
    return climateAuthorOf(worldChain(leaf, worldById));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeUpdateService extends ChangeNotifier implements UpdateService {
  FakeUpdateService({
    this.updateAvailable = false,
    this.downloadComplete = false,
    this.downloading = false,
    this.latestVersion = '0.9.1',
    this.releaseNotes = '',
    this.downloadProgress = 0.0,
  });

  @override
  String get currentVersion => '0.9.0';
  @override
  String get displayCurrentVersion => 'v0.9.0';
  @override
  final bool updateAvailable;
  @override
  final bool downloadComplete;
  @override
  final bool downloading;
  @override
  final String latestVersion;
  @override
  String get displayLatestVersion => 'v$latestVersion';
  @override
  final String releaseNotes;
  @override
  final double downloadProgress;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
