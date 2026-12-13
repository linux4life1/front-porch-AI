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

import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' as drift;
import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/database/database.dart' hide AvatarImage, World;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/group_chat_repository.dart';
import 'package:front_porch_ai/services/world_store/group_world_choice.dart';
import 'package:front_porch_ai/utils/utils.dart';

import 'entry_door.dart';

class GroupFork {
  GroupFork(this._door, this._d);

  final EntryDoor _door;
  final EntryDeps _d;

  ChatSessionState get _session => _d.session;
  EntryServices get _s => _d.services;
  SessionStore get _store => _d.sessions();
  CastDoor get _cast => _s.cast();
  AppDatabase get _db => _s.db();
  RealismScope get _scope => _s.realism();
  GroupChat? get _activeGroup => _session.activeGroup;
  List<CharacterCard> get _groupCharacters => _session.groupCharacters;
  RelationshipService get _relationshipService => _scope.relationship();
  NsfwService get _nsfwService => _scope.nsfw();
  TimeService get _timeService => _scope.time();
  ChaosModeService get _chaosModeService => _s.chaos();
  ChatPlaceSlots get _places => _s.graph().places.slots;
  Pockets? get _pockets => _s.graph().hostPockets;
  bool get _isTurnBusy => _s.turn().isTurnBusy;
  String _getCharacterIdFromCard(CharacterCard c) => _d.shared.characterIdFor(c);

  bool get _realismChatSwitch => _s.controls().chatRealism;
  bool get _needsSimEnabled => _scope.needsSimEnabled();

  Future<GroupChat?> forkToGroupChat(
    List<CharacterCard> additionalCharacters,
    GroupChatRepository groupRepo, {
    String? groupName,
    String? scenario,
    TurnOrder turnOrder = TurnOrder.roundRobin,
    Map<String, ({String text, bool creative})> entrances = const {},
    Set<String> liteArrivalKeys = const {},
  }) async {
    if (_isTurnBusy) return null;
    if (_session.activeCharacter == null || _s.characters() == null) {
      return null;
    }
    if (_session.messages.isEmpty) return null;
    if (_activeGroup != null) return null;

    final originalCharId = _getCharacterIdFromCard(_session.activeCharacter!);

    final String hostName = _session.activeCharacter!.name;
    final String? hostSessionId = _session.currentSessionId; // 1:1 session (objectives source)
    final Map<String, dynamic> hostState = <String, dynamic>{
      'realismOn': _realismChatSwitch,
      if (_realismChatSwitch) ..._s.snapshot().capture(),
      'needsSimEnabled': _needsSimEnabled,
      'nsfwCooldownEnabled': _nsfwService.storedNsfwCooldownEnabled,
      'passageOfTimeEnabled': _timeService.passageOfTimeEnabled,
      'chaosModeEnabled': _chaosModeService.chaosModeEnabled,
      'chaosPressure': _chaosModeService.chaosPressure,
      'chaosNsfwEnabled': _chaosModeService.chaosNsfwEnabled,
      'authorNote': _store.authorNote,
      'authorNoteStrength': _store.authorNoteStrength,
      'authorNoteEnabled': _store.authorNoteEnabled,
      if (_pockets != null) 'pockets': _pockets!.toJson(),
      'pockets_switch': _s.controls().pocketsChatSwitch,
    };

    final seenMemberIds = <String>{originalCharId};
    final arrivals = <CharacterCard>[
      for (final c in additionalCharacters)
        if (seenMemberIds.add(_getCharacterIdFromCard(c))) c,
    ];

    final name = groupName?.isNotEmpty == true ? groupName! : [_session.activeCharacter!.name, ...arrivals.map((c) => c.name)].join(' & ');

    final group = GroupChat(
      id: 'group_${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      turnOrder: turnOrder,
      scenario: scenario ?? '',
      worldIds: List<String>.of(_session.activeCharacter!.worldNames),
      loreWorldIds: switch (_session.activeCharacter!.loreWorldNames) {
        final lore? => List<String>.of(lore),
        null => null,
      },
      inheritCharacterLorebooks: true,
      baselineRealismState: '{}',
    );
    await groupRepo.save(group);

    bool hasEntrance(CharacterCard c) {
      final entry = entrances[_getCharacterIdFromCard(c)];
      return entry != null &&
          entry.text.trim().isNotEmpty &&
          !(c.isScenarioCard && entry.creative);
    }

    final entranceArrivals = arrivals.where(hasEntrance).toList();
    final silentArrivals = arrivals.where((c) => !hasEntrance(c)).toList();
    final orderedArrivals = [...entranceArrivals, ...silentArrivals];

    final hostMemberId = await _door.roster.createGroupMember(group.id, _session.activeCharacter!,
    );
    final cardSettings = ChatGenerationSettings();
    if (_store.genSettings.soloScenario case final hostScenario?) {
      cardSettings.groupScenarios[hostMemberId] = hostScenario;
    }
    final arrivalIds = <String, String>{};
    if (_store.genSettings.soloBot case final hostBot?) {
      cardSettings.groupBots[hostMemberId] = hostBot;
    }
    for (final c in orderedArrivals) {
      final key = _getCharacterIdFromCard(c);
      final asLite = liteArrivalKeys.contains(key) || (c.dbId != null && liteArrivalKeys.contains(c.dbId));
      final memberId = await _door.roster.createGroupMember(group.id, c, asLite: asLite,
      );
      if (BotCardSnapshot.fromCard(c) case final arrivalBot?) {
        cardSettings.groupBots[memberId] = arrivalBot;
      }
      arrivalIds[key] = memberId;
      if (ScenarioCardSnapshot.fromCard(c) case final arrivalScenario?) {
        cardSettings.groupScenarios[memberId] = arrivalScenario;
      }
    }

    final newSessionId = DateTime.now().millisecondsSinceEpoch.toString();
    final copiedMessages = <MessagesCompanion>[];
    for (int i = 0; i < _session.messages.length; i++) {
      final m = _session.messages[i];
      String? charId = m.characterId;
      if ((m.isBotProse || m.isScenarioProse) && (charId == null || charId == originalCharId)) {
        charId = hostMemberId;
      } else if (!m.isUser && charId == null) {
        charId = originalCharId;
      }
      copiedMessages.add(
        MessagesCompanion(
          sessionId: drift.Value(newSessionId),
          position: drift.Value(i),
          sender: drift.Value(m.sender),
          isUser: drift.Value(m.isUser),
          characterId: drift.Value(charId),
          swipes: drift.Value(jsonEncode(m.swipes)),
          swipeIndex: drift.Value(m.swipeIndex),
          swipeDurations: drift.Value(jsonEncode(m.swipeDurations)),
          metadata: drift.Value(m.persistedMetadata != null ? jsonEncode(m.persistedMetadata) : null),
          swipeMetadata: drift.Value(m.swipeMetadata.any((e) => e != null) ? jsonEncode(m.swipeMetadata) : null),
        ),
      );
    }

    await _db.upsertSession(
      SessionsCompanion.insert(
        id: newSessionId,
        groupId: drift.Value(group.id),
        generationSettings: drift.Value(cardSettings.toJsonString()),
        name: drift.Value(_store.sessionName),
        description: drift.Value(_store.sessionDescription),
        authorNote: drift.Value(_store.authorNote),
        authorNoteDepth: drift.Value(_store.authorNoteStrength),
        authorNoteEnabled: drift.Value(_store.authorNoteEnabled),
        summary: drift.Value(_store.summary.isEmpty ? null : _store.summary),
        summaryLastIndex: drift.Value(_store.summaryLastIndex > 0 ? _store.summaryLastIndex : null),
        parentSession: drift.Value(_session.currentSessionId),
        userPersonaId: drift.Value(_s.personas.persona.id.isEmpty ? null : _s.personas.persona.id),
        forkIndex: drift.Value(_session.messages.length - 1),
        trustLevel: drift.Value(_relationshipService.trustLevel),
        trustRepairPending: drift.Value(
          _relationshipService.pendingTrustRepair,
        ),
        longTermTrustScore: drift.Value(_relationshipService.longTermTrust),
        turnsSinceTrustCheck: drift.Value(
          _relationshipService.turnsSinceTrustCheck,
        ),
        turnsSinceTrustDecayCheck: drift.Value(
          _relationshipService.turnsSinceTrustDecayCheck,
        ),
        turnsSinceTrustChange: drift.Value(
          _relationshipService.turnsSinceTrustChange,
        ),
        trustCapLevel: drift.Value(_relationshipService.trustCapLevel),
        trustBreachLevel: drift.Value(_relationshipService.trustBreachLevel),
        turnsSinceTrustBreach: drift.Value(
          _relationshipService.turnsSinceTrustBreach,
        ),
        trustCapHostility: drift.Value(_relationshipService.trustCapHostility),
        activeFixation: drift.Value(_relationshipService.activeFixation),
        fixationLifespan: drift.Value(_relationshipService.fixationLifespan),
        spatialStance: drift.Value(_relationshipService.spatialStance),
        startDayOfWeek: drift.Value(_timeService.startDayOfWeekAnchor),
        storyClock: drift.Value(_timeService.storyClockIso),
        storyStartDate: drift.Value(_timeService.storyStartDateIso),
        createdAt: drift.Value(DateTime.now()),
        updatedAt: drift.Value(DateTime.now()),
      ),
    );
    if (copiedMessages.isNotEmpty) {
      await _db.insertMessages(copiedMessages);
    }

    try {
      await _s.worlds.setChatWorldAttachments(newSessionId, primaryId: _places.primaryId, loreIds: _places.loreIds);
      if (hostSessionId != null) {
        await _s.worlds.copyChatBiomeSpans(hostSessionId, newSessionId);
      }
    } catch (e) {
      debugPrint('[Chat] fork world carry failed: $e');
    }

    debugPrint(
      '[Chat] \u{1F500} Forked 1:1 chat to group "${group.name}" '
      '(${_session.messages.length} messages copied)',
    );

    await _door.group.setActiveGroup(group, groupRepo: groupRepo);

    if (hostSessionId != null) {
      await _s.media().copyWikiForForkedSession(hostSessionId);
    }

    await _cast.collapse.carryHostStateIntoForkedGroup(hostName, originalCharId, hostSessionId, hostState);

    await _saveForkTemplate(group, groupRepo, hostState);

    if (entranceArrivals.isNotEmpty) {
      CharacterCard? resolveArrival(CharacterCard source) {
        if (_activeGroup?.id != group.id) return null;
        final id = arrivalIds[_getCharacterIdFromCard(source)];
        return _groupCharacters.where((c) => c.dbId == id).firstOrNull;
      }

      _door.entrancesInFlight = true;
      unawaited(() async {
        try {
          for (final addCard in entranceArrivals) {
            final resolved = resolveArrival(addCard);
            if (resolved == null) break;
            final entry = entrances[_getCharacterIdFromCard(addCard)]!;
            final text = entry.text.trim();
            final resolvedId = _getCharacterIdFromCard(resolved);

            if (entry.creative) {
              final ok = await _cast.joins.generateMemberEntrance(resolved, text);
              if (!ok) {
                _session.messages.add(statusBannerMessage('⚠ ${resolved.name}\'s entrance could not be generated.'));
                await _store.save();
                _d.notify();
              }
            } else {
              _session.messages.add(ChatMessage(
                text: text,
                sender: resolved.name,
                isUser: false,
                characterId: resolvedId,
                metadata: resolved.isScenarioCard ? {'presentation': scenarioPresentation} : null,
              ));
              await _store.save();
              _d.notify();
            }
          }
        } catch (e) {
          debugPrint('[Fork:Entrance] sequence failed: $e');
        } finally {
          final lastEntrant = resolveArrival(entranceArrivals.last);
          if (turnOrder == TurnOrder.roundRobin && lastEntrant != null) {
            _session.groupManager?.advanceAfterRegeneration(lastEntrant);
          }
          _door.entrancesInFlight = false; // user turns allowed again
          _d.notify();
        }
      }());
    }

    return group;
  }

  Future<void> _saveForkTemplate(GroupChat group, GroupChatRepository groupRepo, Map<String, dynamic> hostState) async {
    try {
      if (hostState['realismOn'] as bool? ?? false) {
        final blobs = cardGroupRealismBlobs({
          for (final c in _groupCharacters) _getCharacterIdFromCard(c): c.frontPorchExtensions,
        }, needsEnabled: hostState['needsSimEnabled'] as bool? ?? false);
        group.defaultMemberRealismState = blobs.defaultMemberJson;
        group.baselineRealismState = blobs.baselineJson;
      }
      group.defaultMemberRealismState = withGroupAfterglow(group.defaultMemberRealismState, hostState['nsfwCooldownEnabled'] as bool? ?? true);
      group.chaosModeEnabled = hostState['chaosModeEnabled'] as bool? ?? false;
      group.chaosNsfwEnabled = hostState['chaosNsfwEnabled'] as bool? ?? false;
      final worlds = groupWorldChoiceFromChat(primaryId: _places.primaryId, loreIds: _places.loreIds, lookup: _s.worlds.worldById);
      if (worlds != null) {
        group.worldIds = worlds.fields.worldIds;
        group.loreWorldIds = worlds.fields.loreWorldIds;
      }
      await groupRepo.save(group);
    } catch (e) {
      debugPrint('[Chat] fork group settings not saved: $e');
    }
  }
}
