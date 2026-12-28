// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/card_mode.dart';
import 'package:front_porch_ai/providers/auth_state.dart';
import 'package:front_porch_ai/services/backporch/backporch.dart';
import 'package:front_porch_ai/ui/pages/repository/stoop_card_tile.dart';
import 'package:front_porch_ai/ui/pages/repository/stoop_glass.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';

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

  group('the server cardMode field maps defensively', () {
    test('bot and scenario map to badge kinds; anything else does not', () {
      expect(stoopModeBadgeKind('bot'), StoopBadgeKind.assistant);
      expect(stoopModeBadgeKind('scenario'), StoopBadgeKind.scenario);
      expect(stoopModeBadgeKind(null), isNull);
      expect(stoopModeBadgeKind('assistant'), isNull);
      expect(stoopModeBadgeKind('gremlin'), isNull);
    });

    test('list and detail rows parse the field; absent stays null', () {
      expect(
        StoopCard.fromJson({
          'id': 'c1',
          'name': 'M',
          'cardMode': 'bot',
        }).cardMode,
        'bot',
      );
      expect(StoopCard.fromJson({'id': 'c1'}).cardMode, isNull);
      expect(
        StoopCardDetail.fromJson({'id': 'c1', 'cardMode': 'scenario'}).cardMode,
        'scenario',
      );
      expect(StoopCardDetail.fromJson({'id': 'c1'}).cardMode, isNull);
    });
  });

  testWidgets('a browse tile badges the server cardMode field', (tester) async {
    // Finish loading the tile's bundled title font before mounting any text.
    // Flutter 3.50 schedules a relayout when a font finishes loading.
    await tester.runAsync(() async {
      GoogleFonts.fraunces(fontWeight: FontWeight.w600);
      await GoogleFonts.pendingFonts();
    });
    final card = StoopCard.fromJson({
      'id': 'c1',
      'name': 'Marlowe',
      'type': 'SOLO',
      'nsfw': false,
      'score': 0,
      'downloadCount': 0,
      'modPick': false,
      'creator': null,
      'primaryAssetId': null,
      'cardMode': 'bot',
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(brightness: Brightness.dark),
        home: Scaffold(
          body: Center(
            child: ChangeNotifierProvider<AuthState>.value(
              value: AuthState(),
              // Grid-cell sized, like the browse grid gives it.
              child: SizedBox(
                width: 260,
                height: 500,
                child: StoopCardTile(card: card, onTap: () {}),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('ASSISTANT'), findsOneWidget);
    // Exactly one mode pill: no stray badge leaked onto this ordinary-only card.
    expect(find.byType(StoopBadge), findsNWidgets(1));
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
