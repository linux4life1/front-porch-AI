// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Core library/chat/group/persona tables (Characters, AvatarImages, Sessions,
// Messages, Groups, Folders, Personas). See database.dart for the shared
// @DriftDatabase table list and schema-wide docs.

part of 'database.dart';

class Characters extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get personality => text().withDefault(const Constant(''))();
  TextColumn get scenario => text().withDefault(const Constant(''))();
  TextColumn get firstMessage => text().withDefault(const Constant(''))();
  TextColumn get mesExample => text().withDefault(const Constant(''))();
  TextColumn get systemPrompt => text().withDefault(const Constant(''))();
  TextColumn get postHistoryInstructions => text().withDefault(const Constant(''))();
  TextColumn get alternateGreetings => text().withDefault(const Constant('[]'))(); // JSON array
  TextColumn get tags => text().withDefault(const Constant('[]'))(); // JSON array
  TextColumn get imagePath => text().nullable()();
  TextColumn get ttsVoice => text().nullable()();
  TextColumn get folderId => text().nullable()();
  TextColumn get lorebook => text().nullable()(); // JSON blob
  TextColumn get worldNames => text().withDefault(const Constant('[]'))(); // JSON array
  TextColumn get memorySources => text().withDefault(const Constant('[]'))(); // JSON array of character IDs for cross-character RAG
  TextColumn get evolvedPersonality => text().withDefault(const Constant(''))(); // LLM-evolved personality overlay
  TextColumn get evolvedScenario => text().withDefault(const Constant(''))(); // LLM-evolved scenario overlay
  IntColumn get evolutionCount => integer().withDefault(const Constant(0))(); // number of evolutions
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  IntColumn get primeAvatarIndex => integer().withDefault(const Constant(1))();
  TextColumn get loreWorldNames => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class AvatarImages extends Table {
  TextColumn get id => text()();
  TextColumn get characterId => text()();
  TextColumn get filename => text()();
  TextColumn get label => text().nullable()();
  IntColumn get displayOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class Sessions extends Table {
  TextColumn get id => text()(); // timestamp-based ID
  TextColumn get characterId => text().nullable()();
  TextColumn get groupId => text().nullable()();
  TextColumn get name => text().nullable()();
  TextColumn get description => text().nullable()();
  TextColumn get authorNote => text().withDefault(const Constant(''))();
  IntColumn get authorNoteDepth => integer().withDefault(const Constant(4))();
  BoolColumn get authorNoteEnabled => boolean().withDefault(const Constant(true))();
  TextColumn get summary => text().nullable()(); // rolling chat summary
  IntColumn get summaryLastIndex => integer().nullable()(); // message index at last summary update
  BoolColumn get worldsInitialized => boolean().withDefault(const Constant(false))();
  TextColumn get parentSession => text().nullable()();
  IntColumn get forkIndex => integer().nullable()();
  IntColumn get affectionScore => integer().withDefault(const Constant(0))(); // short-term tension points
  IntColumn get relationshipTier => integer().withDefault(const Constant(0))(); // short-term tier
  IntColumn get longTermScore => integer().withDefault(const Constant(0))(); // slowly accumulating bond
  IntColumn get longTermTier => integer().withDefault(const Constant(0))(); // long-term rank
  IntColumn get turnsSinceLongTermCheck => integer().withDefault(const Constant(0))(); // long-term check window
  IntColumn get shortTermDeltasSummary => integer().withDefault(const Constant(0))(); // trends over the LT window
  BoolColumn get realismEnabled => boolean().withDefault(const Constant(false))(); // master realism toggle
  BoolColumn get bbEnabled => boolean().withDefault(const Constant(true))(); // B&B participation
  IntColumn get shortTermMood => integer().withDefault(const Constant(0))(); // -5 to +5
  IntColumn get moodDecayCounter => integer().withDefault(const Constant(0))(); // msgs since last mood change
  TextColumn get characterEmotion => text().withDefault(const Constant(''))(); // e.g. "amused"
  TextColumn get emotionIntensity => text().withDefault(const Constant(''))(); // mild/moderate/strong
  TextColumn get emotionCause => text().withDefault(const Constant(''))();
  IntColumn get emotionHeldTurns => integer().withDefault(const Constant(0))();
  TextColumn get innerLife => text().nullable()();
  TextColumn get timeOfDay => text().withDefault(const Constant('morning'))(); // dawn/morning/etc
  IntColumn get dayCount => integer().withDefault(const Constant(1))(); // starts at Day 1
  IntColumn get startDayOfWeek =>
      integer().withDefault(const Constant(0))(); // 1=Mon..7=Sun; legacy anchor, now WRITTEN as weekday(storyStartDate) so external readers stay consistent
  TextColumn get storyClock => text().nullable()(); // ISO-8601 story datetime — canonical clock
  TextColumn get storyStartDate => text().nullable()(); // ISO-8601 date of Day 1 — canonical anchor; null = legacy row (synthesized on load)
  BoolColumn get nsfwCooldownEnabled => boolean().withDefault(const Constant(false))(); // sub-toggle
  BoolColumn get passageOfTimeEnabled => boolean().withDefault(const Constant(true))(); // sub-toggle for automatic time advancement
  BoolColumn get passageOfTimeGateMigrated => boolean().withDefault(const Constant(false))();
  IntColumn get arousalLevel => integer().withDefault(const Constant(0))(); // 0 to 10 scale

  IntColumn get heatLevel => integer().withDefault(const Constant(0))();
  IntColumn get cooldownTurnsRemaining => integer().withDefault(const Constant(0))(); // 0 = no cooldown
  IntColumn get cooldownTurnsTotal => integer().withDefault(const Constant(0))(); // refractory length at climax — persists the cooldown progress denominator

  IntColumn get refractoryMinutesRemaining => integer().nullable()();
  IntColumn get refractoryMinutesTotal => integer().nullable()();

  BoolColumn get refractoryOpened => boolean().nullable()();

  BoolColumn get refractorySoft => boolean().nullable()();

  TextColumn get refractoryPeaks => text().nullable()();

  IntColumn get refractoryTailMinutes => integer().nullable()();
  IntColumn get refractoryTailTotal => integer().nullable()();

  IntColumn get trustLevel => integer().withDefault(const Constant(0))(); // -100 to 100 paranoia/trust
  TextColumn get activeFixation => text().withDefault(const Constant(''))(); // ongoing obsession topic
  IntColumn get fixationLifespan => integer().withDefault(const Constant(0))(); // decay turns
  TextColumn get spatialStance => text().withDefault(const Constant(''))(); // physical anchor
  BoolColumn get withUser => boolean().nullable()();
  BoolColumn get trustRepairPending => boolean().withDefault(const Constant(false))(); // repair window armed after severe trust drop
  IntColumn get longTermTrustScore => integer().withDefault(const Constant(0))(); // v76 slow ladder trust, -1250 to 1250
  IntColumn get turnsSinceTrustCheck => integer().withDefault(const Constant(0))(); // v76 long-term accrual cadence counter
  IntColumn get turnsSinceTrustDecayCheck => integer().withDefault(const Constant(0))(); // v76 short-term drift cadence counter
  IntColumn get turnsSinceTrustChange => integer().withDefault(const Constant(0))(); // v76 saturates at 99; drives two-speed drift
  IntColumn get trustCapLevel => integer().withDefault(const Constant(0))(); // v76 active breach-cap episode; protected level, 0 = none
  IntColumn get trustBreachLevel => integer().withDefault(const Constant(0))(); // v76 level computed at the last breach; step-down memory
  IntColumn get turnsSinceTrustBreach => integer().withDefault(const Constant(999))(); // v76 saturates at 999; default reads "long ago"
  IntColumn get trustCapHostility => integer().withDefault(const Constant(0))(); // v76 non-breach negative deltas during the episode (<= 0)

  BoolColumn get chaosModeEnabled => boolean().withDefault(const Constant(false))();
  IntColumn get chaosPressure => integer().withDefault(const Constant(0))(); // 0-100 escalating trigger chance
  BoolColumn get chaosNsfwEnabled => boolean().withDefault(const Constant(false))();

  BoolColumn get needsSimEnabled => boolean().withDefault(const Constant(false))(); // per-session toggle
  TextColumn get needsVector => text().nullable()(); // JSON map of current need levels

  TextColumn get pockets => text().nullable()();

  BoolColumn get pocketsEnabled => boolean().nullable()();

  TextColumn get todayObjectiveId => text().nullable()();

  TextColumn get evolvedPersonality => text().withDefault(const Constant(''))();
  TextColumn get evolvedScenario => text().withDefault(const Constant(''))();
  IntColumn get evolutionCount => integer().withDefault(const Constant(0))();
  TextColumn get groupEvolvedPersonalities => text().withDefault(const Constant('{}'))();
  TextColumn get groupEvolvedScenarios => text().withDefault(const Constant('{}'))();

  TextColumn get generationSettings => text().nullable()(); // JSON blob, null = use global defaults

  TextColumn get userPersonaId => text().nullable()();

  TextColumn get selectedLookAvatarId => text().nullable()();

  TextColumn get themeOverrides => text().nullable()();
  TextColumn get contextBudgetJson => text().nullable()(); // v44 Context Budget

  TextColumn get composerDraft => text().nullable()();

  BoolColumn get objectivesEnabled => boolean().withDefault(const Constant(true))();

  TextColumn get groupRealismState => text().withDefault(const Constant('{}'))();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Messages extends Table {
  TextColumn get id => text()();
  TextColumn get sessionId => text()();
  IntColumn get position => integer()(); // ordering within session
  TextColumn get sender => text()();
  BoolColumn get isUser => boolean()();
  TextColumn get characterId => text().nullable()(); // for group chats
  TextColumn get swipes => text().withDefault(const Constant('[]'))(); // JSON array
  IntColumn get swipeIndex => integer().withDefault(const Constant(0))();
  TextColumn get swipeDurations => text().withDefault(const Constant('[]'))(); // JSON array
  TextColumn get metadata => text().nullable()();
  TextColumn get swipeMetadata => text().nullable()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Groups extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get characterIds => text().withDefault(const Constant('[]'))(); // JSON array
  TextColumn get turnOrder => text().withDefault(const Constant('roundRobin'))();
  BoolColumn get autoAdvance => boolean().withDefault(const Constant(false))();
  BoolColumn get directorMode => boolean().withDefault(const Constant(false))();
  TextColumn get firstMessage => text().withDefault(const Constant(''))();
  TextColumn get scenario => text().withDefault(const Constant(''))();
  TextColumn get systemPrompt => text().withDefault(const Constant(''))();

  TextColumn get defaultMemberRealismState => text().withDefault(const Constant('{}'))();

  BoolColumn get chaosModeEnabled => boolean().withDefault(const Constant(false))();
  BoolColumn get chaosNsfwEnabled => boolean().withDefault(const Constant(false))();
  TextColumn get groupLorebook => text().withDefault(const Constant(''))();
  TextColumn get worldIds => text().withDefault(const Constant('[]'))(); // JSON array of world IDs for scoping
  TextColumn get loreWorldIds => text().nullable()();
  BoolColumn get inheritCharacterLorebooks => boolean().withDefault(const Constant(false))();

  TextColumn get baselineRealismState => text().withDefault(const Constant('{}'))();

  TextColumn get characterSystemPrompts => text().withDefault(const Constant('{}'))();

  TextColumn get stableId => text().nullable()();

  TextColumn get personality => text().withDefault(const Constant(''))();
  TextColumn get postHistoryInstructions => text().withDefault(const Constant(''))();
  TextColumn get mesExample => text().withDefault(const Constant(''))();
  TextColumn get tags => text().withDefault(const Constant('[]'))(); // JSON
  TextColumn get storyStartDate => text().nullable()();
  TextColumn get storyStartTime => text().nullable()();
  BoolColumn get realismVerificationEnabled => boolean().withDefault(const Constant(false))();
  IntColumn get realismVerificationStrictness => integer().withDefault(const Constant(3))();
  IntColumn get realismVerificationMaxReprocesses => integer().withDefault(const Constant(1))();
  BoolColumn get needsDirectorAuthority => boolean().withDefault(const Constant(false))();

  TextColumn get characterAuthorNotes => text().withDefault(const Constant('{}'))();

  TextColumn get folderId => text().nullable()();

  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Folders extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get parentId => text().nullable()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Personas extends Table {
  TextColumn get id => text()();
  TextColumn get title => text().withDefault(const Constant(''))();
  TextColumn get name => text().withDefault(const Constant('User'))();
  TextColumn get persona => text().withDefault(const Constant(''))();
  TextColumn get learnedFacts => text().withDefault(const Constant('[]'))(); // JSON array of fact strings from auto-persona
  TextColumn get avatarPath => text().nullable()();

  TextColumn get birthday => text().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(false))();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}
