// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../../../database/character_voice_receipts.dart';
import '../../../database/database.dart';
import '../../../models/models.dart' show CharacterCard, CardCast, ScenarioCardSnapshot, ScenarioCast, castKey, readGroupScenarios;
import '../../storage/file_publication_lock.dart';
import '../zonos_engine.dart';
import '../zonos_voice_catalog.dart';

typedef CastCards = Iterable<CharacterCard> Function();

typedef SavedVoice = ({String id, String name, String rawName, String usage, String locations});

class VoiceLibrary {
  VoiceLibrary(this._renderer, this._saveDatabase, this._onChanged, {this._castCards});

  final CastCards? _castCards;

  final ZonosEngine _renderer;
  final AppDatabase? Function()? _saveDatabase;
  final void Function() _onChanged;
  bool libraryFull = false;
  int reserved = 0;

  Future<void> refreshCapacity() async {
    final slots = await (await _renderer.voiceCatalog()).occupancy;
    libraryFull = slots.total >= ZonosVoiceCatalog.maxVoices;
    reserved = slots.reserved;
  }

  Future<Uint8List> recoverPreview(String owner, String target, String operation) async {
    if (await _database.pendingCharacterVoiceOperation(target) == operation) {
      final embedding = await (await _renderer.voiceCatalog()).reservedEmbedding(owner, target, operation);
      if (embedding != null) return embedding;
    }
    throw StateError('This take expired or belongs to another editor.');
  }

  AppDatabase get _database {
    final db = _saveDatabase?.call();
    if (db == null) throw StateError('The character database is unavailable.');
    return db;
  }

  // Hold across verification AND the editor write, including portrait encoding.
  // Use a separate lock so the save can read the catalog. Always acquire this
  // before the catalog and SQLite locks, including in a second app process.
  Future<T> _guardAssignments<T>(Future<T> Function(ZonosVoiceCatalog) action, {bool deleting = false}) async {
    final catalog = await _renderer.voiceCatalog();
    await catalog.directory.create(recursive: true);
    return withFilePublicationLock(
      File(p.join(catalog.directory.path, '.assignments.lock')),
      () => action(catalog),
      busyMessage: deleting ? 'A voice is being assigned or deleted. Try again in a moment.' : null,
    );
  }

  Future<T> withAssignment<T>(String? id, String? original, Future<T> Function() save) async {
    if (id == null || id == original || !id.startsWith('zonos-ref-')) return save();
    return withAssignments([id], save);
  }

  Future<T> withAssignments<T>(Iterable<String?> selected, Future<T> Function() save) async {
    final ids = selected.whereType<String>().where((id) => id.startsWith('zonos-ref-')).toSet();
    if (ids.isEmpty) return save();
    return _guardAssignments((catalog) async {
      await catalog.requireInstalled(ids);
      return save();
    });
  }

  Future<Map<String, String>> _usage(AppDatabase db, {Map<String, String>? locations}) async {
    final result = <String, List<String>>{};
    if (_renderer.globalVoice.isNotEmpty) result[_renderer.globalVoice] = ['Global voice'];
    final rows = await db.customSelect('''
      SELECT tts_voice AS id, COUNT(*) AS n, 'character' AS source, GROUP_CONCAT(name, ', ') AS names FROM characters
      WHERE deleted_at IS NULL AND tts_voice LIKE 'zonos-ref-%' GROUP BY tts_voice
      UNION ALL
      SELECT m.tts_voice, COUNT(*), 'private member', GROUP_CONCAT(m.name || ' in ' || g.name, ', ') FROM group_members m
      JOIN groups g ON g.id = m.group_id WHERE g.deleted_at IS NULL AND m.tts_voice LIKE 'zonos-ref-%' GROUP BY m.tts_voice
    ''').get();
    for (final row in rows) {
      final id = row.read<String>('id');
      if (locations != null) {
        final names = row.read<String>('names');
        locations.update(id, (prior) => '$prior, $names', ifAbsent: () => names);
      }
      final count = row.read<int>('n');
      final source = row.read<String>('source');
      (result[id] ??= []).add('$count $source${count == 1 ? '' : 's'}');
    }
    await _addCastUsage(db, result, locations);
    return result.map((key, value) => MapEntry(key, value.join(', ')));
  }

  Future<void> _addCastUsage(AppDatabase db, Map<String, List<String>> result, Map<String, String>? locations) async {
    // Library extensions live in the loaded PNGs. Private copies and saved
    // conversations hold independent JSON, including overrides per chat.
    // Check this in the deletion transaction too, never trust a previous list.
    final casts = <String, List<String>>{};
    void record(String where, Iterable<ScenarioCast> sources) {
      final ids = {
        for (final cast in sources)
          for (final role in cast.roles)
            if (role.voice.startsWith('zonos-ref-')) role.voice,
      };
      for (final id in ids) {
        (casts[id] ??= []).add(where);
      }
    }

    final saved = await db.customSelect('''
      SELECT m.name || ' in ' || g.name AS location, m.raw_extensions AS data, 0 AS chat
      FROM group_members m JOIN groups g ON m.group_id = g.id
      WHERE g.deleted_at IS NULL AND instr(m.raw_extensions, 'zonos-ref-') > 0
      UNION ALL
      SELECT COALESCE(c.name, g.name, 'Scenario') || ' · ' || COALESCE(NULLIF(s.name, ''), s.id), s.generation_settings, 1
      FROM sessions s
      LEFT JOIN characters c ON c.id = s.character_id
      LEFT JOIN groups g ON g.id = s.group_id
      WHERE s.deleted_at IS NULL AND c.deleted_at IS NULL AND g.deleted_at IS NULL
        AND instr(s.generation_settings, 'zonos-ref-') > 0
    ''').get();
    for (final row in saved) {
      final String label = row.read<String>('location');
      try {
        final data = jsonDecode(row.read<String>('data'));
        if (data is! Map) continue;
        if (row.read<int>('chat') == 0) {
          record(label, [ScenarioCast.read(data[castKey])]);
        } else {
          final solo = ScenarioCardSnapshot.fromJson(data['scenario_card']);
          record(label, [if (solo != null) solo.cast, for (final member in readGroupScenarios(data['group_scenario_cards']).values) member.cast]);
        }
      } on FormatException {
        // Malformed metadata cannot assign a voice during playback either.
        continue;
      }
    }
    for (final card in _castCards?.call() ?? const <CharacterCard>[]) {
      if (card.rawExtensions?.containsKey(castKey) == true) record(card.name, [card.voiceCast]);
    }
    for (final entry in casts.entries) {
      final count = entry.value.length;
      (result[entry.key] ??= []).add('$count Scenario cast${count == 1 ? '' : 's'}');
      if (locations != null) {
        final names = entry.value.join(', ');
        locations.update(entry.key, (prior) => '$prior, $names', ifAbsent: () => names);
      }
    }
  }

  Future<String?> missingVoice(String id) async {
    if (!id.startsWith('zonos-ref-')) return null;
    await _renderer.refreshVoices();
    final voices = _renderer.availableVoices;
    if (voices.any((voice) => voice.id == id)) return null;
    final fallback = voices.where((voice) => voice.id == _renderer.globalVoice).firstOrNull ?? voices.first;
    return 'This voice isn’t installed on this computer. ZONOS3 uses ${fallback.name} without the character accent. Choose a replacement or use the global voice.';
  }

  Future<List<SavedVoice>> library() async {
    await refreshCapacity();
    await _renderer.refreshVoices();
    final locations = <String, String>{};
    final usage = await _usage(_database, locations: locations);
    return [
      for (final v in _renderer.availableVoices)
        if (v.id.startsWith('zonos-ref-'))
          (id: v.id, name: v.name, rawName: v.originalName ?? v.name, usage: usage[v.id] ?? '', locations: locations[v.id] ?? ''),
    ];
  }

  Future<Uint8List> savedSample(String id) async => (await _renderer.voiceCatalog()).originalSample(id);

  Future<void> renameVoice(String id, String name) async {
    await (await _renderer.voiceCatalog()).renameVoice(id, name);
    await _renderer.refreshVoices();
    _onChanged();
  }

  Future<void> deleteVoice(String id) async {
    final db = _database;
    await _guardAssignments(
      (catalog) => catalog.deleteVoice(
        id,
        (remove) => db.transaction(() async {
          // Take SQLite's writer lock before checking current use. A historical
          // receipt proves publication, but is not a live assignment.
          await db.customStatement('DELETE FROM character_voice_receipts WHERE 0');
          final usage = (await _usage(db))[id];
          if (await _renderer.isGlobalVoice(id)) throw StateError('Choose a different global voice before deleting this one.');
          if (usage != null) throw StateError('In use by $usage. Choose another voice there before deleting.');
          await db.customStatement(
            'DELETE FROM character_voice_create_intents WHERE operation IN (SELECT operation FROM character_voice_receipts WHERE voice_id = ?)',
            [id],
          );
          await db.customStatement('DELETE FROM character_voice_receipts WHERE voice_id = ?', [id]);
          await remove();
        }),
      ),
      deleting: true,
    );
    await _renderer.refreshVoices();
    libraryFull = false;
    _onChanged();
  }
}
