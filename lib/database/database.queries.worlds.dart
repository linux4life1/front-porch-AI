// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// World, chat-world attachment, and biome-span queries (Living Worlds).

part of 'database.dart';

extension AppDatabaseWorldQueries on AppDatabase {
  Future<List<World>> getAllWorlds() => (select(worlds)..where((w) => w.deletedAt.isNull())).get();

  Future<String> insertWorld(WorldsCompanion world) async {
    final id = world.id.present ? world.id.value : _uuid.v4();
    world = world.copyWith(id: Value(id));
    await into(worlds).insert(world);
    await bumpSyncVersion();
    return id;
  }

  Future<bool> updateWorld(WorldsCompanion world) async {
    final result = await update(worlds).replace(world);
    await bumpSyncVersion();
    return result;
  }

  Future<int> deleteWorldById(String id) async {
    final count = await (delete(worlds)..where((w) => w.id.equals(id))).go();
    await bumpSyncVersion();
    return count;
  }

  Future<void> deleteWorldTree(List<String> ids) async {
    if (ids.isEmpty) return;
    await transaction(() async {
      await (delete(chatWorlds)..where((t) => t.worldId.isIn(ids))).go();
      await (delete(worlds)..where((w) => w.id.isIn(ids))).go();
    });
    await bumpSyncVersion();
  }

  Future<World?> getWorldByName(String name) =>
      (select(worlds)..where((w) => w.name.equals(name) & w.deletedAt.isNull())).getSingleOrNull();

  Future<World?> getWorldById(String id) =>
      (select(worlds)..where((w) => w.id.equals(id) & w.deletedAt.isNull())).getSingleOrNull();

  Future<List<String>> getWorldIdsForChat(String chatId) async {
    final slots = await getChatWorldAttachments(chatId);
    return slots.allIds;
  }

  Future<ChatPlaceSlots> getChatWorldAttachments(String chatId) async {
    final rows =
        await (select(chatWorlds)
              ..where((t) => t.chatId.equals(chatId))
              ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
            .get();
    String? primaryId;
    final loreIds = <String>[];
    for (final r in rows) {
      if (r.isPrimary && primaryId == null) {
        primaryId = r.worldId;
      } else {
        loreIds.add(r.worldId);
      }
    }
    return ChatPlaceSlots(primaryId: primaryId, loreIds: loreIds);
  }

  Future<void> setChatWorldAttachments(String chatId, {String? primaryId, List<String> loreIds = const []}) async {
    final cleanLore = [
      for (final id in loreIds)
        if (id.isNotEmpty && id != primaryId) id,
    ];
    final primary = (primaryId != null && primaryId.isNotEmpty) ? primaryId : null;
    await transaction(() async {
      await (delete(chatWorlds)..where((t) => t.chatId.equals(chatId))).go();
      if (primary != null) {
        await into(chatWorlds).insert(
          ChatWorldsCompanion.insert(
            id: _uuid.v4(),
            chatId: chatId,
            worldId: primary,
            sortOrder: const Value(-1),
            isPrimary: const Value(true),
          ),
        );
      }
      var order = 0;
      for (final wid in cleanLore) {
        await into(chatWorlds).insert(
          ChatWorldsCompanion.insert(
            id: _uuid.v4(),
            chatId: chatId,
            worldId: wid,
            sortOrder: Value(order++),
            isPrimary: const Value(false),
          ),
        );
      }
    });
    await bumpSyncVersion();
  }

  Future<void> setChatWorlds(String chatId, List<String> worldIds) async {
    final climateOn = <String>{};
    if (worldIds.isNotEmpty) {
      final worlds = await (select(this.worlds)..where((w) => w.id.isIn(worldIds))).get();
      for (final w in worlds) {
        if (w.climateEnabled) climateOn.add(w.id);
      }
    }
    final slots = partitionLinkedPlaces(worldIds: worldIds, isClimateEnabled: climateOn.contains);
    await setChatWorldAttachments(chatId, primaryId: slots.primaryId, loreIds: slots.loreIds);
  }

  Future<void> deleteChatWorldLinksForWorld(String worldId) async {
    await (delete(chatWorlds)..where((t) => t.worldId.equals(worldId))).go();
    await bumpSyncVersion();
  }

  Future<int> stripWorldRefsFromCharactersAndGroups({required Set<String> ids, required Set<String> names}) async {
    if (ids.isEmpty && names.isEmpty) return 0;
    var touched = 0;
    final charRows = await customSelect(
      'SELECT id, world_names, lore_world_names FROM characters '
      'WHERE deleted_at IS NULL',
    ).get();
    for (final row in charRows) {
      final id = row.data['id']?.toString();
      final raw = row.data['world_names']?.toString() ?? '[]';
      final next = _filterWorldRefJson(raw, ids: ids, names: names);
      final rawLore = row.data['lore_world_names']?.toString();
      final nextLore = rawLore == null ? null : _filterWorldRefJson(rawLore, ids: ids, names: names);
      if (next == null && nextLore == null) continue;
      await customStatement(
        'UPDATE characters SET world_names = ?, lore_world_names = ? '
        'WHERE id = ?',
        [next ?? raw, nextLore ?? rawLore, id],
      );
      touched++;
    }
    final groupRows = await customSelect(
      'SELECT id, world_ids, lore_world_ids FROM groups '
      'WHERE deleted_at IS NULL',
    ).get();
    for (final row in groupRows) {
      final id = row.data['id']?.toString();
      final raw = row.data['world_ids']?.toString() ?? '[]';
      final next = _filterWorldRefJson(raw, ids: ids, names: names);
      final rawLore = row.data['lore_world_ids']?.toString();
      final nextLore = rawLore == null ? null : _filterWorldRefJson(rawLore, ids: ids, names: names);
      if (next == null && nextLore == null) continue;
      await customStatement('UPDATE groups SET world_ids = ?, lore_world_ids = ? WHERE id = ?', [
        next ?? raw,
        nextLore ?? rawLore,
        id,
      ]);
      touched++;
    }
    if (touched > 0) await bumpSyncVersion();
    return touched;
  }

  String? _filterWorldRefJson(String raw, {required Set<String> ids, required Set<String> names}) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return null;
      final kept = <String>[];
      var changed = false;
      for (final e in decoded) {
        final s = e?.toString() ?? '';
        if (s.isEmpty) continue;
        if (ids.contains(s) || names.contains(s)) {
          changed = true;
          continue;
        }
        kept.add(s);
      }
      if (!changed) return null;
      return jsonEncode(kept);
    } catch (_) {
      return null;
    }
  }

  Future<List<String>> chatIdsWithoutSetting() async {
    final rows = await customSelect(
      'SELECT chat_id FROM chat_worlds GROUP BY chat_id '
      'HAVING MAX(is_primary) = 0',
    ).get();
    return [for (final r in rows) r.data['chat_id'].toString()];
  }

  Future<void> insertBiomeSpan({
    required String chatId,
    required int effectiveFromDay,
    required String biomeJson,
  }) async {
    await transaction(() async {
      await (delete(
        chatBiomeSpans,
      )..where((t) => t.chatId.equals(chatId) & t.effectiveFromDay.equals(effectiveFromDay))).go();
      await into(chatBiomeSpans).insert(
        ChatBiomeSpansCompanion.insert(
          id: _uuid.v4(),
          chatId: chatId,
          effectiveFromDay: effectiveFromDay,
          biomeJson: biomeJson,
        ),
      );
      await bumpSyncVersion();
    });
  }

  Future<List<ChatBiomeSpan>> getBiomeSpansForChat(String chatId) async {
    return (select(chatBiomeSpans)
          ..where((t) => t.chatId.equals(chatId))
          ..orderBy([(t) => OrderingTerm.asc(t.effectiveFromDay)]))
        .get();
  }
}
