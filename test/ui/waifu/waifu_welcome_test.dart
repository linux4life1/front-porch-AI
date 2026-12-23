// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:front_porch_ai/ui/waifu/waifu_session_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/ui/waifu/waifu_home_view.dart';

class _CountStops extends WaifuHarness {
  _CountStops({required super.session});
  int stops = 0;
  @override
  void abort() {
    stops++;
    super.abort();
  }
}

void main() {
  test('leaving a project stops active work only', () {
    for (final running in [false, true]) {
      final s = WaifuSession(
        folderRoot: '/orchard',
        coworker: CharacterCard(name: 'Clover'),
      )..running = running;
      final h = _CountStops(session: s);
      WaifuSessionController(session: s, releaseTools: () async {})
        ..attach(h)
        ..dispose();
      expect(h.onChanged, isNull);
      expect(h.stops, running ? 1 : 0);
    }
  });
  testWidgets('welcome offers a new project and resumes the latest team', (
    t,
  ) async {
    var started = false, resumed = false;
    final s = WaifuSession(
      folderRoot: '/orchard',
      title: 'Orchard',
      coworker: CharacterCard(name: 'Clover'),
    );
    s.addMember(CharacterCard(name: 'Luna'));
    s.addTask('Check dates');
    Future<void> show(WaifuSession? session) async {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WaifuHomeView(
              lastSession: session,
              onSitDown: () => started = true,
              onResume: () => resumed = true,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
    }

    await show(null);
    await t.tap(find.byKey(const Key('waifu-sit-down')));
    expect(started, true);
    await show(s);
    expect(find.text('2 members · 1 open task'), findsOneWidget);
    await t.tap(find.byKey(const Key('waifu-resume')));
    expect(resumed, true);
  });
}
