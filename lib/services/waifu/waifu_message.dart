// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/models/models.dart';

import 'dart:typed_data';

class WaifuToolChip {
  const WaifuToolChip({required this.name, required this.detail, required this.ok, this.pending = false, this.callId = ''});

  final String name;
  final String detail;
  final bool ok;
  final bool pending;
  final String callId;
}

class WaifuWriteRecord {
  const WaifuWriteRecord({required this.relativePath, required this.before, required this.after});

  final String relativePath;
  final String before;
  final String after;
}

enum WaifuMsgKind { user, assistant, tool, recap, stage, banter }

WaifuMsgKind waifuMsgKindFromStored({String? kindName, required bool isUser, required bool hidden}) {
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
  }) : kind = kind ?? (hidden ? WaifuMsgKind.recap : (isUser ? WaifuMsgKind.user : WaifuMsgKind.assistant));

  const WaifuMessage.user(String text, {String? imagePath}) : this(kind: WaifuMsgKind.user, text: text, imagePath: imagePath);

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

  const WaifuMessage.recap(String text) : this(kind: WaifuMsgKind.recap, text: text);

  const WaifuMessage.stage(String line, {String? detail}) : this(kind: WaifuMsgKind.stage, text: line, detail: detail);

  const WaifuMessage.tool({required String name, required String output, required bool ok, String? path, String? callId, Map<String, dynamic>? args})
    : this(kind: WaifuMsgKind.tool, text: output, toolName: name, toolOk: ok, toolPath: path, toolCallId: callId, toolArgs: args);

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

  WaifuMessage copyWith({String? text, List<WaifuToolChip>? chips, String? reasoning, int? thinkingStartMs, int? thinkingMs, String? imagePath}) {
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
      metadata: imagePath == null ? null : {'is_user_image': true, 'image_path': imagePath},
    );
    msg.thinkingStartTime = thinkingStartMs;
    if (thinkingMs > 0) msg.thinkingDurationMs = thinkingMs;
    return msg;
  }
}

class WaifuQueuedFollowUp {
  const WaifuQueuedFollowUp({required this.text, this.imagePng, this.imagePath});

  final String text;
  final Uint8List? imagePng;
  final String? imagePath;
}
