// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/database/database.dart' show GrowthRingData;
import 'package:front_porch_ai/services/chat/growth_boons_bogies.dart';
import 'package:front_porch_ai/ui/chat_components/sidebar/journal_memory/growth_panel.bb.dart';

import '../golden/support/golden_app.dart';
import '../helpers/reprocess_needs_harness.dart';

GrowthRingData _ring(bool bogey) => GrowthRingData(
  id: bogey ? 'flaw' : 'skill',
  sessionId: 'session',
  characterId: 'owner',
  content: bogey
      ? 'Deflects praise with a joke.'
      : 'Remembers small kindnesses.',
  category: bogey ? 'bogey' : 'skill',
  metadata: bogey ? BoonsBogies.bogeyMetadata() : BoonsBogies.boonMetadata(),
  sourceMessageIds: '[2,4,6,10,18]',
  strength: 0.3,
  pinned: false,
  retired: false,
  createdAt: DateTime(2026),
  lastReinforcedAt: DateTime(2026),
  updatedAt: DateTime(2026),
  advanceCount: 0,
  bogeyPressure: 0,
  bogeyCooldown: 0,
  bogeyDelivered: false,
  masterDeclined: false,
);

Future<List<int>> _exerciseLinks(WidgetTester tester, bool bogey) async {
  final h = ReprocessHarness();
  addTearDown(h.dispose);
  await tester.runAsync(h.boot);
  final ring = _ring(bogey);
  final jumps = <int>[];
  await pumpGolden(
    tester,
    SizedBox(
      width: 240,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          BoonBogeyCard(
            ring: ring,
            chatService: h.chat,
            characterId: ring.characterId,
            onJumpToMessage: jumps.add,
          ),
        ],
      ),
    ),
    brightness: Brightness.dark,
    surface: const Size(1440, 900),
  );
  expect(find.text('#11'), findsNothing);
  await tester.tap(find.text('+2'));
  await tester.pumpAndSettle();
  expect(jumps, isEmpty);
  for (final number in [3, 5, 7, 11, 19]) {
    await tester.tap(find.text('#$number'));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.text('Show less'));
  await tester.pumpAndSettle();
  expect(find.text('#19'), findsNothing);
  return jumps;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupReprocessPathProviderMock();

  testWidgets('Boon overflow reveals every message link', (tester) async {
    final jumps = await _exerciseLinks(tester, false);
    expect(jumps, [2, 4, 6, 10, 18]);
    expect(find.text('+2'), findsOneWidget);
  });

  testWidgets('Bogey overflow reveals every message link', (tester) async {
    final jumps = await _exerciseLinks(tester, true);
    expect(jumps, [2, 4, 6, 10, 18]);
    expect(find.text('+2'), findsOneWidget);
  });
}
