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
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/facade/chat_tools/chat_tools_context.dart';
import 'package:front_porch_ai/utils/character_id.dart';

class ChatToolsSwitches {
  ChatToolsSwitches(this._ctx);

  final ChatToolsContext _ctx;
  ChatService get _chat => _ctx.chat;
  StorageService get _storage => _ctx.storage;
  void _notify() => _ctx.notify();

  Future<void> setRealismEnabled(bool v) async {
    await _chat.setRealismEnabled(v);
    _notify();
  }

  Future<void> setNeedsEnabled(bool v) async {
    await _chat.setNeedsSimEnabled(v);
    _notify();
  }

  Future<void> setPocketsEnabled(bool v) async {
    await _chat.setPocketsEnabled(v);
    _notify();
  }

  Future<bool> setMemberPockets(String id, bool v) async {
    for (final c in _chat.groupCharacters) {
      if (groupMemberStoreId(c) != id) continue;
      await _chat.setMemberPocketsEnabled(id, v);
      _notify();
      return true;
    }
    return false;
  }

  Future<void> setOneShotEval(bool v) async {
    await _storage.realismSettings.setRealismOneShotEval(v);
    _notify();
  }

  Future<void> setOneShotMode(OneShotMode v) async {
    await _storage.realismSettings.setOneShotMode(v);
    _notify();
  }

  Future<void> setChaosEnabled(bool v) async {
    await _chat.setChaosModeEnabled(v);
    _notify();
  }

  Future<void> setChaosNsfw(bool v) async {
    await _chat.setChaosNsfwEnabled(v);
    _notify();
  }

  Future<void> setAfterglow(bool v) async {
    await _chat.setAfterglowEnabled(v);
    _notify();
  }

  Future<bool> setMemberAfterglow(String id, bool v) => _forMember(id, (m) => _chat.setMemberAfterglowSwitch(m, v));

  Future<bool> setMemberRealism(String id, bool v) => _forMember(id, (m) => _chat.setMemberRealismEnabled(m, v));

  Future<bool> setMemberNeeds(String id, bool v) => _forMember(id, (m) => _chat.setMemberNeedsEnabled(m, v));

  Future<void> setBbEnabled(bool v) async {
    await _chat.setBbEnabled(v);
    _notify();
  }

  Future<bool> setMemberBb(String id, bool v) => _forMember(id, (m) => _chat.setMemberBbEnabled(m, v));

  Future<bool> setMemberChaos(String id, bool v) => _forMember(id, (m) => _chat.setMemberChaosEnabled(m, v));

  Future<bool> setMemberChaosNsfw(String id, bool v) => _forMember(id, (m) => _chat.setMemberChaosNsfw(m, v));

  Future<bool> _forMember(String id, Future<void> Function(String) write) async {
    for (final c in _chat.groupCharacters) {
      if (groupMemberStoreId(c) != id || c.isLite) continue;
      await write(_chat.characterIdFor(c));
      _notify();
      return true;
    }
    return false;
  }

  Future<bool> setMemberRecovery(String id, Object? fields) async {
    if (fields is! Map) return false;
    for (final c in _chat.groupCharacters) {
      if (groupMemberStoreId(c) != id) continue;
      c.frontPorchExtensions = (c.frontPorchExtensions ?? FrontPorchExtensions()).copyWith(
        recovery: RecoveryProfile.fromFields(fields),
      );
      await _chat.persistGroupMemberExtensions(memberId: id);
      _notify();
      return true;
    }
    return false;
  }

  Future<void> setPassageOfTime(bool v) async {
    await _chat.setPassageOfTimeEnabled(v);
    _notify();
  }

  Future<void> setDirectorMode(bool v) async {
    if (v != _chat.observerMode) {
      await _chat.sendMessage(v ? '/director' : '/director off');
    }
    _notify();
  }

  Future<void> setWikiBaseUrl(String url) async {
    await _chat.setWikiBaseUrl(url);
    _notify();
  }
}
