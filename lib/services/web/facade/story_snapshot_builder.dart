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
import 'package:front_porch_ai/services/story/story_chat_sources.dart';

class StorySnapshotBuilder {
  StorySnapshotBuilder(this._charRepo, this._personaService);

  final CharacterRepository _charRepo;
  final UserPersonaService? _personaService;

  List<Map<String, String>> build(
    StoryProject project, {
    Map<String, String> requestRoles = const {},
    StoryProject? previous,
    List<StoryChatMember> members = const [],
  }) {
    final snapshots = <Map<String, String>>[];

    if (project.chatHistoryCharacterIds.isNotEmpty) {
      final selected = project.chatHistoryCharacterIds.toSet();
      final priorRoles = _rolesFromPrevious(previous);
      var assignedProtagonist = requestRoles.values.contains('Protagonist') || priorRoles.values.contains('Protagonist');

      String roleFor(String id, String name) {
        var role = requestRoles[id] ?? priorRoles[name];
        if (role == null || role.isEmpty) {
          if (!assignedProtagonist) {
            role = 'Protagonist';
            assignedProtagonist = true;
          } else {
            role = 'Supporting';
          }
        }
        return role;
      }

      for (final m in members) {
        if (!selected.contains(m.id)) continue;
        snapshots.add(m.snapshot(roleFor(m.id, m.name)));
      }

      final libraryIds = {
        for (final card in _charRepo.characters)
          if (card.dbId != null) card.dbId!,
      };
      for (final snap in previous?.characterCardSnapshots ?? const []) {
        final id = snap['id'];
        if (id == null || !selected.contains(id)) continue;
        if (snap['self_insert'] == 'true') continue;
        if (libraryIds.contains(id) || members.any((m) => m.id == id)) continue;
        if (snapshots.any((s) => s['id'] == id)) continue;
        snapshots.add({...snap, 'role': roleFor(id, snap['name'] ?? '')});
      }

      for (final card in _charRepo.characters) {
        final id = card.dbId;
        if (id == null || !selected.contains(id)) continue;
        if (members.any((m) => m.id == id)) continue;

        snapshots.add({
          'id': id,
          'name': card.name,
          if (card.ttsVoice?.isNotEmpty == true) 'voice_model': card.ttsVoice!,
          'description': card.description,
          'personality': card.personality,
          'scenario': card.scenario,
          'first_message': card.firstMessage,
          'system_prompt': card.systemPrompt,
          'role': roleFor(id, card.name),
        });
      }
    }

    if (project.includeUserPersona) {
      final persona = _personaService?.persona;
      if (persona != null) {
        snapshots.add({
          'name': persona.name,
          'personality': persona.persona,
          'scenario': '',
          'first_message': '',
          'system_prompt': '',
          'role': project.userPersonaRole.isEmpty ? 'Protagonist' : project.userPersonaRole,
          'self_insert': 'true',
        });
      }
    }

    return snapshots;
  }

  Map<String, String> _rolesFromPrevious(StoryProject? previous) {
    final roles = <String, String>{};
    if (previous == null) return roles;
    for (final snap in previous.characterCardSnapshots) {
      if (snap['self_insert'] == 'true') continue;
      final name = snap['name'];
      final role = snap['role'];
      if (name != null && name.isNotEmpty && role != null && role.isNotEmpty) {
        roles[name] = role;
      }
    }
    return roles;
  }
}
