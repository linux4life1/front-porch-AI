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

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/database/database.dart' hide StoryProject;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/story/story.dart';
import 'package:front_porch_ai/services/story_pipeline/story_pipeline.dart';
import 'package:path/path.dart' as p;

class StoryChatHistory {
  StoryChatHistory(this._ctx) : lines = StoryChatLines(_ctx.db);

  final StoryPipelineContext _ctx;

  final StoryChatLines lines;

  AppDatabase get _db => _ctx.db;

  Future<List<String>> previewMessages(StoryProject project) async {
    if (!project.useChatHistory || project.chatHistoryCharacterIds.isEmpty) {
      return [];
    }
    final messages = <String>[];
    try {
      final sessions = await lines.sessionsFor(
        project,
        await resolveSessionCharacterIds(project.chatHistoryCharacterIds),
      );
      for (final session in sessions) {
        for (final line in await lines.linesFor(session)) {
          messages.add(line.text);
        }
        messages.add('--- (session break) ---');
      }
    } catch (e) {
      debugPrint('[StoryPipeline] Chat preview error: $e');
    }
    return messages;
  }

  Future<Set<String>> resolveSessionCharacterIds(List<String> storedIds) async {
    final resolved = <String>{};
    resolved.addAll(storedIds);

    try {
      final allChars = await _db.select(_db.characters).get();
      final allSessions = await _db.select(_db.sessions).get();

      for (final storedId in storedIds) {
        final matchingChar = allChars.where((c) => c.id == storedId);
        if (matchingChar.isEmpty) continue;

        final charName = matchingChar.first.name;

        for (final sess in allSessions) {
          if (sess.characterId == null) continue;
          final sessChar = allChars.where((c) => c.id == sess.characterId);
          if (sessChar.isNotEmpty && sessChar.first.name == charName) {
            resolved.add(sess.characterId!);
          }
        }
      }
    } catch (e) {
      debugPrint('[StoryPipeline] ID resolution error: $e');
    }

    return resolved;
  }

  Future<String> context(StoryProject project) async {
    if (!project.useChatHistory || project.chatHistoryCharacterIds.isEmpty) {
      return '';
    }

    if (project.distilledTimeline.isNotEmpty) {
      debugPrint('[StoryPipeline] Using distilled timeline (${project.distilledTimeline.length} chars)');
      return '\n\n## CANON EVENT TIMELINE (distilled from character chat history)\n'
          'The following is a CHRONOLOGICAL TIMELINE of events extracted from actual conversations '
          'between the user and characters. These events are CANON -- they HAPPENED. The story MUST '
          'be built around this timeline. Each event represents a key plot point, revelation, emotional '
          'beat, or relationship development. The story is a novelization of these events:\n'
          '${await _groupCastRule(project)}'
          '${project.distilledTimeline}\n';
    }

    debugPrint('[StoryPipeline] No distilled timeline, falling back to raw messages');
    try {
      final loaded = await lines.load(project, await resolveSessionCharacterIds(project.chatHistoryCharacterIds));
      if (loaded.isEmpty) return '';
      final allMessages = <String>[];
      String? current;
      for (final line in loaded.lines) {
        if (current != null && line.sessionId != current) {
          allMessages.add('---');
        }
        current = line.sessionId;
        allMessages.add(line.text);
      }
      allMessages.add('---');
      final fullHistory = allMessages.join('\n');
      debugPrint('[StoryPipeline] Loaded ${allMessages.length} raw messages as fallback');
      return '\n\n## CANON CHAT HISTORY (raw messages)\n'
          '${loaded.isGroup ? '${loaded.castSentence()}\n' : ''}'
          'These events are CANON. The story MUST follow them:\n$fullHistory\n';
    } catch (e) {
      debugPrint('[StoryPipeline] Chat history error: $e');
      return '';
    }
  }

  Future<String> _groupCastRule(StoryProject project) async {
    if (project.chatGroupId == null) return '';
    try {
      final loaded = await lines.load(project, const []);
      if (!loaded.isGroup) return '';
      return '${loaded.castSentence()}\n';
    } catch (e) {
      debugPrint('[StoryPipeline] Group cast rule skipped: $e');
      return '';
    }
  }

  Future<List<StoryChatSourceRow>> chatSources() async {
    final names = {for (final c in await _db.select(_db.characters).get()) c.id: c.name};
    final groups = {for (final g in await _db.getAllGroups()) g.id: g.name};
    final sessions = await _db.select(_db.sessions).get();
    final mine = sessions
        .where(
          (s) =>
              s.deletedAt == null &&
              (s.groupId == null ? names.containsKey(s.characterId) : groups.containsKey(s.groupId)),
        )
        .toList();
    final ids = [for (final s in mine) s.id];
    final rows = <StoryChatSourceRow>[];
    const batch = 400;
    final stats = <String, ({int count, int userCount})>{};
    for (var i = 0; i < ids.length; i += batch) {
      final part = await _db.getSessionListStats(ids.sublist(i, (i + batch).clamp(0, ids.length)));
      for (final e in part.entries) {
        stats[e.key] = (count: e.value.count, userCount: e.value.userCount);
      }
    }
    final rosters = <String, List<StoryChatMember>>{};
    for (final s in mine) {
      final stat = stats[s.id];
      if (stat == null || stat.userCount == 0) continue;
      final groupId = s.groupId;
      if (groupId != null) {
        final members = rosters[groupId] ??= await groupRoster(groupId);
        if (members.isEmpty) continue;
        rows.add(
          StoryChatSourceRow(
            characterId: members.first.id,
            characterName: groups[groupId]!,
            sessionId: s.id,
            sessionName: s.name ?? '',
            summary: s.summary ?? '',
            createdAt: s.createdAt,
            messageCount: stat.count,
            groupId: groupId,
            members: members,
          ),
        );
        continue;
      }
      rows.add(
        StoryChatSourceRow(
          characterId: s.characterId!,
          characterName: names[s.characterId]!,
          sessionId: s.id,
          sessionName: s.name ?? '',
          summary: s.summary ?? '',
          createdAt: s.createdAt,
          messageCount: stat.count,
        ),
      );
    }
    rows.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return rows;
  }

  Future<List<StoryChatMember>> groupRoster(String groupId, {String? groupsDir}) async {
    final rows = await _db.getGroupMembers(groupId);
    return [
      for (final row in rows)
        StoryChatMember.fromGroupMember(
          GroupMember.fromRow(row),
          imagePath: groupsDir == null || row.avatarFilename == null
              ? ''
              : p.join(groupsDir, groupId, 'avatars', row.avatarFilename!),
        ),
    ];
  }
}
