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

import 'package:drift/drift.dart' as drift;
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import 'package:front_porch_ai/database/database.dart' hide AvatarImage, World;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/group_memory.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';
import 'package:front_porch_ai/services/group_chat_repository.dart';

class CastCollapse {
  CastCollapse(this._door, this._d);

  final CastDoor _door;
  final CastDeps _d;

  ChatSessionState get _session => _d.session;
  CastShellHooks get _h => _d.hooks;

  Future<bool> collapseGroupToSolo(GroupChatRepository groupRepo) async {
    final group = _session.activeGroup;
    final sessionId = _session.currentSessionId;
    if (group == null || sessionId == null) return false;
    if (_session.groupCharacters.length != 1) return false;

    final sole = _session.groupCharacters.first;
    final soleId = _d.characterIdFor(sole); // member instance id (mid)
    final soleKey = _door.memory.keyFor(sole);

    final rows = await groupRepo.getMembersForGroup(group.id);
    String? originStamp;
    for (final m in rows) {
      if (m.id == soleId) {
        originStamp = m.originStableId;
        break;
      }
    }
    final origin = MemberOriginResolver.resolve(
      stampedOriginStableId: originStamp,
      memberName: sole.name,
      libraryCharacters: _d.characters()?.characters ?? const <CharacterCard>[],
    );
    if (origin == null || origin.dbId == null) {
      debugPrint('[Cast] collapse skipped: ${sole.name} origin unresolvable');
      _door.guests.setStatus(
        '⚠ Couldn’t match ${sole.name} back to a library character, so this '
        'stays a group. (Re-import or rename it to match the original.)',
        isError: true,
      );
      _d.notify();
      return false;
    }

    final groupSessions = await _d.db.getSessionsForGroup(group.id);
    if (groupSessions.length > 1) {
      debugPrint(
        '[Cast] collapse skipped: group "${group.name}" has '
        '${groupSessions.length} sessions — not auto-dissolving (would lose history)',
      );
      _door.guests.setStatus(
        '⚠ This group has other saved conversations, so it can’t auto-collapse '
        'to a 1:1. Delete the other group chats first.',
        isError: true,
      );
      _d.notify();
      return false;
    }

    final originId = _d.characterIdFor(origin);
    final restoreSurvivor = _d.graph().carries.captureSurvivor(soleId);
    String soleLegacyPers = '';
    String soleLegacyScen = '';
    ChatGenerationSettings? settings;
    try {
      final sessRow = await _d.db.getSessionById(sessionId);
      if (sessRow != null) {
        final current = ChatGenerationSettings.fromJsonString(
          sessRow.generationSettings,
        );
        settings = current
          ..soloScenario = current.groupScenarios[soleId]
          ..groupScenarios = {}
          ..soloBot = current.groupBots[soleId]
          ..groupBots = {};
        soleLegacyPers = _h.parseJsonMap(sessRow.groupEvolvedPersonalities)[soleId] ?? '';
        soleLegacyScen = _h.parseJsonMap(sessRow.groupEvolvedScenarios)[soleId] ?? '';
      }
    } catch (_) {
      /* no-op */
    }

    final reHomed = await _d.db.transaction(() async {
      final moved = await _d.db.patchSession(
      SessionsCompanion(
        id: drift.Value(sessionId),
        groupId: const drift.Value(null),
        characterId: drift.Value(origin.dbId),
        groupRealismState: const drift.Value('{}'),
          generationSettings: settings == null
              ? const drift.Value.absent()
              : drift.Value(settings.toJsonString()),
          createdAt: drift.Value(DateTime.now()),
        updatedAt: drift.Value(DateTime.now()),
      ),
      );
      if (moved && (settings?.soloScenario != null || settings?.soloBot != null)) {
        // Preserve attribution to the surviving speaker across the
        // instance-id change. Departed members keep their historical ids.
        await (_d.db.update(_d.db.messages)..where(
              (row) =>
                  row.sessionId.equals(sessionId) &
                  row.characterId.equals(soleId) &
                  row.isUser.equals(false),
            ))
            .write(MessagesCompanion(characterId: drift.Value(originId)));
      }
      return moved;
    });
    if (!reHomed) {
      debugPrint('[Cast] collapse aborted: re-home patchSession matched no row');
      _d.notify();
      return false;
    }

    await groupRepo.delete(group.id);

    try {
      await _d.db.reassignObjectives(soleId, originId, chatId: sessionId);
      await _d.db.reassignGrowthRings(soleId, originId, sessionId: sessionId);
      for (final from in {soleKey, ...legacyGroupMemoryBuckets(group.id)}) {
        if (from != originId) {
          await _d.db.reassignEmbeddings(from, originId, chatId: sessionId);
        }
      }
      await _door.roster.moveJournalCards(sessionId, soleId, originId);
      await _d.db.deleteDataBankEntriesForCharacter(soleId);
    } catch (e) {
      debugPrint('[Cast] state re-key (non-fatal): $e');
    }

    // The outgoing flush in setActiveCharacter still has this session id.
    // Give that flush the converted snapshot so it cannot undo the patch.
    if (settings != null) {
      _d.turn().deps.doors.sessions().genSettings = settings;
    }

    await _h.setActiveCharacter(origin);
    if (_session.currentSessionId != sessionId) {
      await _h.loadSession(sessionId);
    }

    restoreSurvivor();

    if (soleLegacyPers.isNotEmpty || soleLegacyScen.isNotEmpty) {
      await _d.db.patchSession(
        SessionsCompanion(
          id: drift.Value(sessionId),
          evolvedPersonality: drift.Value(soleLegacyPers),
          evolvedScenario: drift.Value(soleLegacyScen),
          groupEvolvedPersonalities: const drift.Value('{}'),
          groupEvolvedScenarios: const drift.Value('{}'),
        ),
      );
    }
    await _d.growthDesk().refreshCache();
    await _d.saveChat();
    _d.notify();
    debugPrint('[Cast] collapsed group "${group.name}" → 1:1 with ${origin.name}');
    return true;
  }

  Future<void> carryHostStateIntoForkedGroup(String hostName, String originalCharId, String? hostSessionId, Map<String, dynamic> state) async {
    if (_session.activeGroup == null) return;
    CharacterCard? hostMember;
    for (final c in _session.groupCharacters) {
      if (c.name == hostName) {
        hostMember = c;
        break;
      }
    }
    if (hostMember == null) return; // host member not found: don't mis-key
    final hostId = _d.characterIdFor(hostMember);
    _d.graph().carries.carryHostScalars(hostId, state);

    final sessionId = _session.currentSessionId;
    if (hostSessionId != null && sessionId != null) {
      await _d.growthStore().carryOwnerGrowth(
        fromSessionId: hostSessionId,
        fromCharId: originalCharId,
        toSessionId: sessionId,
        toCharId: hostId,
        fromIsGroup: false,
        toIsGroup: true,
      );
      await _d.growthDesk().refreshCache();
      await _copyObjectives(originalCharId, hostSessionId, hostId);
      try {
        for (final card in await _d.journal().cardsFor(hostSessionId, originalCharId)) {
          await _d.db.insertJournalCard(
            JournalMemoriesCompanion(
              sessionId: drift.Value(_session.currentSessionId!),
              characterId: drift.Value(hostId),
              content: drift.Value(card.content),
              category: drift.Value(card.category),
              emotionLabel: drift.Value(card.emotionLabel),
              emotionIntensity: drift.Value(card.emotionIntensity),
              originalEmotionLabel: drift.Value(card.originalEmotionLabel),
              sourceMessageIds: drift.Value(card.sourceMessageIds),
              metadata: drift.Value(card.metadata),
              heat: drift.Value(card.heat),
              pinned: drift.Value(card.pinned),
              accessCount: drift.Value(card.accessCount),
              embedding: drift.Value(card.embedding),
              dimensions: drift.Value(card.dimensions),
              lastAccessedAt: drift.Value(card.lastAccessedAt),
            ),
          );
        }
      } catch (e) {
        debugPrint('[Cast] host journal carry-on-fork (non-fatal): $e');
      }
      try {
        await _d.db.copyEmbeddingsForSession(
          originalCharId,
          hostSessionId,
          toCharacterId: _door.memory.keyFor(hostMember),
          toSessionId: _session.currentSessionId!,
        );
      } catch (e) {
        debugPrint('[Cast] host RAG carry-on-fork (non-fatal): $e');
      }
    }

    await _d.saveChat();
    _d.notify();
  }

  Future<void> _copyObjectives(String originalCharId, String hostSessionId, String hostId) async {
    final origObjs = await _d.db.getObjectivesForCharacter(originalCharId, chatId: hostSessionId);
    for (final o in origObjs) {
      await _d.db.insertObjective(
        ObjectivesCompanion.insert(
          id: const Uuid().v4(),
          characterId: hostId,
          objective: o.objective,
          chatId: drift.Value(_session.currentSessionId),
          tasks: drift.Value(o.tasks),
          active: drift.Value(o.active),
          isPrimary: drift.Value(o.isPrimary),
          checkFrequency: drift.Value(o.checkFrequency),
          injectionDepth: drift.Value(o.injectionDepth),
          servedAmbition: drift.Value(o.servedAmbition),
          origin: drift.Value(objectiveOrigin(o)),
          status: drift.Value(o.status),
          createdAt: drift.Value(o.createdAt),
          endedAt: drift.Value(o.endedAt),
        ),
      );
    }
  }
}
