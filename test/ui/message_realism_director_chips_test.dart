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

// Director Mode holds bond and trust, so a reply's mood/Lust chips must never
// grow a "Bond unchanged" or "Trust unchanged" chip just because mood lit up.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat_service.dart';
import 'package:front_porch_ai/ui/chat_components/bubbles/message_bubble.realism.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';

class _FakeChat implements ChatService {
  _FakeChat({required this.observerMode});

  @override
  final bool observerMode;

  @override
  List<ChatMessage> get messages => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _host({required bool directorMode}) => MaterialApp(
  theme: AppTheme.build(brightness: Brightness.dark),
  home: Scaffold(
    body: MessageRealismIndicator(
      metadata: const {
        'emotion_label': 'wistful',
        'emotion_cause': 'the quiet room',
        'arousal_delta': 20,
        'arousal_reason': 'The touch lingered.',
        'bond_delta': 0,
        'trust_delta': 0,
      },
      message: ChatMessage(
        text: 'She looks away.',
        sender: 'Ayla',
        isUser: false,
      ),
      index: 0,
      chatService: _FakeChat(observerMode: directorMode),
      onReprocess: () {},
    ),
  ),
);

void main() {
  testWidgets(
    'Director Mode hides Bond and Trust chips but keeps Mood and Lust',
    (tester) async {
      await tester.pumpWidget(_host(directorMode: true));

      expect(find.text('Mood: wistful'), findsOneWidget);
      expect(find.text('Lust: +20'), findsOneWidget);
      expect(find.text('Bond unchanged'), findsNothing);
      expect(find.text('Trust unchanged'), findsNothing);
    },
  );

  testWidgets(
    'outside Director Mode the same metadata still shows Bond and Trust',
    (tester) async {
      await tester.pumpWidget(_host(directorMode: false));

      expect(find.text('Mood: wistful'), findsOneWidget);
      expect(find.text('Lust: +20'), findsOneWidget);
      expect(find.text('Bond unchanged'), findsOneWidget);
      expect(find.text('Trust unchanged'), findsOneWidget);
    },
  );
}
