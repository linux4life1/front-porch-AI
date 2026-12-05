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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/doors/controls/controls_deps.dart';
import 'package:front_porch_ai/services/chat/group_realism_store.dart';
import 'package:front_porch_ai/services/chat/needs_simulation.dart';

class MemberSwitches {
  MemberSwitches(this.deps);

  final ControlsDeps deps;

  bool chatBbSwitch = true;

  bool bbEnabledFor(String? id) => deps.session.activeGroup == null ? chatBbSwitch : _groups.bbOnFor(id);

  Future<void> setChatBb(bool on) async {
    chatBbSwitch = on;
    applyToAll(bb: on);
    await _commit();
  }

  GroupRealismStore get _groups => deps.graph().groups;

  Iterable<CharacterCard> get _members => [
    for (final c in deps.session.groupCharacters)
      if (!c.isLite) c,
  ];

  CharacterCard? _cardFor(String id) {
    for (final c in deps.session.groupCharacters) {
      if (deps.session.characterIdFor(c) == id) return c;
    }
    return null;
  }

  void seedMissing() {
    if (deps.session.activeGroup == null) return;
    final group = deps.session.activeGroup!;
    for (final c in _members) {
      final id = deps.session.characterIdFor(c);
      if (id.isEmpty) continue;
      final bag = _groups.members[id];
      final realism = bag?.realismSwitch ?? _groups.realismOnFor(id);
      final needs = bag?.needsSwitch ?? _groups.needsOnFor(id);
      final objectives = bag?.objectivesSwitch ?? _groups.objectivesOnFor(id);
      final afterglow = _groups.afterglowOnFor(id);
      final own = _groups.memberForWrite(id);
      own.realismSwitch ??= realism;
      own.needsSwitch ??= needs;
      own.objectivesSwitch ??= objectives;
      own.afterglowSwitch ??= afterglow;
      own.bbSwitch ??= c.frontPorchExtensions?.boonsBogiesChoice ?? _groups.bbOnFor(id);
      own.chaosSwitch ??= (c.frontPorchExtensions?.chaosModeEnabled ?? false) || group.chaosModeEnabled;
      own.chaosNsfw ??= group.chaosNsfwEnabled;
    }
  }

  void reseed() {
    if (deps.session.activeGroup == null) return;
    for (final c in _members) {
      final bag = _groups.members[deps.session.characterIdFor(c)];
      bag?.realismSwitch = null;
      bag?.needsSwitch = null;
      bag?.objectivesSwitch = null;
      bag?.afterglowSwitch = null;
      bag?.bbSwitch = null;
      bag?.chaosSwitch = null;
      bag?.chaosNsfw = null;
    }
    seedMissing();
  }

  void _setRealism(String id, bool on) {
    _groups.memberForWrite(id).realismSwitch = on;
  }

  void _setNeeds(String id, bool on) {
    _groups.memberForWrite(id).needsSwitch = on;
    if (!on || _groups.needsOf(id).isNotEmpty) return;
    final card = _cardFor(id);
    if (card == null) return;
    _groups.setNeeds(id, NeedsSimulation.baselinesFromExtensions(card.frontPorchExtensions));
  }

  void _setAfterglow(String id, bool on) {
    _groups.memberForWrite(id).afterglowSwitch = on;
  }

  void _setObjectives(String id, bool on) {
    _groups.memberForWrite(id).objectivesSwitch = on;
  }

  void _setBb(String id, bool on) {
    _groups.memberForWrite(id).bbSwitch = on;
  }

  void _setChaos(String id, bool on) {
    final own = _groups.memberForWrite(id);
    own.chaosSwitch = on;
    if (!on) {
      own.chaosPressure = 0;
      own.chaosCooldown = 0;
    }
  }

  void _setChaosNsfw(String id, bool on) {
    _groups.memberForWrite(id).chaosNsfw = on;
  }

  Future<void> _commit() async {
    deps.notify();
    await deps.saveChat();
  }

  Future<void> setRealism(String id, bool on) async {
    seedMissing();
    _setRealism(id, on);
    await _commit();
  }

  Future<void> setNeeds(String id, bool on) async {
    seedMissing();
    _setNeeds(id, on);
    await _commit();
  }

  Future<void> setAfterglow(String id, bool on) async {
    seedMissing();
    _setAfterglow(id, on);
    await _commit();
  }

  Future<void> setObjectives(String id, bool on) async {
    seedMissing();
    _setObjectives(id, on);
    await _commit();
  }

  Future<void> setBb(String id, bool on) async {
    seedMissing();
    _setBb(id, on);
    await _commit();
  }

  Future<void> setChaos(String id, bool on) async {
    seedMissing();
    _setChaos(id, on);
    await _commit();
  }

  Future<void> setChaosNsfw(String id, bool on) async {
    seedMissing();
    _setChaosNsfw(id, on);
    await _commit();
  }

  void applyToAll({bool? realism, bool? needs, bool? afterglow, bool? objectives, bool? chaos, bool? bb}) {
    if (deps.session.activeGroup == null) return;
    seedMissing();
    for (final c in _members) {
      final id = deps.session.characterIdFor(c);
      if (id.isEmpty) continue;
      if (realism != null) _setRealism(id, realism);
      if (needs != null) _setNeeds(id, needs);
      if (afterglow != null) _setAfterglow(id, afterglow);
      if (objectives != null) _setObjectives(id, objectives);
      if (chaos != null) _setChaos(id, chaos);
      if (bb != null) _setBb(id, bb);
    }
  }
}
