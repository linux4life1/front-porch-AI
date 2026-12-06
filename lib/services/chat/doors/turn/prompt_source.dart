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
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/chat_defaults.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/chat/doors/turn/prompt_deps.dart';
import 'package:front_porch_ai/services/storage/settings/generation_settings.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/utils/utils.dart';

class PromptSource {
  PromptSource(this._d);

  final PromptDeps _d;

  ({String key, ChatGenerationSettings chat})? _promptPickerPending;

  ChatSessionState get _session => _d.session;
  StorageService get _storageService => _d.services.storage;
  SessionStore get _sessions => _d.doors.sessions();
  GroupChat? get _activeGroup => _session.activeGroup;
  ChatGenerationSettings get _sessionGenSettings => _sessions.genSettings;

  String? get _promptSourceOverride => _activeGroup == null ? _sessionGenSettings.systemPromptSource : null;

  bool get amendmentsAllowed => !(_activeGroup == null && _sessionGenSettings.promptAmendmentsEnabled == false);

  String get groupBasePrompt => resolveGroupBase();

  String resolveGroupBase({bool bot = false, bool scenario = false}) {
    final own = _activeGroup?.systemPrompt ?? '';
    if (own.isNotEmpty) return own;
    final global = _storageService.generationSettings.groupSystemPrompt;
    if (global.trim().isNotEmpty &&
        (!bot || global.trim() != defaultGroupSystemPrompt)) {
      return global;
    }
    return bot || scenario ? '' : defaultGroupSystemPrompt;
  }

  String resolveOneToOneBase(CharacterCard card, {bool bot = false, bool scenario = false}) {
    if (_promptSourceOverride != 'user' && card.systemPrompt.isNotEmpty) {
      return card.systemPrompt;
    }
    final fallback = _storageService.generationSettings.systemPrompt;
    if ((bot || scenario) &&
        (fallback.trim().isEmpty ||
            fallback.trim() == GenerationSettings.defaultSystemPrompt)) {
      return '';
    }
    return fallback.isNotEmpty ? fallback : defaultApiSystemPrompt;
    }

  String get sharedGroupScenario {
    final own = _activeGroup?.scenario ?? '';
    if (own.isNotEmpty) return own;
    final first = _session.groupCharacters.firstOrNull;
    return _sessions.botFor(first) == null ? first?.scenario ?? '' : '';
  }

  String? get promptPickerPendingFor {
    final pending = _promptPickerPending;
    final key = _activeOneToOneKey;
    if (pending == null || key == null) return null;
    if (!identical(pending.chat, _sessionGenSettings) || pending.key != key) {
      return null;
    }
    return key;
  }

  String? get _activeOneToOneKey {
    final card = _activeGroup == null ? _session.activeCharacter : null;
    return card == null ? null : stableGroupIdFrom(card.imagePath, card.name);
  }

  void armPickerIfDue() {
    _promptPickerPending = null;
    final card = _session.activeCharacter;
    if (_activeGroup != null || card == null || card.systemPrompt.isEmpty) {
      return;
    }
    final key = stableGroupIdFrom(card.imagePath, card.name);
    final remembered = _storageService.generationSettings.promptPickerChoices[key];
    if (remembered != null) {
      _applyPromptPreset(remembered);
      return;
    }
    _promptPickerPending = (key: key, chat: _sessionGenSettings);
  }

  void _applyPromptPreset(String preset) {
    _sessionGenSettings.systemPromptSource = preset == 'user' ? 'user' : 'card';
    _sessionGenSettings.promptAmendmentsEnabled = preset != 'card';
  }

  Future<void> applyPromptSourceChoice({String? preset, bool remember = false, bool askEveryChat = false}) async {
    final key = _activeOneToOneKey;
    _promptPickerPending = null;
    if (preset != null && key != null) {
      _applyPromptPreset(preset);
      if (askEveryChat) {
        await _storageService.generationSettings.clearPromptPickerChoice(key);
      } else if (remember) {
        await _storageService.generationSettings.setPromptPickerChoice(key, preset);
      }
      if (_session.currentSessionId != null) await _sessions.save();
    }
    _d.notify();
  }

  Future<bool> setPromptSource({String? source, bool? amendments}) async {
    if (_activeOneToOneKey == null) return false;
    _promptPickerPending = null;
    _sessionGenSettings.systemPromptSource = source;
    _sessionGenSettings.promptAmendmentsEnabled = amendments;
    if (_session.currentSessionId != null) await _sessions.save();
    _d.notify();
    return true;
  }

  Map<String, Object?>? get promptSourceJson {
    final card = _activeGroup == null ? _session.activeCharacter : null;
    if (card == null) return null;
    final g = _storageService.generationSettings;
    return {
      'source': _sessionGenSettings.systemPromptSource,
      'amendments': _sessionGenSettings.promptAmendmentsEnabled,
      if (promptPickerPendingFor != null)
        'picker': {'characterName': card.name, 'cardPrompt': card.systemPrompt, 'userPrompt': g.systemPrompt, 'amendment': g.additionalSystemPrompt},
    };
  }
}
