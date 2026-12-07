// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/card_mode.dart';
import 'package:front_porch_ai/ui/pages/repository/stoop_glass.dart';

Map<String, dynamic> cardWithMode(Object? block) => {
  'extensions': {'front_porch_card_mode': block},
};

void main() {
  group('stoopCardModeOf reads the Bot-card mode block', () {
    test('Bot and Scenario blocks map to their modes', () {
      expect(
        stoopCardModeOf(
          cardWithMode({
            'version': 1,
            'kind': 'bot',
            'behavior_instructions': 'x',
          }),
        ),
        CardMode.bot,
      );
      expect(
        stoopCardModeOf(
          cardWithMode({
            'version': 1,
            'kind': 'scenario',
            'facilitation_rules': 'x',
          }),
        ),
        CardMode.scenario,
      );
    });

    test('malformed or missing blocks read as an ordinary character', () {
      expect(stoopCardModeOf(null), isNull);
      expect(stoopCardModeOf({'name': 'Plain'}), isNull);
      expect(stoopCardModeOf({'extensions': 'nope'}), isNull);
      expect(stoopCardModeOf(cardWithMode(null)), isNull);
      expect(
        stoopCardModeOf(cardWithMode({'version': 2, 'kind': 'bot'})),
        isNull,
      );
      expect(
        stoopCardModeOf(cardWithMode({'version': 1, 'kind': 'gremlin'})),
        isNull,
      );
    });
  });

  testWidgets('the new badges render the decided wording', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: const [
              StoopBadge(StoopBadgeKind.assistant),
              StoopBadge(StoopBadgeKind.scenario),
            ],
          ),
        ),
      ),
    );
    expect(find.text('ASSISTANT'), findsOneWidget);
    expect(find.text('SCENARIO'), findsOneWidget);
  });
}
