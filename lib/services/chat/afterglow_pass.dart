// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/climax_eval.dart';
import 'package:front_porch_ai/services/chat/climax_landing.dart';
import 'package:front_porch_ai/services/chat/clock_resolve.dart';
import 'package:front_porch_ai/services/chat/group_member_realism.dart';
import 'package:front_porch_ai/services/chat/group_realism_store.dart';
import 'package:front_porch_ai/services/chat/llm_eval_engine.dart';
import 'package:front_porch_ai/services/chat/nsfw_service.dart';
import 'package:front_porch_ai/services/chat/realism_scope.dart';
import 'package:front_porch_ai/services/chat/refractory.dart';
import 'package:front_porch_ai/services/chat/story_clock_writer.dart';
import 'package:front_porch_ai/services/chat/time_service.dart';

bool pcdWindowActive({
  required List<ChatMessage> messages,
  required String? speakerId,
  required bool Function(ChatMessage) isUser,
  required bool Function(ChatMessage) climaxStamped,
  required bool Function(ChatMessage) pcdStamped,
  required String? Function(ChatMessage) speakerOf,
}) {
  bool mine(ChatMessage m) => speakerId == null || speakerOf(m) == speakerId;
  bool story(ChatMessage m) => !isUser(m) && m.sender != 'System';
  ChatMessage? beat;
  for (var i = messages.length - 1; i >= 0; i--) {
    final m = messages[i];
    if (!story(m) || !mine(m)) continue;
    if (!climaxStamped(m)) continue;
    beat = pcdStamped(m) ? m : null;
    break;
  }
  final climaxAt = beat == null ? -1 : messages.indexOf(beat);
  if (climaxAt < 0) return false;
  var since = 0;
  for (var i = climaxAt + 1; i < messages.length; i++) {
    final m = messages[i];
    if (!story(m)) continue;
    if (speakerId != null && !mine(m)) continue;
    since++;
  }
  return since <= 2;
}

class AfterglowPass {
  AfterglowPass(
    this._scope,
    this._eval, {
    required this.fusedReply,
    required this.isGuestAuthoredMessage,
    required this.resolveGroupSpeakerForMessage,
    double Function()? randomSource,
  }) : _random = randomSource ?? _defaultRandom;

  final RealismScope _scope;
  final ClimaxEval _eval;
  final double Function() _random;

  static final Random _defaultRng = Random();
  static double _defaultRandom() => _defaultRng.nextDouble();

  final String? Function() fusedReply;
  final bool Function(ChatMessage) isGuestAuthoredMessage;
  final CharacterCard? Function(ChatMessage) resolveGroupSpeakerForMessage;

  bool get _realismEnabled => _scope.realismEnabled();
  bool get _clockRunning => _scope.clockRunning();
  NsfwService get _nsfwService => _scope.nsfw();
  TimeService get _timeService => _scope.time();
  GroupChat? get _activeGroup => _scope.session.activeGroup;
  CharacterCard? get _activeCharacter => _scope.session.activeCharacter;
  List<CharacterCard> get _groupCharacters => _scope.session.groupCharacters;
  List<ChatMessage> get _messages => _scope.session.messages;
  GroupRealismStore get _groupStore => _scope.groups;
  Map<String, GroupMemberRealism> get _groupRealism => _scope.groups.members;
  Map<String, dynamic>? get _pendingRealismMetadata => _scope.pending();
  set _pendingRealismMetadata(Map<String, dynamic>? v) => _scope.setPending(v);
  String _getCharacterIdFromCard(CharacterCard c) => _scope.characterIdFor(c);
  bool _isGuestAuthoredMessage(ChatMessage m) => isGuestAuthoredMessage(m);
  CharacterCard? _resolveGroupSpeakerForMessage(ChatMessage m) => resolveGroupSpeakerForMessage(m);

  bool get active => _realismEnabled && _nsfwService.nsfwCooldownEnabled;

  Future<void> runClimaxPass(String reply) async {
    if (!active) return;
    if (reply.trim().isEmpty) return;

    final speaker = _activeCharacter;
    if (speaker == null) return;

    final fused = fusedReply();
    final ({int turns, bool userClimaxed})? verdict;
    if (fused != null) {
      final fusedTurns = ClimaxEval.parseRefractory(fused);
      verdict = fusedTurns == null ? null : (turns: fusedTurns, userClimaxed: ClimaxEval.parseUserClimaxed(fused));
    } else {
      verdict = await _eval.detect(
        charName: speaker.name,
        reply: clampEvalMessage(reply),
        recentExchange: recentExchange(_messages),
        physiology: ClimaxEval.physiologyFor(speaker),
      );
    }
    if (verdict == null || !active) return;
    final turns = verdict.turns;
    final userClimaxed = verdict.userClimaxed;

    final preClimaxArousal = _nsfwService.arousalLevel;
    final preClimaxHeat = _nsfwService.heatLevel;
    final preClimaxBody = _nsfwService.refractory;
    var newPeak = true;
    if (_messages.isNotEmpty && !_messages.last.isUser) {
      final msg = _messages.last;
      final meta = Map<String, dynamic>.from(msg.activeMetadata ?? {});
      if (meta['climax_triggered'] == true) {
        newPeak = false;
        if (userClimaxed && meta['user_climaxed'] != true) {
          meta['user_climaxed'] = true;
          msg.activeMetadata = meta;
        }
      } else {
        meta['climax_triggered'] = true;
        meta['pre_climax_arousal'] = preClimaxArousal;
        meta['pre_climax_heat'] = preClimaxHeat;
        if (userClimaxed) meta['user_climaxed'] = true;
        final pcdProfile = speaker.frontPorchExtensions?.recovery ?? RecoveryProfile.auto;
        if (pcdProfile.pcdRollHit(_random)) meta['pcd'] = true;
        meta['pre_climax_refractory'] = preClimaxBody.toSnapshot();
        msg.activeMetadata = meta;
      }
    }
    final landing = climaxLanding(speaker, turns);
    final fixed = landing.fixedMinutes;
    final kind = landing.kind;
    final soft = landing.soft;
    final tailMinutes = landing.tailMinutes;
    _nsfwService.applyClimaxEffects(
      turns: turns,
      fixedMinutes: fixed,
      soft: soft,
      newPeak: newPeak,
      tailMinutes: tailMinutes,
    );

    debugPrint(
      soft
          ? '[Afterglow] climax detected (arousal was $preClimaxArousal, '
                'heat $preClimaxHeat) — tenderness window '
                '${_nsfwService.refractoryMinutesRemaining} min, peak '
                '${_nsfwService.refractoryPeaksLastHour} '
                '(${newPeak ? 'stamped' : 'continue, no new peak'})'
          : '[Afterglow] climax detected (arousal was $preClimaxArousal, '
                'heat $preClimaxHeat) — refractory${_nsfwService.refractoryMinutesRemaining} min '
                '($kind, ${fixed != null ? 'card-fixed' : 'judge'})',
    );
    if (tailMinutes > 0 && newPeak) {
      debugPrint('[Afterglow] warmth tail seeded: $tailMinutes min to follow');
    }
    _scope.notify();
  }

  void tickAfterClock(
    GenerationMode mode, {
    required String? Function() speakerIdOf,
    required ChatMessage Function() reply,
  }) {
    if (mode != GenerationMode.normal || !_realismEnabled) return;
    final speakerId = speakerIdOf();
    final loadedId = _activeGroup != null ? speakerId : null;
    Map<String, dynamic> slot() => clockWriteSlot(reply());
    if (_clockRunning) {
      final minutes = _refractoryBeatMinutes(reply());
      for (final id in _refractoryBodyIds()) {
        _moveRefractory(id, slot, loadedId, (b) => b.refractory.elapse(minutes, arousal: b.arousal));
      }
    }
    if (speakerId == null) return;
    _moveRefractory(speakerId, slot, loadedId, (b) => (refractory: b.refractory.markOpened(), arousal: b.arousal));
  }

  void tickPerReply({String? loadedId}) {
    if (_clockRunning) return;
    final ids = _refractoryBodyIds();
    final id = loadedId ?? (ids.length == 1 ? ids.single : null);
    if (id == null || !ids.contains(id)) return;
    _moveRefractory(
      id,
      () => _pendingRealismMetadata ??= {},
      loadedId,
      (b) => b.refractory.elapse(kRefractoryMinutesPerTurn, arousal: b.arousal),
    );
  }

  int _refractoryBeatMinutes(ChatMessage reply) {
    DateTime? start;
    final at = _messages.lastIndexWhere((m) => identical(m, reply));
    for (var i = (at < 0 ? _messages.length : at) - 1; i >= 0; i--) {
      final m = _messages[i];
      if (m.isUser || m.sender == 'System') continue;
      start = slotClockAfter(m.activeMetadata);
      if (start != null) break;
    }
    start ??= slotClockBefore(reply.activeMetadata);
    if (start == null) return 0;
    final minutes = _timeService.clock.difference(start).inMinutes;
    return minutes > 0 ? minutes : 0;
  }

  List<String> _refractoryBodyIds() {
    if (_activeGroup == null) {
      final host = _activeCharacter;
      return host == null ? const [] : [_getCharacterIdFromCard(host)];
    }
    return [
      for (final c in _groupCharacters)
        if (_getCharacterIdFromCard(c) case final id when id.isNotEmpty) id,
    ];
  }

  void _moveRefractory(
    String id,
    Map<String, dynamic> Function() meta,
    String? loadedId,
    RefractoryBody Function(RefractoryBody) step,
  ) {
    if (_activeGroup != null && id.isEmpty) return;
    if (!_switchOnFor(id)) return;
    final live = _activeGroup == null || id == loadedId;
    final before = _refractoryBody(id, live: live);
    if (!before.refractory.running && before.refractory.peaks.isEmpty && !before.refractory.tailRunning) {
      return;
    }
    final after = step(before);
    if (after == before) return;
    _setRefractoryBody(id, after, live: live);
    noteRefractoryBeat(meta(), id, before: before, after: after);
  }

  RefractoryBody _refractoryBody(String id, {required bool live}) {
    if (live) {
      return (refractory: _nsfwService.refractory, arousal: _nsfwService.arousalLevel);
    }
    final member = _groupRealism[id];
    return (refractory: member?.refractory ?? Refractory.none, arousal: member?.arousal ?? 0);
  }

  void _setRefractoryBody(String id, RefractoryBody body, {required bool live, bool withArousal = true}) {
    if (live) {
      _nsfwService.setRefractory(body.refractory);
      if (withArousal) _nsfwService.setArousalLevel(body.arousal);
      return;
    }
    final member = _groupStore.memberForWrite(id)..refractory = body.refractory;
    if (withArousal) member.arousal = body.arousal;
  }

  void restoreBeforeBeat(ChatMessage msg) =>
      _applyRefractoryReceipt(msg.activeMetadata?[kRefractoryPreBeat], keepArousalOf: _refractorySpeakerId(msg));

  void restoreAfterBeat(ChatMessage msg, String speakerId) =>
      _applyRefractoryReceipt(msg.activeMetadata?[kRefractoryPostBeat], skip: speakerId);

  void _applyRefractoryReceipt(Object? raw, {String? skip, String? keepArousalOf}) {
    if (_activeGroup == null && !_nsfwService.chatSwitchOn) return;
    final receipt = refractoryReceipt(raw);
    if (receipt.isEmpty) return;
    final ids = _refractoryBodyIds();
    if (_activeGroup == null) {
      final hostId = ids.firstOrNull;
      if (hostId == null || hostId == skip) return;
      final body = receipt[hostId] ?? (receipt.length == 1 ? receipt.values.first : null);
      if (body == null) return;
      _setRefractoryBody(hostId, body, live: true, withArousal: hostId != keepArousalOf);
      return;
    }
    for (final MapEntry(key: id, value: body) in receipt.entries) {
      if (id == skip || !ids.contains(id) || !_switchOnFor(id)) continue;
      _setRefractoryBody(id, body, live: false, withArousal: id != keepArousalOf);
    }
  }

  bool _switchOnFor(String id) => _activeGroup == null ? _nsfwService.chatSwitchOn : _groupStore.afterglowOnFor(id);

  String? _refractorySpeakerId(ChatMessage msg) {
    if (_activeGroup == null) {
      final host = _activeCharacter;
      if (host == null || _isGuestAuthoredMessage(msg)) return null;
      return _getCharacterIdFromCard(host);
    }
    final speaker = _resolveGroupSpeakerForMessage(msg);
    return speaker == null ? null : _getCharacterIdFromCard(speaker);
  }
}
