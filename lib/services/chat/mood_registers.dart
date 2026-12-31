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

import 'package:front_porch_ai/services/chat/inner_life.dart';
import 'package:front_porch_ai/services/chat/group_member_realism.dart';
import 'package:front_porch_ai/services/chat/mood_effects.dart';
import 'package:front_porch_ai/services/chat/mood_physics.dart';
import 'package:front_porch_ai/services/chat/realism_scope.dart';

class MoodRegisters {
  MoodRegisters(this._scope, {this._isTurnBusy});

  final RealismScope _scope;

  final bool Function()? _isTurnBusy;

  MoodState get state => MoodState(label: _scope.emotion(), intensity: _scope.intensity(), cause: _scope.cause(), held: _scope.heldTurns());

  InnerLife get inner => _scope.session.innerLife;
  set inner(InnerLife value) => _scope.session.innerLife = value;
  bool get enabled => _scope.realismSettings().innerLifeEnabled && _scope.realismEnabled();
  Map<String, dynamic> get stamp => {...state.toStamp(), if (inner.feelings.isNotEmpty || enabled) innerLifeKey: inner.json};

  List<String>? visibleFeelings(String? memberId) {
    final settings = _scope.realismSettings();
    if (!settings.innerLifeEnabled || !settings.showInnerFeelings) return null;
    final group = _scope.session.activeGroup != null;
    if (group && (memberId == null || memberId.isEmpty)) return null;
    if (!(_scope.realismEnabledFor?.call(memberId) ?? _scope.realismEnabled())) return null;
    final member = group ? _scope.groups.members[memberId] : null;
    final life = group ? member?.innerLife ?? const InnerLife.empty() : inner;
    final lead = group ? member?.emotion ?? '' : state.label;
    return [
      for (final f in life.withoutLead(lead).feelings) [f.label, moodIntensityWord(f.level), f.open && !group ? "open" : "private"].join(' · ') + ' — ' + f.why,
    ];
  }

  void accept(MoodState previous, MoodState lead, String text, {String? memberId, String? scene}) {
    if (!enabled) return;
    final before = inner;
    final last = _scope.session.messages.lastOrNull;
    final next = before.accept(previous, lead, text, scene: scene ?? (last != null && last.isUser ? last.displayText : ''));
    if (identical(before, next)) return;
    final pending = _scope.pending() ?? <String, dynamic>{};
    pending[innerBeforeKey] = before.json;
    _scope.setPending(pending);
    inner = next;
    if (memberId != null) _scope.groups.memberForWrite(memberId).innerLife = next;
  }

  void rollbackInner(Map<String, dynamic>? meta) {
    final before = meta?[innerBeforeKey];
    if (before == null) return;
    inner = InnerLife.read(before);
    final stamp = meta?['realism_state'];
    if (stamp is Map) stamp[innerLifeKey] = inner.json;
    if (_scope.session.activeGroup != null) {
      final id = _scope.groups.currentSpeakerId();
      if (id.isNotEmpty) _scope.groups.memberForWrite(id).innerLife = inner;
    }
  }

  void _write(MoodState next) {
    _scope.setEmotion(next.label);
    _scope.setIntensity(next.intensity);
    _scope.setCause(next.cause);
    _scope.setHeldTurns(next.held);
  }

  void set(String label, String intensity, {String cause = ''}) {
    _write(MoodState(label: label.trim().toLowerCase(), intensity: intensity, cause: cleanMoodCause(cause)));
    if (enabled) inner = inner.withoutLead(label);
    if (!(_isTurnBusy?.call() ?? false)) {
      patchTipStamp();
      unawaited(_scope.saveChat());
    }
    _scope.notify();
  }

  void patchTipStamp() {
    for (final m in _scope.session.messages.reversed) {
      if (m.isUser || m.sender == 'System') continue;
      final rs = m.activeMetadata?['realism_state'];
      if (rs is Map && rs.containsKey(kMoodStampLabel)) {
        rs.addAll(stamp);
      }
      return;
    }
  }

  void patchLatestReplyStamps() {
    if (_scope.session.activeGroup == null) {
      patchTipStamp();
      return;
    }
    final seen = <String>{};
    for (final m in _scope.session.messages.reversed) {
      if (m.isUser || m.sender == 'System') continue;
      final sid = m.characterId ?? '';
      if (sid.isEmpty || !seen.add(sid)) continue;
      final member = _scope.groups.members[sid];
      final rs = m.activeMetadata?['realism_state'];
      if (member != null && rs is Map && rs.containsKey(kMoodStampLabel)) {
        rs.addAll(memberMood(member).toStamp());
        if (member.innerLife.feelings.isNotEmpty || rs.containsKey(innerLifeKey)) rs[innerLifeKey] = member.innerLife.json;
      }
      if (seen.length >= _scope.groups.members.length) return;
    }
  }

  void reset() {
    inner = const InnerLife.empty();
    _write(MoodState.neutral);
  }

  void seed(String label, String intensity) {
    inner = const InnerLife.empty();
    _write(MoodState(label: label, intensity: intensity));
  }

  void easeForDays(int days) {
    if (enabled) inner = inner.days(days);
    _write(easeMoodForDays(state, days));
  }

  void easeMembersForDays(int days) {
    if (days <= 0) return;
    for (final entry in _scope.groups.members.entries) {
      final member = entry.value;
      if (_scope.realismSettings().innerLifeEnabled && (_scope.realismEnabledFor?.call(entry.key) ?? _scope.realismEnabled())) {
        member.innerLife = member.innerLife.days(days);
      }
      final stored = memberMood(member);
      if (stored.isNeutral) continue;
      _writeMember(member, easeMoodForDays(stored, days));
    }
  }

  void restoreFromStamp(Map<dynamic, dynamic>? stamp) {
    if (stamp != null && (stamp.containsKey(innerLifeKey) || stamp.containsKey(kMoodStampLabel))) inner = InnerLife.read(stamp[innerLifeKey]);
    _write(MoodState.fromStamp(stamp, state));
  }

  void writeStamp(Map<String, dynamic> out) => out.addAll(stamp);

  static MoodState memberMood(GroupMemberRealism member) =>
      MoodState(label: member.emotion ?? '', intensity: member.emotionIntensity ?? '', cause: member.emotionCause ?? '', held: member.emotionHeldTurns ?? 0);

  static void _writeMember(GroupMemberRealism member, MoodState next) {
    member
      ..emotion = next.label
      ..emotionIntensity = next.intensity
      ..emotionCause = next.cause
      ..emotionHeldTurns = next.held;
  }

  MoodState memberState(String charId) {
    final member = _scope.groups.members[charId];
    return member == null ? MoodState.neutral : memberMood(member);
  }

  void loadFromMember(String charId) {
    final member = _scope.groups.members[charId];
    inner = member?.innerLife ?? const InnerLife.empty();
    _write(
      MoodState(
        label: member?.emotion ?? '',
        intensity: member?.emotionIntensity ?? 'moderate',
        cause: member?.emotionCause ?? '',
        held: member?.emotionHeldTurns ?? 0,
      ),
    );
  }

  void saveToMember(String charId, {bool evenIfEmpty = false}) {
    final live = state;
    _scope.groups.memberForWrite(charId).innerLife = inner;
    if (live.label.isEmpty && !evenIfEmpty) return;
    _writeMember(_scope.groups.memberForWrite(charId), live);
  }

  void setMember(String charId, MoodState next) {
    final member = _scope.groups.memberForWrite(charId);
    if (_scope.realismSettings().innerLifeEnabled && (_scope.realismEnabledFor?.call(charId) ?? _scope.realismEnabled())) {
      member.innerLife = member.innerLife.withoutLead(next.label);
    }
    _writeMember(member, next.copyWith(held: 0));
    _scope.notify();
  }

  void writeMemberFromStamp(String charId, Map<dynamic, dynamic> stamp) {
    final member = _scope.groups.memberForWrite(charId);
    if (stamp.containsKey(innerLifeKey) || stamp.containsKey(kMoodStampLabel)) member.innerLife = InnerLife.read(stamp[innerLifeKey]);
    _writeMember(member, MoodState.fromStamp(stamp, memberMood(member)));
  }

  String get displayLine => moodDisplayLine(state);

  void stampCause(Map<String, dynamic> meta) {
    final cause = state.isNeutral ? '' : cleanMoodCause(state.cause);
    if (meta['emotion_label'] is! String || cause.isEmpty) {
      meta.remove('emotion_cause');
    } else {
      meta['emotion_cause'] = cause;
    }
  }
}
