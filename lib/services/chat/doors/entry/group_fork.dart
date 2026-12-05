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

/// A 1:1 becomes a group: the group and its members made, the transcript
/// copied onto a new session (stamps and images kept), the Setting, Lore
/// and climate carried, the group opened, the host's own state planted on
/// the host member, the group's template for new chats saved, and any
/// arrivals' entrances played.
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
  String _getCharacterIdFromCard(CharacterCard c) =>
      _d.shared.characterIdFor(c);

  /// The chat's own Realism switch, carried into the group it becomes.
  bool get _realismChatSwitch => _s.controls().chatRealism;
  bool get _needsSimEnabled => _scope.needsSimEnabled();

  /// Fork the current 1:1 chat into a new group chat, copying all messages.
  /// The original 1:1 session remains untouched.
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
    // 1:1 → group only. Forking from an existing group would rebuild a group
    // from just the active speaker (dropping the other members), so refuse it —
    // use "Add Character to Group" for an existing group instead.
    if (_activeGroup != null) return null;

    final originalCharId = _getCharacterIdFromCard(_session.activeCharacter!);

    // Capture the host's full live 1:1 state BEFORE the fork switches into group
    // mode (setActiveGroup, below, resets the working registers). It is carried
    // onto the host member after the switch so the converted group keeps the
    // host's realism, the enable-flags, and author note intact — making
    // 1:1->group lossless. Growth rings are session-scoped DB rows and carry
    // via _growthStore.carryOwnerGrowth in the fork carry (no capture needed).
    // Present lite guests become SOFT members (tier kept) unless the
    // caller listed them as a full arrival (join --full of that guest).
    final String hostName = _session.activeCharacter!.name;
    final String? hostSessionId =
        _session.currentSessionId; // 1:1 session (objectives source)
    // Capture UNCONDITIONALLY: the enable-flags, author note, and objectives
    // must carry even when realism is OFF (a user can have quests or an author
    // note with realism disabled). Only the realism snapshot itself is
    // realism-gated.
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
      // Live kit, regardless of realism — collapse copies this back onto
      // `_pockets`; the fork must plant it on the host member the same way.
      if (_pockets != null) 'pockets': _pockets!.toJson(),
      // v64: the 1:1's own Pockets switch rides onto the host member's bag
      // (docs/design/pockets-wardrobe-chat-toggle.md) — the chat that had
      // pockets off must not re-open tracking the moment it becomes a
      // group. A host member's bag seed otherwise falls to card defaults.
      'pockets_switch': _s.controls().pocketsChatSwitch,
    };

    // D5 — one instance per library character per chat. Drop any arrival that
    // repeats the host or another arrival (matched by stable identity). The
    // in-app callers (joinFull / promoteSceneToFull) already dedup, but the web
    // /api/groups/fork path forwards raw character_ids — this is the single
    // chokepoint that keeps every conversion path duplicate-free.
    final seenMemberIds = <String>{originalCharId};
    final arrivals = <CharacterCard>[
      for (final c in additionalCharacters)
        if (seenMemberIds.add(_getCharacterIdFromCard(c))) c,
    ];

    // Build a default group name
    final name = groupName?.isNotEmpty == true
        ? groupName!
        : [
            _session.activeCharacter!.name,
            ...arrivals.map((c) => c.name),
          ].join(' & ');

    // Create the group
    final group = GroupChat(
      id: 'group_${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      // characterIds removed (decoupled). Members handled via group_members + private storage.
      turnOrder: turnOrder,
      scenario: scenario ?? '',
      // The host's worlds become the group's template, so a later "New chat"
      // in this group starts where the 1:1 would have.
      worldIds: List<String>.of(_session.activeCharacter!.worldNames),
      loreWorldIds: switch (_session.activeCharacter!.loreWorldNames) {
        final lore? => List<String>.of(lore),
        null => null,
      },
      // The host's book fired in the 1:1; it keeps firing in the group.
      inheritCharacterLorebooks: true,
      // Realism, chaos and the chat's own worlds are written by
      // _saveForkTemplate once the members exist.
      baselineRealismState: '{}',
    );
    await groupRepo.save(group);

    // Rotation order rule for the new group: original participant(s) first,
    // then arrivals WITH an entrance (in the order added), then arrivals
    // WITHOUT an entrance at the end. Member insertion order *is* the
    // round-robin order (the members table has no explicit sort column), so we
    // insert in exactly that order.
    bool hasEntrance(CharacterCard c) {
      final entry = entrances[_getCharacterIdFromCard(c)];
      return entry != null &&
          entry.text.trim().isNotEmpty &&
          !(c.isScenarioCard && entry.creative);
    }

    final entranceArrivals = arrivals.where(hasEntrance).toList();
    final silentArrivals = arrivals.where((c) => !hasEntrance(c)).toList();
    final orderedArrivals = [...entranceArrivals, ...silentArrivals];

    // Decoupled model: ensure members exist for the original 1:1 character
    // and every additional character. Without this, the group loads empty
    // (setActiveGroup / GroupTurnManager will have no one to speak).
    // Ported from the fix originally contributed in PR #44 by @MisterLotto.
    final hostMemberId = await _door.roster.createGroupMember(
      group.id,
      _session.activeCharacter!,
    );
    final scenarioSettings = ChatGenerationSettings();
    if (_store.genSettings.soloScenario case final hostScenario?) {
      scenarioSettings.groupScenarios[hostMemberId] = hostScenario;
    }
    final arrivalIds = <String, String>{};
    for (final c in orderedArrivals) {
      final key = _getCharacterIdFromCard(c);
      final asLite =
          liteArrivalKeys.contains(key) ||
          (c.dbId != null && liteArrivalKeys.contains(c.dbId));
      final memberId = await _door.roster.createGroupMember(
        group.id,
        c,
        asLite: asLite,
      );
      arrivalIds[key] = memberId;
      if (ScenarioCardSnapshot.fromCard(c) case final arrivalScenario?) {
        scenarioSettings.groupScenarios[memberId] = arrivalScenario;
      }
    }

    // Create a new session for the group and copy all messages
    final newSessionId = DateTime.now().millisecondsSinceEpoch.toString();
    final copiedMessages = <MessagesCompanion>[];
    for (int i = 0; i < _session.messages.length; i++) {
      final m = _session.messages[i];
      // Back-fill characterId on AI messages (null in 1:1 mode)
      String? charId = m.characterId;
      if (m.isScenarioProse && (charId == null || charId == originalCharId)) {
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
          // Metadata is NOT optional bookkeeping: a generated image is an
          // empty-text message whose only content is metadata['image_path'],
          // and realism_state / needs_pre_turn_vector / pockets_before are the
          // baseline every later regen, swipe and delete rewinds to. Omitting
          // these two columns inserted NULLs, and setActiveGroup below then
          // re-hydrates _session.messages from exactly these rows — so the converted
          // group lost every image and every stamp on the whole transcript.
          // Encoded identically to _replaceSessionMessages (the other copy
          // path) so both write the same shape.
          metadata: drift.Value(
            m.metadata != null ? jsonEncode(m.metadata) : null,
          ),
          swipeMetadata: drift.Value(
            m.swipeMetadata.any((e) => e != null)
                ? jsonEncode(m.swipeMetadata)
                : null,
          ),
        ),
      );
    }

    // Insert the new session
    await _db.upsertSession(
      SessionsCompanion.insert(
        id: newSessionId,
        groupId: drift.Value(group.id),
        generationSettings: drift.Value(scenarioSettings.toJsonString()),
        name: drift.Value(_store.sessionName),
        description: drift.Value(_store.sessionDescription),
        authorNote: drift.Value(_store.authorNote),
        authorNoteDepth: drift.Value(_store.authorNoteStrength),
        authorNoteEnabled: drift.Value(_store.authorNoteEnabled),
        summary: drift.Value(_store.summary.isEmpty ? null : _store.summary),
        summaryLastIndex: drift.Value(
          _store.summaryLastIndex > 0 ? _store.summaryLastIndex : null,
        ),
        parentSession: drift.Value(_session.currentSessionId),
        // setActiveGroup re-activates the persona from this row; without it
        // the group fell back to the default persona instead of the 1:1's.
        userPersonaId: drift.Value(
          _s.personas.persona.id.isEmpty ? null : _s.personas.persona.id,
        ),
        forkIndex: drift.Value(_session.messages.length - 1),
        trustLevel: drift.Value(_relationshipService.trustLevel),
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

    // Same scene, new session id: the group keeps the 1:1's Setting, Lore and
    // climate changeovers. setActiveGroup loads these rows; with none written
    // the converted group opened with no world or place at all.
    try {
      await _s.worlds.setChatWorldAttachments(
        newSessionId,
        primaryId: _places.primaryId,
        loreIds: _places.loreIds,
      );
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

    // Switch to the new group (this loads the session we just created)
    await _door.group.setActiveGroup(group, groupRepo: groupRepo);

    // Writes to _session.currentSessionId, so only once the group session is live.
    if (hostSessionId != null) {
      await _s.media().copyWikiForForkedSession(hostSessionId);
    }

    // Carry the captured 1:1 host realism into the host member's per-character
    // store now that group mode is active (the group-scoped writes are gated on
    // _activeGroup != null). Without this the converted group opens realism-off
    // with the host's relationship/needs reset to defaults (the /promote bug).
    await _cast.collapse.carryHostStateIntoForkedGroup(
      hostName,
      originalCharId,
      hostSessionId,
      hostState,
    );

    // Only after the forked chat has loaded: these are the settings for
    // the group's NEW chats, and the chat above must keep the 1:1's state.
    await _saveForkTemplate(group, groupRepo, hostState);

    // Run any custom entrances WITHOUT blocking the caller, so the wizard can
    // navigate to the group immediately and the entrance messages stream into
    // the now-visible chat instead of waiting behind a spinner. Entrants cut in
    // one-by-one in the order they were added.
    if (entranceArrivals.isNotEmpty) {
      CharacterCard? resolveArrival(CharacterCard source) {
        if (_activeGroup?.id != group.id) return null;
        final id = arrivalIds[_getCharacterIdFromCard(source)];
        return _groupCharacters.where((c) => c.dbId == id).firstOrNull;
      }

      // Block user turns until the sequence finishes.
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
              // Hidden one-shot directive; the member writes their own entrance.
              // Shared with live /join --full + sidebar adds via the helper.
              final ok = await _cast.joins.generateMemberEntrance(
                resolved,
                text,
              );
              if (!ok) {
                // Surface the failure so the user isn't left wondering why the
                // group loaded with no entrance.
                _session.messages.add(
                  statusBannerMessage(
                    '⚠ ${resolved.name}\'s entrance could not be generated.',
                  ),
                );
                await _store.save();
                _d.notify();
              }
            } else {
              // Opening line: the entrance IS the user's text, verbatim — it
              // becomes the character's message as-is, no LLM generation.
              _session.messages.add(
                ChatMessage(
                  text: text,
                  sender: resolved.name,
                  isUser: false,
                  characterId: resolvedId,
                  metadata: resolved.isScenarioCard
                      ? {'presentation': scenarioPresentation}
                      : null,
                ),
              );
              await _store.save();
              _d.notify();
            }
          }
        } catch (e) {
          debugPrint('[Fork:Entrance] sequence failed: $e');
        } finally {
          // The entrances are one-off cut-ins. In round-robin the next turn goes
          // to whoever falls right after the LAST entrant in the rotation order
          // (originals, then entrance arrivals, then silent arrivals) — i.e. the
          // first silent arrival, or wrapping back to the original if there are
          // none. advanceAfterRegeneration parks the pointer at last-entrant + 1.
          // Done in `finally` so a generation hiccup can't leave the rotation
          // stuck on the entrant. Random needs no fix-up.
          final lastEntrant = resolveArrival(entranceArrivals.last);
          if (turnOrder == TurnOrder.roundRobin && lastEntrant != null) {
            _session.groupManager?.advanceAfterRegeneration(lastEntrant);
          }
          _door.entrancesInFlight = false; // user turns allowed again
          // The turn pointer changed after generation finished. GroupTurnManager
          // notifies its own listeners, but the chat UI watches the chat
          // service, so we must propagate here — otherwise the next-speaker
          // indicator keeps showing the (stale) entrant even though the
          // pointer is correct.
          _d.notify();
        }
      }());
    }

    return group;
  }

  /// Give a fork-made group honest settings for its new chats, read from
  /// the 1:1 it came from: realism and needs as they were switched (every
  /// member starting from their card, as New Chat does in a 1:1, so the
  /// current bond and mood are not copied), chaos, and the world the chat
  /// is in at that world's starred place. Without this Edit Group showed
  /// realism off and no world, and a New Chat in the group really did
  /// start that way.
  Future<void> _saveForkTemplate(
    GroupChat group,
    GroupChatRepository groupRepo,
    Map<String, dynamic> hostState,
  ) async {
    try {
      if (hostState['realismOn'] as bool? ?? false) {
        final blobs = cardGroupRealismBlobs({
          for (final c in _groupCharacters)
            _getCharacterIdFromCard(c): c.frontPorchExtensions,
        }, needsEnabled: hostState['needsSimEnabled'] as bool? ?? false);
        group.defaultMemberRealismState = blobs.defaultMemberJson;
        group.baselineRealismState = blobs.baselineJson;
      }
      // New chats start Afterglow as the 1:1 chat had it.
      group.defaultMemberRealismState = withGroupAfterglow(
        group.defaultMemberRealismState,
        hostState['nsfwCooldownEnabled'] as bool? ?? true,
      );
      group.chaosModeEnabled = hostState['chaosModeEnabled'] as bool? ?? false;
      group.chaosNsfwEnabled = hostState['chaosNsfwEnabled'] as bool? ?? false;
      final worlds = groupWorldChoiceFromChat(
        primaryId: _places.primaryId,
        loreIds: _places.loreIds,
        lookup: _s.worlds.worldById,
      );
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
