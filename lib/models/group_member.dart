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

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/models/lorebook.dart';

class GroupMember {
  final String id; // UUID PK within the group
  final String groupId;

  final String name;
  final String description;
  final String personality;
  final String scenario;
  final String firstMessage;
  final String mesExample;
  final String systemPrompt;
  final String postHistoryInstructions;
  final List<String> alternateGreetings;
  final List<String> tags;
  final String?
  avatarFilename; // basename only; resolve as path.join(storage.groupsDir.path, groupId, 'avatars', filename) (no dedicated group*Dir helpers added per strict no-new-methods rule)
  final String? ttsVoice;
  final Lorebook? lorebook;
  final List<String> worldNames;
  final Map<String, dynamic>? frontPorchExtensions; // parsed
  final Map<String, dynamic>? rawExtensions;
  final Map<String, dynamic> memberState; // small group-scoped JSON

  GroupMember({
    required this.id,
    required this.groupId,
    required this.name,
    this.description = '',
    this.personality = '',
    this.scenario = '',
    this.firstMessage = '',
    this.mesExample = '',
    this.systemPrompt = '',
    this.postHistoryInstructions = '',
    this.alternateGreetings = const [],
    this.tags = const [],
    this.avatarFilename,
    this.ttsVoice,
    this.lorebook,
    this.worldNames = const [],
    this.frontPorchExtensions,
    this.rawExtensions,
    this.memberState = const {},
  });

  factory GroupMember.fromRow(GroupMemberRow row) {
    List<String> parseStringList(String? jsonStr) {
      if (jsonStr == null || jsonStr.isEmpty || jsonStr == '[]') return [];
      try {
        final decoded = jsonDecode(jsonStr);
        if (decoded is List) {
          return decoded.map((e) => e.toString()).toList();
        }
      } catch (e) {
        debugPrint(
          '[GroupMember.fromRow] parseStringList failed: $e (silent default [] used; data may be lost on bad import/sync)',
        );
      }
      return [];
    }

    Lorebook? parseLorebook(String? jsonStr) {
      if (jsonStr == null || jsonStr.isEmpty) return null;
      try {
        final decoded = jsonDecode(jsonStr);
        if (decoded is Map) {
          return Lorebook.fromJson(Map<String, dynamic>.from(decoded));
        }
      } catch (e) {
        debugPrint('[GroupMember.fromRow] parseLorebook failed: $e (silent default null used)');
      }
      return null;
    }

    Map<String, dynamic>? parseMap(String? jsonStr) {
      if (jsonStr == null || jsonStr.isEmpty || jsonStr == '{}') return null;
      try {
        final decoded = jsonDecode(jsonStr);
        if (decoded is Map) {
          return Map<String, dynamic>.from(decoded);
        }
      } catch (e) {
        debugPrint(
          '[GroupMember.fromRow] parseMap failed: $e (silent default null used; data may be lost on bad import/sync)',
        );
      }
      return null;
    }

    return GroupMember(
      id: row.id,
      groupId: row.groupId,
      name: row.name,
      description: row.description,
      personality: row.personality,
      scenario: row.scenario,
      firstMessage: row.firstMessage,
      mesExample: row.mesExample,
      systemPrompt: row.systemPrompt,
      postHistoryInstructions: row.postHistoryInstructions,
      alternateGreetings: parseStringList(row.alternateGreetings),
      tags: parseStringList(row.tags),
      avatarFilename: row.avatarFilename,
      ttsVoice: row.ttsVoice,
      lorebook: parseLorebook(row.lorebook),
      worldNames: parseStringList(row.worldNames),
      frontPorchExtensions: parseMap(row.frontPorchExtensions),
      rawExtensions: parseMap(row.rawExtensions),
      memberState: parseMap(row.memberState) ?? const {},
    );
  }

  String? get originStableId {
    final v = memberState['originStableId'];
    return (v is String && v.isNotEmpty) ? v : null;
  }

  String? get originLibraryDbId {
    final v = memberState['originLibraryDbId'];
    return (v is String && v.isNotEmpty) ? v : null;
  }

  static String encodeProvenance({required String? originStableId, String? originLibraryDbId}) {
    final map = <String, dynamic>{};
    final sid = originStableId?.trim();
    if (sid != null && sid.isNotEmpty) map['originStableId'] = sid;
    final dbId = originLibraryDbId?.trim();
    if (dbId != null && dbId.isNotEmpty) map['originLibraryDbId'] = dbId;
    return jsonEncode(map);
  }

  CharacterCard toCharacterCard({required String resolvedImagePath}) {
    FrontPorchExtensions? fpExt;
    if (frontPorchExtensions != null) {
      try {
        fpExt = FrontPorchExtensions.fromJson(frontPorchExtensions!, alternateGreetings: alternateGreetings);
      } catch (_) { /* no-op */ }
    }

    final card = CharacterCard(
      dbId: id,
      name: name,
      description: description,
      personality: personality,
      scenario: scenario,
      firstMessage: firstMessage,
      mesExample: mesExample,
      systemPrompt: systemPrompt,
      postHistoryInstructions: postHistoryInstructions,
      alternateGreetings: List.from(alternateGreetings),
      tags: List.from(tags),
      imagePath: resolvedImagePath,
      ttsVoice: ttsVoice,
      lorebook: lorebook != null ? Lorebook(entries: List.from(lorebook!.entries)) : null,
      worldNames: List.from(worldNames),
      frontPorchExtensions: fpExt,
      rawExtensions: rawExtensions != null ? Map<String, dynamic>.from(rawExtensions!) : null,
      avatarImages: null,
      primeAvatarIndex: 1,
    );
    card.originLibraryDbId = originLibraryDbId;
    card.originStableId = originStableId;
    return card;
  }
}
