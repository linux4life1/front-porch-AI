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
import 'dart:convert';
import 'dart:io';

import 'waifu_lessons.dart';
import 'waifu_review.dart';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/image/civitai_download.dart' show writeFileAtomically;
import 'package:front_porch_ai/services/waifu/waifu_jail.dart';
import 'package:front_porch_ai/services/waifu/waifu_session.dart';
import 'package:front_porch_ai/services/waifu/waifu_sit_down.dart';
import 'package:front_porch_ai/services/waifu/waifu_todos.dart';
import 'package:path/path.dart' as p;

const kWaifuLastFile = 'last_waifu.json';
const kWaifuProjectsFile = 'projects.json';
const kWaifuStoreFolder = 'waifu';

String waifuStoreDirectory(String dataRoot) => p.join(dataRoot, kWaifuStoreFolder);

String waifuSessionSlug(String folderRoot) {
  final n = p.normalize(folderRoot);
  var h = 0;
  for (final c in n.codeUnits) {
    h = (h * 33 + c) & 0x7fffffff;
  }
  final base = p.basename(n).replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  return '${base}_$h';
}

class WaifuProject {
  const WaifuProject({required this.folderRoot, required this.title, required this.coworker, required this.touchedMs, this.members, this.openTasks});
  final int? members, openTasks;
  factory WaifuProject.snapshot(WaifuSession s, int touchedMs) => WaifuProject(
    folderRoot: s.folderRoot,
    title: s.title,
    coworker: s.member(s.roster.first),
    touchedMs: touchedMs,
    members: s.roster.length,
    openTasks: s.tasks.where((t) => t.lane != WaifuLane.done).length,
  );

  final String folderRoot;
  final String title;
  final CharacterCard coworker;
  final int touchedMs;

  String get folderName => p.basename(folderRoot);
}

Map<String, dynamic> _coworkerMap(CharacterCard c) => {
  'name': c.name,
  if (c.isLite) 'lite': true,
  'personality': c.personality,
  'description': c.description,
  'systemPrompt': c.systemPrompt,
  'mesExample': c.mesExample,
  if (c.mesExample.trim().isEmpty && c.firstMessage.isNotEmpty) 'firstMessage': String.fromCharCodes(c.firstMessage.runes.take(1600)),
  if (c.isBotCard) ...{'botScope': c.scenario, 'botBehaviorInstructions': c.behaviorInstructions},
  if (c.imagePath != null) 'imagePath': c.imagePath,
  if (c.dbId != null) 'dbId': c.dbId,
};

CharacterCard _coworkerFrom(Map map) {
  final card = CharacterCard(
    frontPorchExtensions: map['lite'] == true ? FrontPorchExtensions(tier: 'lite') : null,
    name: map['name']?.toString() ?? 'Coworker',
    personality: map['personality']?.toString() ?? '',
    description: map['description']?.toString() ?? '',
    systemPrompt: map['systemPrompt']?.toString() ?? '',
    firstMessage: map['firstMessage']?.toString() ?? '',
    mesExample: map['mesExample']?.toString() ?? '',
    imagePath: map['imagePath']?.toString(),
    dbId: _nonEmpty(map['dbId']),
  );
  if (map['botScope'] case final String scope) {
    card.scenario = scope;
    final instructions = map['botBehaviorInstructions'];
    card.setBotCard(true, instructions is String ? instructions : '');
  }
  return card;
}

String? _nonEmpty(Object? raw) {
  final s = raw?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}

class WaifuSessionUnreadable implements Exception {
  const WaifuSessionUnreadable(this.path, this.cause);

  final String path;
  final Object cause;

  @override
  String toString() => 'its saved session is damaged. Use Forget this project to start over.';
}

String _json(Object value) => const JsonEncoder.withIndent('  ').convert(value);

class WaifuStore {
  WaifuStore(this.directory);

  final String directory;

  static final _queues = <String, Future<void>>{};

  Future<void> _serial(Future<void> Function() write) {
    final key = p.normalize(directory);
    final next = (_queues[key] ?? Future<void>.value()).then((_) => write());
    final tail = next.then<void>((_) {}, onError: (Object _) {});
    _queues[key] = tail;
    unawaited(
      tail.then((_) {
        if (identical(_queues[key], tail)) _queues.remove(key);
      }),
    );
    return next;
  }

  // Only a checkpoint is persistent. Never index the training project.
  File get _practiceFile => File(p.join(directory, 'practice-v1.txt'));

  Future<int> practiceStep() async {
    await _queues[p.normalize(directory)];
    try {
      return int.tryParse(await _practiceFile.readAsString()) ?? 0;
    } on FileSystemException {
      return 0;
    }
  }

  Future<void> savePracticeStep(int step) => _serial(() async {
    await Directory(directory).create(recursive: true);
    await writeFileAtomically(_practiceFile, step.toString());
  });

  File get _lastFile => File(p.join(directory, kWaifuLastFile));
  File get _indexFile => File(p.join(directory, kWaifuProjectsFile));
  File _sessionFile(String folder) => File(p.join(directory, 'sessions', '${waifuSessionSlug(folder)}.json'));

  Future<void> saveLast(WaifuSession session) => _serial(() async {
    await Directory(p.join(directory, 'sessions')).create(recursive: true);
    final text = _json(_sessionMap(session));
    await writeFileAtomically(_lastFile, text);
    await writeFileAtomically(_sessionFile(session.folderRoot), text);
    await waifuSaveTodos(session.folderRoot, session.todos);
    await _upsertIndex(session);
  });

  Future<WaifuSession?> loadLast() async {
    final projects = await listProjects();
    if (projects.isNotEmpty) {
      return loadSession(projects.first.folderRoot);
    }
    return _readSessionFile(_lastFile);
  }

  Future<List<WaifuProject>> listProjects() async {
    await _migrateLastIntoIndex();
    return _readIndex();
  }

  Future<WaifuSession?> loadSession(String folderRoot) async {
    final own = await _readSessionFile(_sessionFile(folderRoot));
    if (own != null) return own;
    try {
      final last = await _readSessionFile(_lastFile);
      if (last != null && last.folderRoot == folderRoot) return last;
    } on WaifuSessionUnreadable catch (e) {
      debugPrint('[waifu] skipped $kWaifuLastFile: $e');
    }
    return null;
  }

  Future<WaifuPorchConsent?> loadPorchConsent(String folderRoot) async {
    final own = await _readConsentFile(_sessionFile(folderRoot));
    if (own != null) return own;
    if (!await _lastFile.exists()) return null;
    try {
      final map = jsonDecode(await _lastFile.readAsString());
      if (map is! Map) return null;
      if (map['folderRoot']?.toString() != folderRoot) return null;
      return waifuPorchConsentFromMap(map);
    } on FormatException catch (e) {
      debugPrint('[waifu] unreadable $kWaifuLastFile, consent asked again: $e');
      return null;
    }
  }

  Future<WaifuPorchConsent?> _readConsentFile(File file) async {
    if (!await file.exists()) return null;
    try {
      final map = jsonDecode(await file.readAsString());
      if (map is! Map) return null;
      return waifuPorchConsentFromMap(map);
    } on FormatException catch (e) {
      debugPrint('[waifu] unreadable ${file.path}, consent asked again: $e');
      return null;
    }
  }

  Future<void> forgetProject(String folderRoot) => _serial(() async {
    final file = _sessionFile(folderRoot);
    if (await file.exists()) await file.delete();
    if (await _lastFolderRoot() == folderRoot) await _lastFile.delete();
    final projects = await listProjects();
    final next = [
      for (final p in projects)
        if (p.folderRoot != folderRoot) p,
    ];
    await _writeIndex(next);
  });

  Future<String?> _lastFolderRoot() async {
    if (!await _lastFile.exists()) return null;
    try {
      final map = jsonDecode(await _lastFile.readAsString());
      return map is Map ? map['folderRoot']?.toString() : null;
    } catch (e) {
      debugPrint('[waifu] unreadable $kWaifuLastFile: $e');
      return null;
    }
  }

  Map<String, dynamic> _sessionMap(WaifuSession session) => {
    'title': session.title,
    'folderRoot': session.folderRoot,
    'mode': session.mode.name,
    'pathMode': session.pathMode.name,
    'honestyAccepted': true,
    'mcpOptIn': session.mcpOptIn,
    'interaction': session.interaction.name,
    'teamDynamics': session.dynamics.toJson(),
    'teamProgress': session.dynamics.progressToJson(),
    'teamMemories': session.dynamics.memoriesToJson(),
    'preserveThinking': session.preserveThinking,
    'openCodeSessionId': ?session.openCodeSessionId,
    'toolsSupported': session.toolsSupported,
    'autoLearn': session.autoLearn,
    'lessons': [for (final l in session.lessons) l.toJson()],
    'showTokenCounts': session.showTokenCounts,
    'tokensUsed': session.tokensUsed,
    'contextBudget': session.contextBudget,
    'tokensFromApi': session.tokensFromApi,
    'compactPasses': session.compactPasses,
    'themeOverrides': session.themeOverrides.toJson(),
    if (session.genSettings.hasOverrides) 'genSettings': session.genSettings.toJson(),
    'coworker': _coworkerMap(session.member(0)),
    'teamSettings': session.teamSettings,
    'members': [for (var i = 1; i < session.memberCount; i++) _coworkerMap(session.member(i))],
    'activeMember': session.activeMember,
    'twilight': session.twilight,
    'rain': session.rain,
    'glassBlur': session.glassBlur,
    'glassOpacity': session.glassOpacity,
    'tasks': [
      for (final t in session.tasks)
        {
          'title': t.title,
          'owner': t.owner,
          'lane': t.lane.name,
          'reviewer': ?t.reviewer,
          if (t.reviewCredited) 'reviewCredited': true,
          if (t.turns.isNotEmpty) 'turns': t.turns.map((turn) => turn.toJson()).toList(),
        },
    ],
    'transcript': [
      for (final m in session.transcript)
        {
          'kind': m.kind.name,
          if (m.speaker != 0) 'speaker': m.speaker,
          'isUser': m.isUser,
          'text': m.text,
          if (m.reasoning.isNotEmpty) 'reasoning': m.reasoning,
          if (m.imagePath != null) 'imagePath': m.imagePath,
          if (m.hidden) 'hidden': true,
          if (m.toolName != null) 'toolName': m.toolName,
          if (m.toolOk != null) 'toolOk': m.toolOk,
          if (m.toolPath != null) 'toolPath': m.toolPath,
          if (m.toolCallId != null) 'toolCallId': m.toolCallId,
          if (m.toolArgs != null) 'toolArgs': m.toolArgs,
          if (m.detail != null) 'detail': m.detail,
        },
    ],
  };

  Future<void> _upsertIndex(WaifuSession session) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final projects = await _readIndex();
    final next = <WaifuProject>[
      WaifuProject.snapshot(session, now),
      for (final p in projects)
        if (p.folderRoot != session.folderRoot) p,
    ];
    await _writeIndex(next);
  }

  Future<void> _writeIndex(List<WaifuProject> projects) async {
    await Directory(directory).create(recursive: true);
    final list = [
      for (final p in projects)
        {
          'folderRoot': p.folderRoot,
          'title': p.title,
          'touchedMs': p.touchedMs,
          'members': p.members,
          'openTasks': p.openTasks,
          'coworker': _coworkerMap(p.coworker),
        },
    ];
    await writeFileAtomically(_indexFile, _json(list));
  }

  Future<List<WaifuProject>> _readIndex() async {
    if (!await _indexFile.exists()) return const [];
    try {
      final decoded = jsonDecode(await _indexFile.readAsString());
      if (decoded is! List) return const [];
      final out = <WaifuProject>[];
      for (final e in decoded) {
        if (e is! Map) continue;
        final folder = e['folderRoot']?.toString() ?? '';
        if (folder.isEmpty) continue;
        final coworker = e['coworker'];
        out.add(
          WaifuProject(
            folderRoot: folder,
            title: e['title']?.toString() ?? '',
            coworker: coworker is Map ? _coworkerFrom(coworker) : CharacterCard(name: 'Coworker'),
            members: int.tryParse(e['members'].toString()),
            openTasks: int.tryParse(e['openTasks'].toString()),
            touchedMs: (e['touchedMs'] as num?)?.toInt() ?? 0,
          ),
        );
      }
      out.sort((a, b) => b.touchedMs.compareTo(a.touchedMs));
      return out;
    } catch (e) {
      final keep = '${_indexFile.path}.unreadable';
      debugPrint('[waifu] unreadable $kWaifuProjectsFile, kept as $keep: $e');
      try {
        await _indexFile.copy(keep);
      } on FileSystemException catch (copyError) {
        debugPrint('[waifu] could not keep $keep: $copyError');
      }
      return const [];
    }
  }

  Future<void> _migrateLastIntoIndex() async {
    if (await _indexFile.exists()) return;
    final WaifuSession? last;
    try {
      last = await _readSessionFile(_lastFile);
    } on WaifuSessionUnreadable catch (e) {
      debugPrint('[waifu] not migrating $kWaifuLastFile: $e');
      return;
    }
    if (last == null) return;
    await _writeIndex([WaifuProject.snapshot(last, DateTime.now().millisecondsSinceEpoch)]);
    await Directory(p.join(directory, 'sessions')).create(recursive: true);
    final sessionFile = _sessionFile(last.folderRoot);
    if (!await sessionFile.exists()) {
      await writeFileAtomically(sessionFile, _json(_sessionMap(last)));
    }
  }

  Future<WaifuSession?> _readSessionFile(File file) async {
    if (!await file.exists()) return null;
    try {
      final map = jsonDecode(await file.readAsString());
      if (map is! Map) throw const FormatException('not a JSON object');
      final coworker = map['coworker'];
      if (coworker is! Map) throw const FormatException('no coworker');
      final folder = map['folderRoot']?.toString() ?? '';
      if (folder.isEmpty) throw const FormatException('no folder');
      final modeName = map['mode']?.toString() ?? 'build';
      final mode = WaifuMode.values.firstWhere((m) => m.name == modeName, orElse: () => WaifuMode.build);
      final pathModeName = map['pathMode']?.toString() ?? '';
      final pathMode = WaifuPathMode.values.firstWhere((scope) => scope.name == pathModeName, orElse: () => WaifuPathMode.folderJail);
      final transcript = <WaifuMessage>[];
      final raw = map['transcript'];
      if (raw is List) {
        for (final e in raw) {
          if (e is! Map) continue;
          final text = e['text']?.toString() ?? '';
          transcript.add(
            WaifuMessage(
              speaker: int.tryParse("${e['speaker']}") ?? 0,
              kind: waifuMsgKindFromStored(kindName: e['kind']?.toString(), isUser: e['isUser'] == true, hidden: e['hidden'] == true),
              text: text,
              reasoning: e['reasoning']?.toString() ?? '',
              imagePath: e['imagePath']?.toString(),
              toolName: e['toolName']?.toString(),
              toolOk: e.containsKey('toolOk') ? e['toolOk'] == true : null,
              toolPath: e['toolPath']?.toString(),
              toolCallId: e['toolCallId']?.toString(),
              toolArgs: e['toolArgs'] is Map ? Map<String, dynamic>.from(e['toolArgs'] as Map) : null,
              detail: e['detail']?.toString(),
            ),
          );
        }
      }
      // Chips are presentation data. Rebuild them from the persisted tool
      // rows, which may precede or follow the streaming assistant placeholder.
      int? speakerRow;
      final calls = <WaifuToolChip>[];
      void finishTurn() {
        final index = speakerRow;
        if (index != null && calls.isNotEmpty) transcript[index] = transcript[index].copyWith(chips: List.of(calls));
        calls.clear();
        speakerRow = null;
      }

      for (var i = 0; i < transcript.length; i++) {
        final row = transcript[i];
        if (row.isUser) finishTurn();
        if (row.kind == WaifuMsgKind.assistant) speakerRow = i;
        if (row.kind == WaifuMsgKind.tool) {
          calls.add(WaifuToolChip(name: row.toolName ?? 'tool', detail: row.text, ok: row.toolOk == true, callId: row.toolCallId ?? ''));
        }
      }
      finishTurn();
      final used = (map['tokensUsed'] as num?)?.toInt() ?? 0;
      final budgetRaw = (map['contextBudget'] as num?)?.toInt();
      final rawTheme = map['themeOverrides'];
      final todos = WaifuTodos();
      final todoFile = waifuTodosFile(folder);
      if (await todoFile.exists()) {
        await waifuLoadTodos(folder, todos);
      } else {
        todos.write(map['todos']);
        if (todos.items.isNotEmpty) {
          await waifuSaveTodos(folder, todos);
        }
      }
      final session =
          WaifuSession(
              folderRoot: folder,
              coworker: _coworkerFrom(coworker),
              mode: mode,
              pathMode: pathMode,
              title: map['title']?.toString() ?? '',
              transcript: transcript,
              todos: todos,
              mcpOptIn: map['mcpOptIn'] == true,
              preserveThinking: map['preserveThinking'] == true,
              toolsSupported: map['toolsSupported'] != false,
              themeOverrides: rawTheme is Map ? ChatThemeOverrides.fromJson(Map<String, dynamic>.from(rawTheme)) : null,
            )
            ..twilight = map['twilight'] == true
            ..rain = map['rain'] != false
            ..glassBlur = (double.tryParse(map['glassBlur'].toString()) ?? 20).clamp(0.0, 24.0)
            ..glassOpacity = (double.tryParse(map['glassOpacity'].toString()) ?? .54).clamp(.28, .90)
            ..interaction = WaifuInteraction.values.firstWhere((v) => v.name == map['interaction'], orElse: () => WaifuInteraction.pair)
            ..showTokenCounts = map['showTokenCounts'] == true
            ..tokensUsed = used < 0 ? 0 : used
            ..tokensFromApi = map['tokensFromApi'] == true
            ..openCodeSessionId = _nonEmpty(map['openCodeSessionId'])
            ..compactPasses = (map['compactPasses'] as num?)?.toInt() ?? 0
            ..contextBudget = (budgetRaw != null && budgetRaw > 0) ? budgetRaw : 8192;
      session.autoLearn = map['autoLearn'] == true;
      session.lessons.addAll(WaifuLesson.restore(map['lessons']));
      if (map['members'] case final List members) {
        for (final raw in members.whereType<Map>()) {
          session.addMember(_coworkerFrom(raw));
        }
      }
      session.restoreTeam(map['teamSettings']);
      session.dynamics.restore(map['teamDynamics'], session.memberCount);
      session.dynamics.restoreProgress(map['teamProgress'], map['teamMemories'], session.memberCount);
      if (map['activeMember'] case final int slot) session.selectMember(slot);
      if (map['tasks'] case final List tasks) {
        for (final raw in tasks.whereType<Map>()) {
          final title = _nonEmpty(raw['title']);
          if (title == null) continue;
          final owner = raw['owner'];
          session.tasks.add(
            WaifuTask(
                title,
                owner is int && session.roster.contains(owner) ? owner : session.roster.first,
                lane: WaifuLane.values.firstWhere((l) => l.name == raw['lane'], orElse: () => WaifuLane.backlog),
              )
              ..reviewCredited = raw['reviewCredited'] == true
              ..reviewer = session.roster.contains(raw['reviewer']) && raw['lane'] == WaifuLane.review.name ? raw['reviewer'] as int : null
              ..turns.addAll([
                if (raw['turns'] case final List turns)
                  for (final item in turns) ?WaifuTaskTurn.restore(item, transcript.length, session.memberCount),
              ]),
          );
        }
      }
      final gen = map['genSettings'];
      if (gen is Map) {
        session.genSettings = ChatGenerationSettings.fromJson(Map<String, dynamic>.from(gen));
      }
      final traces = map['toolTraces'];
      if (traces is List) {
        for (final t in traces) {
          if (t is! String || t.isEmpty) continue;
          final first = t.split('\n').first;
          final name = first.replaceAll(RegExp(r'[\[\]]'), ' ').trim().split(' ').first;
          transcript.add(WaifuMessage.tool(name: name.isEmpty ? 'tool' : name, output: t, ok: !t.contains('error')));
        }
      }
      if (session.todos.items.isEmpty) {
        await waifuLoadTodos(folder, session.todos);
      }
      return session;
    } catch (e) {
      debugPrint('[waifu] unreadable session ${file.path}: $e');
      throw WaifuSessionUnreadable(file.path, e);
    }
  }
}
