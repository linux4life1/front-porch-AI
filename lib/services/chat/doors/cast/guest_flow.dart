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
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';
import 'package:front_porch_ai/services/image/image.dart'
    show ImageSource, ImageSourceKind, withImageSource;
import 'package:front_porch_ai/services/v2_card_service.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';

class GuestFlow {
  GuestFlow(this._door, this._d);

  final CastDoor _door;
  final CastDeps _d;

  final SceneGuestState state = SceneGuestState();

  bool autoChimeEnabled = true;

  ChatMessage? stoppedReplyAnchor;

  ChatSessionState get _session => _d.session;
  CastShellHooks get _h => _d.hooks;
  TurnEngine get _turn => _d.turn();

  bool isGuestAuthoredMessage(ChatMessage m) {
    if (_session.activeGroup != null || m.isUser || m.sender == 'System') {
      return false;
    }
    final cid = m.characterId;
    if (cid == null || cid.isEmpty) return false; // legacy / host-authored
    final hostId = _session.activeCharacter != null
        ? _d.characterIdFor(_session.activeCharacter!) : null;
    return cid != hostId;
  }

  CharacterCard? sceneGuestForMessage(ChatMessage m) {
    if (!isGuestAuthoredMessage(m)) return null;
    final cid = m.characterId;
    for (final g in state.cards) {
      if (_d.characterIdFor(g) == cid) return g;
    }
    return null; // authored by a guest who is no longer present
  }

  CharacterCard? directAddressRoutedGuest(String promptText) {
    if (_session.activeGroup != null) {
      final target = SceneGuestDirector.atMentionedCard(
        _session.groupCharacters, promptText,
      );
      if (target != null) _door.away.releaseHeldAway(target);
      if (target != null && !_d.send().speakers.groupSpeakerSkips(target)) {
        debugPrint(
          '[Cast] @-mention: ${target.name} forced as this turn\'s speaker.',
        );
        _d.send().speakers.setNextCharacter(target);
      }
      return null;
    }
    if (state.cards.isEmpty) return null;
    final guest = _h.guestDirector().directlyAddressedGuest(promptText);
    if (guest != null) {
      debugPrint(
        '[SceneGuest] User addressed ${guest.name} directly — ' 'routing this turn to the guest (host turn skipped).',
      );
    }
    return guest;
  }

  void queueNextGuest(CharacterCard card) =>
      state.queueHold(card, hostDbId: _session.activeCharacter?.dbId);

  CharacterCard? get nextQueuedGuest => state.resolveHold();

  CharacterCard? takeNextQueuedGuest() => state.takeHold();

  void clearNextQueuedGuest() {
    if (state.nextQueuedSpeakerId != null) {
      state.nextQueuedSpeakerId = null;
      _d.notify();
    }
  }

  bool hostIsAddressed(String promptText) {
    if (_session.activeGroup != null) return false;
    return _h.guestDirector().hostDirectlyAddressed(promptText);
  }

  List<CharacterCard> get _addressable {
    if (_session.activeGroup != null) return _session.groupCharacters;
    final host = _session.activeCharacter;
    if (host == null || state.cards.isEmpty) return const [];
    return [host, ...state.cards];
  }

  String shownUserText(String typed) =>
      AtMentionText.clean(typed, roster: _addressable);

  CharacterCard? bareAddressSpeaker(String typed) =>
      AtMentionText.bareAddress(typed, roster: _addressable);

  Future<void> enterSceneGuest(CharacterCard guest, {bool speak = true}) async {
    if (guest.dbId != null) state.ids.add(guest.dbId!);
    await resolveSceneGuestCards();
    await _d.saveChat();
    if (speak) await generateGuestTurn(guest);
  }

  void setStatus(
    String? msg, {
    bool isError = false, bool sticky = false, bool atComposer = false,
  }) {
    state.statusClearTimer?.cancel();
    state.statusClearTimer = null;
    if (msg != null && msg.startsWith('⚠')) {
      msg = msg.substring(1).trimLeft();
      isError = true;
    }
    state.activityStatus = msg;
    state.activityIsError = isError;
    state.activityAtComposer = atComposer;
    _d.notify();
    if (msg != null && !sticky) {
      state.statusClearTimer = Timer(Duration(seconds: isError ? 6 : 3), () {
        state.activityStatus = null;
        state.activityIsError = false;
        state.activityAtComposer = false;
        _d.notify();
      });
    }
  }

  void noteStoppedReply({required bool replyKept}) {
    if (replyKept) {
      setStatus('Reply kept. Scene time and needs weren\'t updated.');
    } else if (_d.graph().evalStatus.evaluating &&
        _session.messages.isNotEmpty) {
      stoppedReplyAnchor = _session.messages.last;
    }
  }

  String? get stoppedReplyNotice {
    final anchor = stoppedReplyAnchor;
    if (anchor == null || _session.messages.isEmpty) return null;
    if (!identical(_session.messages.last, anchor)) return null;
    return 'You stopped this reply before it was written.';
  }

  bool get canRetryStoppedReply =>
      stoppedReplyNotice != null && _session.messages.last.isUser;

  void dismissStoppedReplyNotice() {
    if (stoppedReplyAnchor == null) return;
    stoppedReplyAnchor = null;
    _d.notify();
  }

  void resetActivityState() {
    state.statusClearTimer?.cancel();
    state.statusClearTimer = null;
    state.activityStatus = null;
    state.activityIsError = false;
    state.activityAtComposer = false;
    state.busy = false;
    state.avatarEvictPath = null;
    clearExitUndo();
  }

  void armExitUndo(CharacterCard guest) {
    final departure =
        (_session.messages.isNotEmpty &&
            !_session.messages.last.isUser && _session.messages.last.sender != 'System')
        ? _session.messages.last : null;
    state.exitUndoGuest = guest;
    state.exitUndoMessage = departure;
    state.exitUndoOfferName = guest.name;
    state.exitUndoUserStep = false; // UNDO now means this exit
    _d.notify();
  }

  void clearExitUndo() {
    state.exitUndoGuest = null;
    state.exitUndoMessage = null;
    state.exitUndoOfferName = null;
    state.exitUndoName = null;
    state.exitUndoUserStep = false;
    state.pendingMemberExit = null;
  }

  Future<void> addGuestWithStatus({
    required String displayName, CharacterCard? existing, Future<GuestMintResult> Function(void Function(String step) onStatus)? mint,
  }) async {
    if (state.busy || _turn.isTurnBusy) {
      setStatus('Busy — try again in a moment.', isError: true);
      return;
    }
    if (existing == null && _door.roster.sceneNameTaken(displayName)) {
      setStatus('"$displayName" is already in the scene.', isError: true);
      return;
    }
    final token = _session.currentSessionId;
    state.busy = true;
    _d.notify();
    try {
      CharacterCard card;
      if (existing != null) {
        card = existing;
        setStatus('${card.name} is joining the scene…', sticky: true);
      } else {
        setStatus('Creating "$displayName"…', sticky: true);
        final result = await mint!((step) {
          if (_door.sceneChanged(token)) return; // not into another chat
          setStatus('$displayName · $step', sticky: true);
        });
        if (_door.sceneChanged(token)) return; // switched mid-generation
        if (!result.ok) {
          setStatus(
            'Couldn’t create "$displayName": ${result.error}', isError: true,
          );
          return;
        }
        card = result.card!;
      }
      setStatus('${card.name} is making an entrance…', sticky: true);
      if (_session.activeGroup != null) {
        await _door.roster.addLiteMemberToGroup(card);
      } else {
        await enterSceneGuest(card);
      }
      if (_door.sceneChanged(token)) return; // switched during the entrance
      setStatus('${card.name} joined the scene'); // auto-clears
      _maybeGenerateGuestPortrait(card); // background; never blocks entrance
    } finally {
      if (!_door.sceneChanged(token)) {
        state.busy = false;
        _d.notify();
      }
    }
  }

  void _maybeGenerateGuestPortrait(CharacterCard card) {
    final igs = _d.imageGen();
    final cardPath = card.imagePath;
    final desc = card.description.trim();
    if (igs == null || !igs.isConfigured) return;
    if (cardPath == null || cardPath.isEmpty || desc.isEmpty) return;
    final prompt = desc.length > 500 ? desc.substring(0, 500) : desc;
    final token = _session.currentSessionId;
    final dbId = card.dbId;
    unawaited(() async {
      String? tmpPath;
      try {
        final bytes = await withImageSource(
          ImageSource(ImageSourceKind.guest, card.name), () => igs.generateImage(prompt: prompt, isPortrait: true),
        );
        if (bytes == null || bytes.isEmpty) return;
        if (_door.sceneChanged(token)) return;
        if (dbId != null && !state.ids.contains(dbId)) return;
        tmpPath = path.join(
          Directory.systemTemp.path, 'fp_guest_portrait_${dbId ?? card.name.hashCode}_' '${DateTime.now().microsecondsSinceEpoch}.png',
        );
        await File(tmpPath).writeAsBytes(bytes);
        await V2CardService().saveCardAsPng(card, cardPath, tmpPath);
        if (_door.sceneChanged(token)) return; // re-check after the write
        state.avatarEvictPath = cardPath; // UI evicts the stale cached image
        _d.notify();
      } catch (e) {
        debugPrint('[SceneGuest] portrait generation failed: $e');
      } finally {
        if (tmpPath != null) {
          try {
            final f = File(tmpPath);
            if (f.existsSync()) await f.delete();
          } catch (_) {}
        }
      }
    }());
  }

  Future<void> speakGuestNow(CharacterCard guest) async {
    if (_session.activeGroup != null) return;
    if (_turn.isTurnBusy || state.busy) {
      setStatus('Busy — try again in a moment.', isError: true);
      return;
    }
    final token = _session.currentSessionId;
    state.busy = true;
    _d.notify();
    try {
      await generateGuestTurn(guest);
    } finally {
      if (!_door.sceneChanged(token)) {
        state.busy = false;
        _d.notify();
      }
    }
  }

  Future<void> generateGuestTurn(CharacterCard guest) async {
    await _turn.generate(GenerationMode.normal, guestSpeaker: guest);
    _turn.side.maybeEmbedMessages(
      characterIdOverride: _d.characterIdFor(guest),
    );
  }

  Future<void> resolveSceneGuestCards() async {
    if (_d.life.disposed) return;
    final repo = _d.characters();
    if (repo == null) return;
    if (state.resolving) {
      state.resolvePending = true;
      return;
    }
    final token = _session.currentSessionId;
    state.resolving = true;
    try {
      do {
        state.resolvePending = false;
        final resolved = <CharacterCard>[];
        final validIds = <String>[];
        for (final id in List<String>.from(state.ids)) {
          if (_door.sceneChanged(token)) {
            return; // disposed or chat switched mid-pass
          }
          final card = await repo.getCharacterCardById(id);
          if (card != null) {
            resolved.add(card);
            validIds.add(id);
          }
        }
        if (_door.sceneChanged(token)) return;
        state.ids
          ..clear() ..addAll(validIds);
        state.cards
          ..clear() ..addAll(resolved);
        _d.notify();
      } while (state.resolvePending && !_d.life.disposed);
    } finally {
      state.resolving = false;
    }
  }
}
