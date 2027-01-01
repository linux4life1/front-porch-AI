// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/story/slop_check.dart';

/// A user-owned local editing preference, never part of a generation prompt.
class SlopException {
  const SlopException(this.speakerKey, this.speaker, this.phrase);

  final String speakerKey;
  final String speaker;
  final String phrase;

  static String keyFor(ChatMessage reply) => reply.characterId == null ? 'name:${reply.sender}' : 'id:${reply.characterId}';

  Map<String, String> toJson() => {'speakerKey': speakerKey, 'speaker': speaker, 'phrase': phrase};
}

/// Local to this library and exact session. Do not carry exceptions into a
/// new or forked conversation, or into the story writing checker.
class SlopExceptionStore {
  SlopExceptionStore(this.storage);

  final StorageService storage;
  static const maxEntries = 100;
  static const maxPhraseLength = 256;

  String _key(String sessionId) =>
      storage.realismSettings.k('chat_slop_exceptions.${base64Url.encode(utf8.encode(jsonEncode([storage.rootPath, sessionId])))}');

  List<SlopException> read(String? sessionId) {
    if (sessionId == null) return const [];
    try {
      final value = storage.realismSettings.prefs?.getString(_key(sessionId));
      if (value == null) return const [];
      final rows = jsonDecode(value);
      if (rows is! List) return const [];
      return [
        for (final row in rows.take(maxEntries))
          if (row is Map &&
              row['speakerKey'] is String &&
              row['speaker'] is String &&
              row['phrase'] is String &&
              (row['phrase'] as String).isNotEmpty &&
              (row['phrase'] as String).length <= maxPhraseLength)
            SlopException(row['speakerKey'] as String, row['speaker'] as String, row['phrase'] as String),
      ];
    } catch (_) {
      return const [];
    }
  }

  Iterable<String> accepted(String? sessionId, ChatMessage reply) =>
      read(sessionId).where((e) => e.speakerKey == SlopException.keyFor(reply)).map((e) => e.phrase);

  Future<void> add(String sessionId, ChatMessage reply, String phrase, {String? speakerKey}) async {
    if (phrase.trim().isEmpty || phrase.length > maxPhraseLength) {
      throw StateError('This passage is too long to mark as intentional.');
    }
    final entries = read(sessionId);
    final key = speakerKey ?? SlopException.keyFor(reply);
    if (entries.any((e) => e.speakerKey == key && normalizeSlopPhrase(e.phrase) == normalizeSlopPhrase(phrase))) return;
    if (entries.length >= maxEntries) throw StateError('Remove an intentional phrase before adding another.');
    await _write(sessionId, [...entries, SlopException(key, reply.sender, phrase)]);
  }

  Future<void> remove(String sessionId, String speakerKey, String phrase) async {
    final entries = read(sessionId).toList()..removeWhere((e) => e.speakerKey == speakerKey && normalizeSlopPhrase(e.phrase) == normalizeSlopPhrase(phrase));
    await _write(sessionId, entries);
  }

  Future<void> clear(String sessionId) async {
    if (storage.realismSettings.prefs?.containsKey(_key(sessionId)) != true) return;
    await _write(sessionId, const []);
  }

  Future<void> _write(String sessionId, List<SlopException> entries) async {
    final prefs = storage.realismSettings.prefs;
    if (prefs == null) throw StateError('Local preferences are unavailable.');
    final key = _key(sessionId);
    final ok = entries.isEmpty ? await prefs.remove(key) : await prefs.setString(key, jsonEncode(entries.map((e) => e.toJson()).toList()));
    if (!ok) throw StateError('Could not save intentional phrases.');
  }
}
