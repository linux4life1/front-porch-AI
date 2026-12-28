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

import 'dart:isolate';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/app_version.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat_import_busy.dart';
import 'package:front_porch_ai/services/chat/chat_readable_export.dart';
import 'package:front_porch_ai/services/chat/fpchat_cast.dart';
import 'package:front_porch_ai/services/chat/fpchat_codec.dart';
import 'package:front_porch_ai/services/chat/fpchat_format.dart';
import 'package:front_porch_ai/services/chat/generation_metadata.dart';
import 'package:front_porch_ai/services/chat/session_state.dart';
import 'package:front_porch_ai/utils/character_id.dart';

import 'chat_importer.dart';
import 'package_extras.dart';
import 'package_images.dart';
import 'transfer_host.dart';

class ChatPackager {
  ChatPackager(this._session, this._host, {required ChatImporter importer})
    : _importer = importer,
      _extras = PackageExtras(_session, _host);

  final ChatSessionState _session;
  final TransferHost _host;
  final ChatImporter _importer;
  final PackageExtras _extras;

  bool _movingChats = false;

  String? exportToSillyTavern() {
    if (_session.messages.isEmpty) return null;
    final personaName = _host.personas.persona.name.trim();
    final userName = personaName.isEmpty ? 'User' : personaName;
    final charName =
        _session.activeCharacter?.name ??
        _session.activeGroup?.name ??
        'Character';
    return encodeSillyTavernJsonl(
      List<ChatMessage>.from(_session.messages),
      userName: userName,
      characterName: charName,
    );
  }

  Future<ChatReadableExportInput?> readableExportInput({
    String? platformLabel,
  }) async {
    if (_session.messages.isEmpty) return null;
    final personaName = _host.personas.persona.name.trim();
    final userName = personaName.isEmpty ? 'User' : personaName;
    final group = _session.activeGroup;
    final char = _session.activeCharacter;
    final charName = char?.name ?? group?.name ?? 'Character';
    final sessionId = _session.currentSessionId;
    final sessionMs = int.tryParse(sessionId ?? '') ?? 0;
    String prompt = '';
    var groupPrompt = false;
    if (group != null) {
      groupPrompt = true;
      prompt = group.systemPrompt.trim().isNotEmpty
          ? group.systemPrompt
          : _host.storage.generationSettings.groupSystemPrompt;
    } else if (char != null) {
      final source = _host.sessions().genSettings.systemPromptSource;
      prompt = source != 'user' && char.systemPrompt.isNotEmpty
          ? char.systemPrompt
          : _host.storage.generationSettings.systemPrompt;
      prompt = _host.storage.generationSettings.withSystemPromptAddition(
        prompt,
      );
    }
    final live = await captureGenerationMetadata(
      storage: _host.storage,
      sessionSettings: _host.sessions().genSettings,
    );
    return ChatReadableExportInput(
      messages: List<ChatMessage>.from(_session.messages),
      characterName: charName,
      userName: userName,
      exportedAt: DateTime.now(),
      sessionStartedAt: sessionMs > 0
          ? DateTime.fromMillisecondsSinceEpoch(sessionMs)
          : null,
      characterVersion: char?.characterVersion,
      characterId: char?.stableGroupId,
      systemPrompt: prompt,
      groupPrompt: groupPrompt,
      liveGeneration: live,
      platformLabel: platformLabel,
    );
  }

  Future<String?> exportPlainText({String? platformLabel}) async {
    final input = await readableExportInput(platformLabel: platformLabel);
    if (input == null) return null;
    return encodeChatPlainText(input);
  }

  Future<String?> exportHtml({String? platformLabel}) async {
    final input = await readableExportInput(platformLabel: platformLabel);
    if (input == null) return null;
    return encodeChatHtml(input);
  }

  Future<Uint8List?> exportToFpchat() async {
    if (_session.messages.isEmpty) return null;
    if (_session.activeCharacter == null && _session.activeGroup == null) {
      return null;
    }

    final laneA = <Map<String, dynamic>>[];
    final extras = <Map<String, dynamic>>[];
    final images = <String, List<int>>{};

    for (var i = 0; i < _session.messages.length; i++) {
      final m = _session.messages[i];
      laneA.add(laneAMessage(m));
      extras.add(messagesExtraEntry(i, m));
      await collectFpchatMessageImage(m, images);
    }

    final char = _session.activeCharacter;
    final growth = await _extras.exportGrowth();
    final objectives = await _extras.exportObjectives();
    final group = _session.activeGroup;
    final fpai = <String, dynamic>{
      'version': 1,
      'kind': 'timeline',
      'app_version': appVersion,
      'schema_version': _host.db().schemaVersion,
      'stamp_version': kFpchatStampVersion,
      'character': {
        if (char != null) ...{
          'name': char.name,
          'stable_group_id': char.stableGroupId,
        },
        if (group != null) 'group_id': group.id,
        if (group != null) 'group_name': group.name,
      },
      'session': _host.sessions().seed.captureHead(),
      kFpchatCastKey: _captureCastForPackage(),
      'messages_extra': extras,
      'journal': await _extras.exportJournalCards(),
      if (growth.isNotEmpty) 'growth': growth,
      if (objectives.isNotEmpty) 'objectives': objectives,
    };

    final root = <String, dynamic>{
      'format': kFpchatFormatId,
      'version': kFpchatFormatVersion,
      'chat_metadata': {'note_prompt': '', 'note_interval': 0},
      'messages': laneA,
      'fpai': fpai,
    };

    final payload = Map<String, dynamic>.from(root);
    final imageCopy = <String, List<int>>{
      for (final e in images.entries) e.key: List<int>.from(e.value),
    };
    return Isolate.run(
      () => encodeFpchatZip(chatJson: payload, images: imageCopy),
    );
  }

  List<Map<String, dynamic>> _captureCastForPackage() {
    if (_session.activeGroup != null) {
      return [
        for (final c in _session.groupCharacters)
          encodeFpchatCastMember(
            id: _host.characterIdFor(c),
            name: c.name,
            lite: c.isLite,
          ),
      ];
    }
    return [
      for (final g in _host.sceneGuests.cards)
        encodeFpchatCastMember(
          id: _host.characterIdFor(g),
          name: g.name,
          lite: true,
        ),
    ];
  }

  void debugSeedTranscript(List<ChatMessage> msgs) {
    _session.messages
      ..clear()
      ..addAll(msgs);
  }

  bool tryBeginMovingChats() {
    if (_movingChats) return false;
    _movingChats = true;
    return true;
  }

  void endMovingChats() => _movingChats = false;

  Future<List<Uint8List>> exportChatPackagesOf(CharacterCard card) async {
    if (_host.turn().isTurnBusy) throw ChatImportBusy();
    final sessions = await _host.sessions().loader.getSessionsForId(
      card.stableGroupId,
    );
    if (sessions.isEmpty) return const [];
    final packages = <Uint8List>[];
    await _host.setActiveCharacter(card);
    for (final s in sessions) {
      await _host.sessions().loader.loadSession(s['id'] as String);
      final bytes = await exportToFpchat();
      if (bytes != null) packages.add(bytes);
    }
    return packages;
  }

  Future<int> importChatPackagesOnto(
    CharacterCard card,
    List<Uint8List> packages, {
    void Function(int done, int total)? onProgress,
  }) async {
    if (packages.isEmpty) return 0;
    final hadChats = (await _host.sessions().loader.getSessionsForId(
      card.stableGroupId,
    )).isNotEmpty;
    await _host.setActiveCharacter(card);
    final opening = hadChats ? null : _session.currentSessionId;
    var restored = 0;
    for (final bytes in packages.reversed) {
      final result = await _importer.importChatPackage(
        bytes,
        onCharacterMismatch: (_, _) async => true,
      );
      if (result.fullRestore) restored++;
      onProgress?.call(restored, packages.length);
    }
    if (opening != null && opening != _session.currentSessionId) {
      await _host.deleteSessionQuietly(opening);
    }
    return restored;
  }

  Future<int> copyChatsForEnhance({
    required CharacterCard from,
    required CharacterCard to,
    void Function(int done, int total)? onProgress,
  }) async {
    if (_host.turn().isTurnBusy) throw ChatImportBusy();
    if (from.dbId != null && from.dbId == to.dbId) {
      throw ArgumentError('copyChatsForEnhance needs two different characters');
    }
    final packages = await exportChatPackagesOf(from);
    return importChatPackagesOnto(to, packages, onProgress: onProgress);
  }
}
