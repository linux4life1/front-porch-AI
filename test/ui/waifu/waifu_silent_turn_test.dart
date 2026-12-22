// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/ui/chat_components/chat_components.dart';
import 'package:front_porch_ai/ui/waifu/waifu_tool_log.dart';
import 'package:front_porch_ai/ui/waifu/waifu_transcript.dart';

void main() {
  testWidgets(
    'a tool-only turn keeps its log without an empty speaker bubble',
    (t) async {
      final s = WaifuSession(
        folderRoot: 'project',
        coworker: CharacterCard(name: 'Clover'),
      );
      s.transcript.addAll(const [
        WaifuMessage.user('Check the import'),
        WaifuMessage.assistant(
          '  ',
          chips: [WaifuToolChip(name: 'read', detail: 'a.dart', ok: true)],
        ),
        WaifuMessage.stage('No reply'),
      ]);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WaifuTranscript(session: s, coworker: 'Clover'),
          ),
        ),
      );
      expect(
        t.widget<ChatMessageList>(find.byType(ChatMessageList)).messages,
        hasLength(1),
      );
      expect(find.byType(WaifuToolLog), findsOneWidget);
      expect(find.text('No reply'), findsOneWidget);
    },
  );
}
