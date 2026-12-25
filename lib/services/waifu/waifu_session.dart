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

import 'dart:typed_data';

import 'package:front_porch_ai/services/chat/group_dynamics.dart';

import 'waifu_dynamics.dart';
import 'waifu_card_match.dart';
import 'waifu_lessons.dart';
import 'waifu_member_model.dart';
import 'waifu_review.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/waifu/waifu_brand.dart';
import 'package:front_porch_ai/services/waifu/waifu_jail.dart';
import 'package:front_porch_ai/services/waifu/waifu_lang_runtime.dart';
import 'package:front_porch_ai/services/waifu/waifu_sit_down.dart';
import 'package:front_porch_ai/services/waifu/waifu_todos.dart';

String waifuTitleFrom(String task) {
  final t = task.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (t.isEmpty) return kWaifuCoderName;
  if (t.length <= 48) return t;
  return '${t.substring(0, 48).trimRight()}…';
}

class WaifuToolChip {
  const WaifuToolChip({
    required this.name,
    required this.detail,
    required this.ok,
    this.pending = false,
    this.callId = '',
  });

  final String name;
  final String detail;
  final bool ok;
  final bool pending;
  final String callId;
}

class WaifuWriteRecord {
  const WaifuWriteRecord({
    required this.relativePath,
    required this.before,
    required this.after,
  });

  final String relativePath;
  final String before;
  final String after;
}

enum StudioRole {
  general('Generalist', ''),
  builder(
    'Builder',
    'Prioritize small, maintainable changes and verify the result.',
  ),
  reviewer(
    'Reviewer',
    'Lead with concrete defects, regressions and supporting evidence.',
  ),
  tester('Tester', 'Look for edge cases and reproducible tests.'),
  architect(
    'Architect',
    'Explain boundaries, dependencies and design tradeoffs.',
  );

  const StudioRole(this.label, this.guidance);
  final String label;
  final String guidance;
}

enum WaifuInteraction { focus, pair, chatty }

enum WaifuMsgKind { user, assistant, tool, recap, stage, banter }

WaifuMsgKind waifuMsgKindFromStored({
  String? kindName,
  required bool isUser,
  required bool hidden,
}) {
  final name = kindName?.trim() ?? '';
  if (name.isNotEmpty) {
    for (final k in WaifuMsgKind.values) {
      if (k.name == name) return k;
    }
  }
  if (hidden) return WaifuMsgKind.recap;
  return isUser ? WaifuMsgKind.user : WaifuMsgKind.assistant;
}

class WaifuMessage {
  const WaifuMessage({
    WaifuMsgKind? kind,
    bool isUser = false,
    bool hidden = false,
    required this.text,
    this.speaker = 0,
    this.chips = const [],
    this.reasoning = '',
    this.thinkingStartMs,
    this.thinkingMs = 0,
    this.imagePath,
    this.toolName,
    this.toolOk,
    this.toolPath,
    this.toolCallId,
    this.toolArgs,
    this.detail,
  }) : kind =
           kind ??
           (hidden
               ? WaifuMsgKind.recap
               : (isUser ? WaifuMsgKind.user : WaifuMsgKind.assistant));

  const WaifuMessage.user(String text, {String? imagePath})
    : this(kind: WaifuMsgKind.user, text: text, imagePath: imagePath);

  const WaifuMessage.assistant(
    String text, {
    int speaker = 0,
    List<WaifuToolChip> chips = const [],
    String reasoning = '',
    int? thinkingStartMs,
    int thinkingMs = 0,
    String? imagePath,
  }) : this(
         kind: WaifuMsgKind.assistant,
         text: text,
         speaker: speaker,
         chips: chips,
         reasoning: reasoning,
         thinkingStartMs: thinkingStartMs,
         thinkingMs: thinkingMs,
         imagePath: imagePath,
       );

  const WaifuMessage.recap(String text)
    : this(kind: WaifuMsgKind.recap, text: text);

  const WaifuMessage.stage(String line, {String? detail})
    : this(kind: WaifuMsgKind.stage, text: line, detail: detail);

  const WaifuMessage.tool({
    required String name,
    required String output,
    required bool ok,
    String? path,
    String? callId,
    Map<String, dynamic>? args,
  }) : this(
         kind: WaifuMsgKind.tool,
         text: output,
         toolName: name,
         toolOk: ok,
         toolPath: path,
         toolCallId: callId,
         toolArgs: args,
       );

  final int speaker;
  final WaifuMsgKind kind;
  final String text;
  final List<WaifuToolChip> chips;
  final String reasoning;
  final int? thinkingStartMs;
  final int thinkingMs;
  final String? imagePath;
  final String? toolName;
  final bool? toolOk;
  final String? toolPath;
  final String? toolCallId;
  final Map<String, dynamic>? toolArgs;

  final String? detail;

  bool get isUser => kind == WaifuMsgKind.user;

  bool get hidden => kind == WaifuMsgKind.recap;

  WaifuMessage copyWith({
    String? text,
    List<WaifuToolChip>? chips,
    String? reasoning,
    int? thinkingStartMs,
    int? thinkingMs,
    String? imagePath,
  }) {
    return WaifuMessage(
      speaker: speaker,
      kind: kind,
      text: text ?? this.text,
      chips: chips ?? this.chips,
      reasoning: reasoning ?? this.reasoning,
      thinkingStartMs: thinkingStartMs ?? this.thinkingStartMs,
      thinkingMs: thinkingMs ?? this.thinkingMs,
      imagePath: imagePath ?? this.imagePath,
      toolName: toolName,
      toolOk: toolOk,
      toolPath: toolPath,
      toolCallId: toolCallId,
      toolArgs: toolArgs,
      detail: detail,
    );
  }

  ChatMessage toChatMessage(String coworkerName) {
    final think = reasoning.trim();
    final raw = think.isEmpty ? text : '<think>$think</think>\n$text';
    final msg = ChatMessage(
      text: raw,
      characterId: isUser || speaker == 0 ? null : speaker.toString(),
      sender: isUser ? 'You' : coworkerName,
      isUser: isUser,
      metadata: imagePath == null
          ? null
          : {'is_user_image': true, 'image_path': imagePath},
    );
    msg.thinkingStartTime = thinkingStartMs;
    if (thinkingMs > 0) msg.thinkingDurationMs = thinkingMs;
    return msg;
  }
}

class WaifuQueuedFollowUp {
  const WaifuQueuedFollowUp({
    required this.text,
    this.imagePng,
    this.imagePath,
  });

  final String text;
  final Uint8List? imagePng;
  final String? imagePath;
}

class WaifuSession {
  WaifuSession({
    required this.folderRoot,
    required CharacterCard coworker,
    this.mode = WaifuMode.build,
    this.pathMode = WaifuPathMode.folderJail,
    this.title = '',
    this.langs,
    this.mcpOptIn = false,
    this.preserveThinking = false,
    this.toolsSupported = true,
    ChatThemeOverrides? themeOverrides,
    Set<String>? suggestedLangs,
    List<WaifuMessage>? transcript,
    WaifuTodos? todos,
  }) : _members = [coworker],
       suggestedLangs = suggestedLangs ?? <String>{},
       transcript = transcript ?? <WaifuMessage>[],
       themeOverrides = themeOverrides ?? ChatThemeOverrides(),
       todos = todos ?? WaifuTodos();

  final String folderRoot;

  // Append-only slots keep message and task references stable across library renames.
  final List<CharacterCard> _members;
  int _activeMember = 0;
  int get activeMember => _activeMember;
  int get memberCount => _members.length;
  CharacterCard member(int slot) =>
      slot >= 0 && slot < memberCount ? _members[slot] : _members.first;
  CharacterCard get coworker => member(activeMember);
  set coworker(CharacterCard card) => _members[activeMember] = card;
  void addMember(CharacterCard card) => _members.add(card);
  final _removed = <int>{};
  final _roles = <int, StudioRole>{};
  final _models = <int, String>{};
  List<int> get roster => [
    for (var i = 0; i < memberCount; i++)
      if (!_removed.contains(i)) i,
  ];
  StudioRole role(int slot) => _roles[slot] ?? StudioRole.general;
  String? model(int slot) => _models[slot];

  /// The teammate's decoded model choice. Legacy saves stored a bare local
  /// path; remote picks carry the [kRemotePrefix] marker.
  WaifuMemberModel modelChoice(int slot) =>
      WaifuMemberModel.decode(_models[slot]);

  /// Every member's stored model reference, for the seat's provider plan and
  /// its re-sit signature.
  Map<int, String> get teamModelRefs => Map.unmodifiable(_models);
  bool get teamLocked => running || queued.isNotEmpty;

  void configure(int slot, StudioRole role, String? path) {
    if (teamLocked || !roster.contains(slot)) return;
    _roles[slot] = role;
    if (path == null || path.isEmpty) {
      _models.remove(slot);
    } else {
      _models[slot] = path;
    }
  }

  int invite(CharacterCard card) {
    if (teamLocked) return activeMember;
    for (var i = 0; i < memberCount; i++) {
      if (waifuSameCard(member(i), card)) {
        _removed.remove(i);
        _members[i] = card;
        return i;
      }
    }
    addMember(card);
    return memberCount - 1;
  }

  bool removeMember(int slot, int successor) {
    if (teamLocked ||
        slot == successor ||
        !roster.contains(slot) ||
        !roster.contains(successor)) {
      return false;
    }
    for (final task in tasks) {
      if (task.owner == slot) moveTask(task, task.lane, owner: successor);
      if (task.reviewer == slot) task.reviewer = null;
    }
    _removed.add(slot);
    _models.remove(slot);
    if (activeMember == slot) _activeMember = successor;
    return true;
  }

  List<Map<String, Object>> get teamSettings => [
    for (var i = 0; i < memberCount; i++)
      {
        'role': role(i).name,
        if (_removed.contains(i)) 'removed': true,
        if (model(i) case final String path) 'model': path,
      },
  ];

  void restoreTeam(Object? rows) {
    if (rows is! List) return;
    for (var i = 0; i < rows.length && i < memberCount; i++) {
      final row = rows[i];
      if (row is! Map) continue;
      _roles[i] =
          StudioRole.values.where((r) => r.name == row['role']).firstOrNull ??
          StudioRole.general;
      if (row['removed'] == true && _removed.length < memberCount - 1) {
        _removed.add(i);
      } else if (row['model'] case final String path when path.isNotEmpty) {
        _models[i] = path;
      }
    }
    if (_removed.contains(activeMember)) _activeMember = roster.first;
  }

  void selectMember(int slot) {
    if (teamLocked || !roster.contains(slot)) return;
    _activeMember = slot;
  }

  final dynamics = WaifuDynamics();
  GroupDynamics feelingsOf(int slot) =>
      dynamics.read(_members, slot, slots: roster);
  GroupDynamics get feelings => feelingsOf(activeMember);

  String taskPrefix(WaifuTask task) => 'Task #${tasks.indexOf(task) + 1} — ';

  WaifuTask? taskFor(String text) {
    final match = RegExp(r'^Task #([1-9][0-9]*) — ').firstMatch(text);
    if (match == null) return reviewTaskFor(text);
    final number = int.tryParse(match.group(1)!);
    return number != null && number <= tasks.length ? tasks[number - 1] : null;
  }

  List<WaifuMessage> taskMessages(WaifuTaskTurn turn) {
    final end =
        turn.end < transcript.length &&
            transcript[turn.end].kind == WaifuMsgKind.banter
        ? turn.end + 1
        : turn.end;
    return transcript.sublist(turn.start, end);
  }

  List<WaifuPatch> latestPatches = const [];

  String reviewPrefix(WaifuTask task) =>
      'Review task #${tasks.indexOf(task) + 1} by ${member(task.owner).name} — ';

  String reviewDraft(WaifuTask task) {
    final owner = member(task.owner).name;
    final playful =
        interaction == WaifuInteraction.chatty &&
        dynamics.competes(activeMember, task.owner) &&
        feelings.feelings.any((f) => f.memberId == task.owner.toString());
    return '${reviewPrefix(task)}${task.title}\n'
        'Inspect the implementation and explain your findings to $owner directly, with evidence. Do not edit files.'
        '${playful ? " Include one playful line in your own voice challenging $owner about a real detail of the code." : ""}';
  }

  WaifuTask? reviewTaskFor(String text) {
    const prefix = 'Review task #';
    if (!text.startsWith(prefix)) return null;
    final number = int.tryParse(text.substring(prefix.length).split(' ').first);
    if (number == null || number < 1 || number > tasks.length) return null;
    final task = tasks[number - 1];
    return text.startsWith(reviewPrefix(task)) ? task : null;
  }

  void recordReview(
    WaifuTask task, {
    required int owner,
    required int reviewer,
    required Iterable<WaifuMessage> replies,
  }) {
    if (task.owner != owner ||
        task.lane != WaifuLane.review ||
        task.reviewCredited ||
        !_eligiblePair(reviewer, owner)) {
      return;
    }
    if (replies.any(
          (m) =>
              m.kind == WaifuMsgKind.stage ||
              (m.kind == WaifuMsgKind.tool && m.toolOk == false),
        ) ||
        !replies.any(
          (m) =>
              m.kind == WaifuMsgKind.assistant &&
              m.speaker == reviewer &&
              m.text.trim().isNotEmpty &&
              !m.text.trimLeft().startsWith('(Made a function call'),
        )) {
      return;
    }
    task.reviewer = reviewer;
  }

  void moveTask(WaifuTask task, WaifuLane lane, {int? owner}) {
    if (owner != null && owner != task.owner) {
      task.owner = owner;
      task.reviewer = null;
    }
    if (task.lane == lane) return;
    if (lane == WaifuLane.done && task.reviewer != null) {
      final reviewer = task.reviewer!;
      if (!task.reviewCredited && _eligiblePair(task.owner, reviewer)) {
        dynamics.creditReview(task.owner, reviewer, task.title);
        task.reviewCredited = true;
      }
    }
    task.reviewer = null;
    task.lane = lane;
  }

  bool _eligiblePair(int from, int to) =>
      roster.contains(from) &&
      feelingsOf(from).feelings.any((f) => f.memberId == to.toString());

  bool rememberAside(WaifuMessage message) {
    final peer = int.tryParse(message.detail ?? '');
    return message.kind == WaifuMsgKind.banter &&
        peer != null &&
        _eligiblePair(message.speaker, peer) &&
        dynamics.remember(message.speaker, peer, message.text, joke: true);
  }

  // Clearing the draft also clears the visible review target.
  int? get handoffFrom {
    final latest = transcript.lastOrNull;
    final task = latest != null && latest.isUser
        ? reviewTaskFor(latest.text)
        : null;
    if (task != null) return task.owner;
    for (final m in transcript.reversed) {
      if (m.kind == WaifuMsgKind.assistant && m.text.trim().isNotEmpty) {
        return m.speaker;
      }
    }
    return null;
  }

  bool autoLearn = false;
  final lessons = <WaifuLesson>[];
  final tasks = <WaifuTask>[];
  WaifuTask addTask(String title) {
    final task = WaifuTask(title.trim(), activeMember);
    tasks.add(task);
    return task;
  }

  WaifuMode mode;
  WaifuPathMode pathMode;
  String title;
  WaifuLangRuntime? langs;
  final Set<String> suggestedLangs;
  final List<WaifuMessage> transcript;
  final WaifuTodos todos;
  bool twilight = false;
  bool rain = true;
  double glassBlur = 20;
  double glassOpacity = .54;
  int receiptOwner = 0;
  WaifuWriteRecord? lastWrite;

  final List<WaifuWriteRecord> turnWrites = [];

  final List<String> turnVerifyPaths = [];
  bool running = false;
  String? modelStatus;

  final queued = <WaifuQueuedFollowUp>[];
  bool mcpOptIn;
  bool preserveThinking;
  WaifuInteraction interaction = WaifuInteraction.pair;

  String? openCodeSessionId;

  bool toolsSupported;
  ChatThemeOverrides themeOverrides;

  ChatGenerationSettings genSettings = ChatGenerationSettings();
  int contextBudget = 8192;
  bool showTokenCounts = false;
  int tokensUsed = 0;

  bool tokensFromApi = false;
  int compactPasses = 0;

  List<WaifuToolChip> get toolChips => [for (final m in transcript) ...m.chips];
}

enum WaifuLane {
  backlog('Backlog'),
  active('In progress'),
  review('Review'),
  done('Done');

  const WaifuLane(this.label);
  final String label;
}

class WaifuTask {
  WaifuTask(this.title, this.owner, {this.lane = WaifuLane.backlog});
  String title;
  int owner;
  WaifuLane lane;
  int? reviewer;
  bool reviewCredited = false;
  final turns = <WaifuTaskTurn>[];
}
