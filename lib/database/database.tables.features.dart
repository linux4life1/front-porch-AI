// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Feature-system tables: worlds/RAG/journal/growth/objectives/stories/
// members/web-auth. See database.dart for the shared @DriftDatabase table
// list and schema-wide docs.

part of 'database.dart';

class Worlds extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().unique()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get lorebook => text().nullable()(); // JSON blob
  TextColumn get linkedCharacterName => text().nullable()();
  TextColumn get coverImage => text().nullable()();
  IntColumn get formatVersion => integer().withDefault(const Constant(1))();
  TextColumn get sourceId => text().nullable()();
  TextColumn get linkedCharacterId => text().nullable()();

  TextColumn get biomeId => text().nullable()();

  TextColumn get biomeJson => text().nullable()();

  BoolColumn get injectDescription => boolean().withDefault(const Constant(true))();

  BoolColumn get climateEnabled => boolean().withDefault(const Constant(true))();

  TextColumn get placeTraits => text().nullable()();

  TextColumn get parentWorldId => text().nullable()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class ChatWorlds extends Table {
  TextColumn get id => text()();
  TextColumn get chatId => text()();
  TextColumn get worldId => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  BoolColumn get isPrimary => boolean().withDefault(const Constant(false))();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class ChatBiomeSpans extends Table {
  TextColumn get id => text()();
  TextColumn get chatId => text()();
  IntColumn get effectiveFromDay => integer()();
  TextColumn get biomeJson => text()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class MessageEmbeddings extends Table {
  TextColumn get id => text()();
  TextColumn get sessionId => text()();
  TextColumn get characterId => text().nullable()();
  IntColumn get positionStart => integer()();
  IntColumn get positionEnd => integer()();
  TextColumn get content => text()();
  BlobColumn get embedding => blob()();
  IntColumn get dimensions => integer()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  TextColumn get memoryType => text().withDefault(const Constant('message'))();

  TextColumn get metadata => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class SyncMeta extends Table {
  IntColumn get id => integer().withDefault(const Constant(1))();
  IntColumn get version => integer().withDefault(const Constant(0))();
  DateTimeColumn get lastModifiedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class DataBankEntries extends Table {
  TextColumn get id => text()();
  TextColumn get characterId => text()(); // which character this belongs to
  TextColumn get title => text()(); // user-given label
  TextColumn get content => text()(); // the actual text content
  BlobColumn get embedding => blob().nullable()(); // pre-computed embedding vector
  IntColumn get dimensions => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

@TableIndex(name: 'journal_memories_session_character', columns: {#sessionId, #characterId})
@DataClassName('JournalMemoryData')
class JournalMemories extends Table {
  TextColumn get id => text()(); // UUID
  TextColumn get sessionId => text()(); // scoping key — cards never cross chats
  TextColumn get characterId => text()(); // diary owner (stableGroupId)

  TextColumn get sourceMessageIds => text().nullable()();
  TextColumn get content => text()(); // the memory, first person
  TextColumn get category => text().withDefault(const Constant('moment'))(); // about_user/about_us/moment/promise
  TextColumn get emotionLabel => text().nullable()(); // current feeling
  TextColumn get emotionIntensity => text().nullable()(); // mild/moderate/strong
  TextColumn get originalEmotionLabel => text().nullable()(); // set only when the feeling was later revised
  RealColumn get heat => real().withDefault(const Constant(1.0))(); // phase 2
  IntColumn get accessCount => integer().withDefault(const Constant(0))(); // phase 2
  BoolColumn get pinned => boolean().withDefault(const Constant(false))();
  BlobColumn get embedding => blob().nullable()(); // phase 2
  IntColumn get dimensions => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get lastAccessedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  TextColumn get metadata => text().nullable()(); // JSON pouch (additive future)

  @override
  Set<Column> get primaryKey => {id};
}

@TableIndex(name: 'growth_rings_session_character', columns: {#sessionId, #characterId})
@DataClassName('GrowthRingData')
class GrowthRings extends Table {
  TextColumn get id => text()(); // UUID
  TextColumn get sessionId => text()(); // scoping key — rings never cross chats
  TextColumn get characterId => text()(); // ring owner (stableGroupId)
  TextColumn get content => text()(); // one sentence, {{char}}/{{user}} macros
  TextColumn get category => text().withDefault(const Constant('trait'))(); // trait/stance/habit/skill/scar/archive
  RealColumn get strength => real().withDefault(
    const Constant(0.3),
  )(); // 0..1; tiers derived in GrowthPhysics (emerging/developing/established)
  BoolColumn get pinned => boolean().withDefault(const Constant(false))();
  BoolColumn get retired =>
      boolean().withDefault(const Constant(false))(); // past growth — visible in history, never injected

  TextColumn get sourceMessageIds => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get lastReinforcedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  TextColumn get metadata => text().nullable()(); // JSON pouch (additive future)

  IntColumn get advanceCount => integer().withDefault(const Constant(0))();

  IntColumn get bogeyPressure => integer().withDefault(const Constant(0))();

  IntColumn get bogeyCooldown => integer().withDefault(const Constant(0))();

  TextColumn get bogeyPending => text().nullable()();

  BoolColumn get bogeyDelivered => boolean().withDefault(const Constant(false))();

  BoolColumn get masterDeclined => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('GrowthMomentData')
class GrowthMoments extends Table {
  TextColumn get id => text()(); // UUID
  TextColumn get sessionId => text()();
  TextColumn get characterId => text()();

  TextColumn get ringId => text().nullable()();

  TextColumn get kind => text()();

  TextColumn get tier => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  BoolColumn get seen => boolean().withDefault(const Constant(false))();

  TextColumn get status => text().withDefault(const Constant('pending'))();
  TextColumn get payload => text().nullable()();
  IntColumn get shownAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('GrowthStateData')
class GrowthState extends Table {
  TextColumn get sessionId => text()();
  IntColumn get cursor => integer().withDefault(const Constant(0))();

  IntColumn get kitSeedState => integer().withDefault(const Constant(0))();

  TextColumn get kitSeen => text().nullable()();

  @override
  Set<Column> get primaryKey => {sessionId};
}

class Objectives extends Table {
  TextColumn get id => text()();
  TextColumn get characterId => text()(); // which character this objective belongs to
  TextColumn get chatId => text().nullable()(); // session ID this objective belongs to
  TextColumn get objective => text()(); // the main goal
  TextColumn get tasks => text().withDefault(const Constant('[]'))(); // JSON array of {description, completed}
  BoolColumn get active => boolean().withDefault(const Constant(true))();
  BoolColumn get isPrimary => boolean().withDefault(const Constant(false))(); // Primary vs secondary goal
  IntColumn get checkFrequency => integer().withDefault(const Constant(3))(); // check task completion every N messages
  IntColumn get injectionDepth =>
      integer().withDefault(const Constant(4))(); // how many messages from end to inject (0=strongest)

  TextColumn get servedAmbition => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  TextColumn get origin => text().nullable()();

  TextColumn get status => text().nullable()();

  DateTimeColumn get endedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class StoryProjects extends Table {
  TextColumn get id => text()();
  TextColumn get title => text().withDefault(const Constant('Untitled Story'))();
  TextColumn get data => text()(); // Full StoryProject JSON blob
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('GroupMemberRow')
class GroupMembers extends Table {
  TextColumn get id => text()(); // UUID PK — stable for this member *inside this group only*
  TextColumn get groupId => text()(); // references Groups.id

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

  TextColumn get avatarFilename => text().nullable()();

  TextColumn get ttsVoice => text().nullable()();

  TextColumn get lorebook => text().nullable()(); // JSON (same shape as Characters.lorebook)
  TextColumn get worldNames => text().withDefault(const Constant('[]'))(); // JSON array

  TextColumn get frontPorchExtensions => text().nullable()();
  TextColumn get rawExtensions => text().nullable()();

  TextColumn get memberState => text().withDefault(const Constant('{}'))();

  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  IntColumn get createdAt => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

class WebAuthCredentials extends Table {
  TextColumn get id => text()(); // always 'local' for the single host account
  TextColumn get username => text()();
  TextColumn get passwordHash => text()(); // Argon2id PHC string (hashlib)
  TextColumn get totpSecret => text().nullable()(); // base32, only if 2FA set up
  BoolColumn get totpEnabled => boolean().withDefault(const Constant(false))();
  TextColumn get recoveryCodes => text().nullable()(); // JSON array of Argon2id-hashed single-use codes
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class WebAuthSessions extends Table {
  TextColumn get id => text()(); // internal row uuid (NOT the cookie value)
  TextColumn get tokenHash => text()(); // SHA-256 hex of the raw cookie token
  TextColumn get userId => text()(); // -> web_auth_credentials.id
  IntColumn get createdAt => integer().withDefault(const Constant(0))();
  IntColumn get lastSeenAt => integer().withDefault(const Constant(0))();
  IntColumn get expiresAt => integer().withDefault(const Constant(0))();
  TextColumn get userAgent => text().nullable()();
  TextColumn get ip => text().nullable()();
  BoolColumn get revoked => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}
