// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/ui/widgets/realism_form_section/realism_form_section.dart';

// A DropdownButton asserts at build when its value matches no item. The
// realism cards read values parsed from card files that older builds or
// external tools wrote (one shipped library card carries time_of_day: "day"),
// so an out-of-list value must render blank instead of taking the screen down.

Widget _host(Widget card) => MaterialApp(
  home: Scaffold(
    body: Center(child: SizedBox(width: 520, child: card)),
  ),
);

RealismTimeDayCard _timeCard(String timeOfDay) => RealismTimeDayCard(
  timeOfDay: timeOfDay, onTimeOfDayChanged: (_) {}, dayCount: 1, onDayCountChanged: (_) {}, labelStyle: const TextStyle(),
);

RealismEmotionCard _emotionCard(String intensity) => RealismEmotionCard(
  emotion: 'proud', onEmotionChanged: (_) {}, emotionIntensity: intensity, onEmotionIntensityChanged: (_) {}, labelStyle: const TextStyle(),
);

DropdownButton<String> _dropdown(WidgetTester tester) =>
    tester.widget<DropdownButton<String>>(find.byType(DropdownButton<String>));

void main() {
  testWidgets('time card renders blank for a stored time outside the options', (
    tester,
  ) async {
    await tester.pumpWidget(_host(_timeCard('day')));
    expect(tester.takeException(), isNull);
    final dropdown = _dropdown(tester);
    expect(dropdown.value, isNull);
    expect(dropdown.items, hasLength(6));
  });

  testWidgets('time card keeps a valid stored time selected', (tester) async {
    await tester.pumpWidget(_host(_timeCard('night')));
    expect(tester.takeException(), isNull);
    expect(_dropdown(tester).value, 'night');
  });

  testWidgets(
    'emotion card renders blank for a stored intensity outside the options', (tester) async {
      await tester.pumpWidget(_host(_emotionCard('extreme')));
      expect(tester.takeException(), isNull);
      final dropdown = _dropdown(tester);
      expect(dropdown.value, isNull);
      expect(dropdown.items, hasLength(3));
    },
  );

  testWidgets('emotion card keeps a valid stored intensity selected', (
    tester,
  ) async {
    await tester.pumpWidget(_host(_emotionCard('strong')));
    expect(tester.takeException(), isNull);
    expect(_dropdown(tester).value, 'strong');
  });
}
