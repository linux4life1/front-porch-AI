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

const int kShortChatMessages = 20;

const int kChatSourcePageSize = 50;

const Map<String, int> kChatMessagesForLength = {'Short': 60, 'Standard': 150, 'Epic': 400};

String suggestedLengthForChat(int messages) => messages < kChatMessagesForLength['Standard']! ? 'Short' : 'Standard';

String? chatLengthWarning(int messages, String length) {
  final needed = kChatMessagesForLength[length];
  if (messages <= 0 || needed == null || messages >= needed) return null;
  final count = '$messages message${messages == 1 ? '' : 's'}';
  return length == 'Short'
      ? 'This chat has $count. Even the shortest length is a 30,000-word '
            'novella, so most of the story will be invented around the chat.'
      : 'This chat has $count. A story this long will be mostly invented. '
            'A shorter length stays closer to the chat.';
}

class StoryChatMember {
  const StoryChatMember({
    required this.id,
    required this.name,
    this.description = '',
    this.personality = '',
    this.scenario = '',
    this.firstMessage = '',
    this.systemPrompt = '',
    this.imagePath = '',
    this.voiceModel,
  });

  factory StoryChatMember.fromGroupMember(GroupMember m, {String imagePath = ''}) => StoryChatMember(
    id: m.id,
    name: m.name,
    voiceModel: m.ttsVoice,
    description: m.description,
    personality: m.personality,
    scenario: m.scenario,
    firstMessage: m.firstMessage,
    systemPrompt: m.systemPrompt,
    imagePath: imagePath,
  );

  final String id;
  final String name;
  final String description;
  final String personality;
  final String scenario;
  final String firstMessage;
  final String systemPrompt;

  final String imagePath;
  final String? voiceModel;

  Map<String, String> snapshot(String role) => {
    'id': id,
    'name': name,
    'description': description,
    'personality': personality,
    'scenario': scenario,
    'first_message': firstMessage,
    'system_prompt': systemPrompt,
    'role': role,
    if (voiceModel?.isNotEmpty == true) 'voice_model': voiceModel!,
  };

  Map<String, dynamic> toJson() => {'id': id, 'name': name};
}

String joinCastNames(Iterable<String> names) {
  final list = names.toList();
  if (list.isEmpty) return '';
  if (list.length == 1) return list.single;
  return '${list.sublist(0, list.length - 1).join(', ')} & ${list.last}';
}

class StoryChatSourceRow {
  const StoryChatSourceRow({
    required this.characterId,
    required this.characterName,
    required this.sessionId,
    required this.sessionName,
    required this.summary,
    required this.createdAt,
    required this.messageCount,
    this.groupId,
    this.members = const [],
  });

  final String characterId;
  final String characterName;
  final String sessionId;
  final String sessionName;
  final String summary;
  final DateTime createdAt;
  final int messageCount;

  final String? groupId;

  final List<StoryChatMember> members;

  bool get isGroup => groupId != null;
  bool get isShort => messageCount < kShortChatMessages;

  String get memberLine => joinCastNames(members.map((m) => m.name));

  Map<String, dynamic> toJson() => {
    'character_id': characterId,
    'character_name': characterName,
    'session_id': sessionId,
    'session_name': sessionName,
    'date': createdAt.toIso8601String(),
    'message_count': messageCount,
    'short': isShort,
    if (groupId != null) 'group_id': groupId,
    if (groupId != null) 'group_name': characterName,
    if (groupId != null) 'members': [for (final m in members) m.toJson()],
  };
}

List<StoryChatSourceRow> filterChatSources(List<StoryChatSourceRow> rows, String query) {
  final words = query.toLowerCase().split(RegExp(r'\s+'))..removeWhere((w) => w.isEmpty);
  if (words.isEmpty) return rows;
  return rows.where((r) {
    final hay = '${r.characterName} ${r.sessionName} ${r.memberLine}'.toLowerCase();
    return words.every(hay.contains);
  }).toList();
}

StoryChatMember storyMemberFromCard(CharacterCard card) => StoryChatMember(
  id: card.dbId ?? card.name,
  name: card.name,
  voiceModel: card.ttsVoice,
  description: card.description,
  personality: card.personality,
  scenario: card.scenario,
  firstMessage: card.firstMessage,
  systemPrompt: card.systemPrompt,
  imagePath: card.imagePath ?? '',
);
