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

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/ui/chat_components/chat_components.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';
import 'package:front_porch_ai/ui/waifu/waifu_coworker_face.dart';
import 'package:front_porch_ai/ui/waifu/waifu_stage_lines.dart';
import 'package:front_porch_ai/ui/waifu/waifu_tool_log.dart';

class WaifuTranscript extends StatelessWidget {
  const WaifuTranscript({super.key, required this.session, required this.coworker, this.onTour, this.rememberAside, this.messages});
  final VoidCallback? onTour;
  final bool Function(WaifuMessage)? rememberAside;
  final List<WaifuMessage>? messages;

  final WaifuSession session;
  final String coworker;

  @override
  Widget build(BuildContext context) {
    final transcript = messages ?? session.transcript;
    if (transcript.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                waifuEmptyPrompt(session.pathMode, coworker),
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary(context)),
              ),
              if (onTour != null) TextButton.icon(icon: const Icon(Icons.explore_outlined), onPressed: onTour, label: const Text('Take the tour')),
            ],
          ),
        ),
      );
    }
    final visible = <WaifuMessage>[];
    final before = <WaifuMessage>[];
    final after = <List<WaifuMessage>>[];
    final tools = <List<WaifuToolChip>>[];
    final leadingTools = <WaifuToolChip>[];
    for (final m in transcript) {
      // Tool calls create a streaming assistant placeholder before any speech.
      if (m.kind == WaifuMsgKind.assistant && m.text.trim().isEmpty && m.imagePath == null) {
        (tools.isEmpty ? leadingTools : tools.last).addAll(m.chips);
        continue;
      }
      if (m.kind == WaifuMsgKind.user || m.kind == WaifuMsgKind.assistant || m.kind == WaifuMsgKind.banter) {
        visible.add(m);
        tools.add([...m.chips]);
        after.add([]);
      } else if (m.kind == WaifuMsgKind.stage) {
        (after.isEmpty ? before : after.last).add(m);
      }
    }
    if (visible.isEmpty) {
      return ListView(
        children: [
          if (leadingTools.isNotEmpty) WaifuToolLog(chips: leadingTools),
          WaifuStageLines(lines: before),
        ],
      );
    }
    final chats = [for (final m in visible) m.toChatMessage(session.member(m.speaker).name)];
    var follow = true;
    try {
      follow = Provider.of<StorageService>(context).uiSettings.followStreamingReplies;
    } on ProviderNotFoundException {
      /* no-op */
    }
    return ChatMessageList(
      messages: chats,
      replyStreaming: messages == null && session.running,
      followStreamingReplies: follow,
      resolveSpeaker: (msg) {
        if (msg.isUser) return (null, null);
        final slot = int.tryParse(msg.characterId ?? '') ?? 0;
        return (waifuCoworkerFace(context, session.member(slot)), slot == 0 ? null : groupCharacterColor(slot - 1));
      },
      characterFor: (msg) => session.member(int.tryParse(msg.characterId ?? '') ?? 0),
      themeOverrides: session.themeOverrides,
      aboveBubble: (msg, index) => index == 0 && (before.isNotEmpty || leadingTools.isNotEmpty)
          ? Column(
              children: [
                if (leadingTools.isNotEmpty) WaifuToolLog(chips: leadingTools),
                if (before.isNotEmpty) WaifuStageLines(lines: before),
              ],
            )
          : index >= 0 && index < visible.length && visible[index].kind == WaifuMsgKind.banter
          ? Center(child: Text('Teammate aside', style: Theme.of(context).textTheme.labelSmall))
          : null,
      belowBubble: (msg, index) {
        if (index < 0 || index >= visible.length) return null;
        final entry = visible[index];
        if (entry.kind == WaifuMsgKind.banter && entry.detail != null && rememberAside != null) {
          return Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.bookmark_add_outlined, size: 15),
              label: const Text('Remember this line'),
              onPressed: session.running || session.queued.isNotEmpty
                  ? null
                  : () {
                      final saved = rememberAside!(entry);
                      ScaffoldMessenger.maybeOf(context)
                          ?.showSnackBar(SnackBar(content: Text(saved ? 'Saved as a running joke.' : 'This line is already saved or unavailable.')));
                    },
            ),
          );
        }
        final chips = tools[index];
        final stage = after[index];
        if (chips.isEmpty && stage.isEmpty) return null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (chips.isNotEmpty) WaifuToolLog(chips: chips),
            if (stage.isNotEmpty) WaifuStageLines(lines: stage),
          ],
        );
      },
    );
  }
}
