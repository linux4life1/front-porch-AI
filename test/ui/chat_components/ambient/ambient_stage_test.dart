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

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/chat/scene/scene_effects.dart';
import 'package:front_porch_ai/services/chat/scene/scene_tokens.dart';
import 'package:front_porch_ai/services/chat/weather_engine.dart';
import 'package:front_porch_ai/ui/chat_components/ambient/ambient_stage.dart';
import 'package:front_porch_ai/ui/chat_components/ambient/ambient_stage_game.dart';
import 'package:front_porch_ai/ui/chat_components/ambient/scene_sky_layer.dart';

SceneTokens _scene(WeatherCondition c) =>
    SceneSim.resolve(daypart: 'evening', condition: c, temp: TempBand.cool, dark: true);

Widget _app(SceneTokens tokens, {bool animated = false}) => MaterialApp(
  home: Scaffold(
    body: Stack(
      children: [
        Positioned.fill(
          child: AmbientStage(tokens: tokens, animated: animated),
        ),
        const TextField(key: ValueKey('composer'), autofocus: true),
      ],
    ),
  ),
);

class _TickCounter extends Component {
  int ticks = 0;

  @override
  void update(double dt) => ticks++;
}

Future<AmbientStageGame> _pump(WidgetTester tester, SceneTokens tokens, {bool animated = false}) async {
  await tester.pumpWidget(_app(tokens, animated: animated));
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pump(const Duration(milliseconds: 50));
  final widget = tester.widget<GameWidget<AmbientStageGame>>(find.byType(GameWidget<AmbientStageGame>));
  return widget.game!;
}

void main() {
  testWidgets('mounts the stage with the scene and leaves focus alone', (tester) async {
    final game = await _pump(tester, _scene(WeatherCondition.rain));
    expect(game.tokens.condition, 'rain');
    final tint = game.children.whereType<SceneTintComponent>().single;
    expect(tint.tokens, game.tokens);
    final stage = find.byType(GameWidget<AmbientStageGame>);
    expect(tester.widget<GameWidget<AmbientStageGame>>(stage).autofocus, false);
    final editable = tester.widget<EditableText>(find.byType(EditableText));
    expect(editable.focusNode.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final focused = FocusManager.instance.primaryFocus?.context;
    expect(focused, isNotNull);
    expect(find.descendant(of: stage, matching: find.byElementPredicate((e) => e == focused)), findsNothing);
    expect(editable.focusNode.hasFocus, isTrue);
  });

  testWidgets('new tokens reach the tint without a new game', (tester) async {
    final game = await _pump(tester, _scene(WeatherCondition.rain));
    await tester.pumpWidget(_app(_scene(WeatherCondition.snow)));
    await tester.pump(const Duration(milliseconds: 50));
    final again = tester.widget<GameWidget<AmbientStageGame>>(find.byType(GameWidget<AmbientStageGame>)).game!;
    expect(identical(again, game), isTrue);
    expect(game.tokens.condition, 'snow');
    expect(game.children.whereType<SceneTintComponent>().single.tokens.condition, 'snow');
  });

  testWidgets('a static stage paints on change and never runs the loop', (tester) async {
    final game = await _pump(tester, _scene(WeatherCondition.rain));
    expect(game.paused, isTrue);
    final tint = game.children.whereType<SceneTintComponent>().single;
    expect(tint.isMounted, isTrue);
    expect(tint.tokens.condition, 'rain');

    final counter = _TickCounter();
    await game.add(counter);
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(counter.isMounted, isFalse);
    expect(tester.binding.hasScheduledFrame, isFalse);

    await tester.pumpWidget(_app(_scene(WeatherCondition.snow)));
    expect(counter.ticks, 1);
    expect(tint.tokens.condition, 'snow');
    expect(game.paused, isTrue);
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(counter.ticks, 1);
    game.tokens = _scene(WeatherCondition.fog);
    expect(game.renderBox.debugNeedsPaint, isTrue);
    expect(counter.ticks, 2);
    await tester.pump();
    expect(game.renderBox.debugNeedsPaint, isFalse);
    game.tokens = _scene(WeatherCondition.fog);
    expect(game.renderBox.debugNeedsPaint, isFalse);
    expect(counter.ticks, 2);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(game.paused, isTrue);
    expect(counter.ticks, 2);
  });

  testWidgets('an animated stage ticks only while the app is visible', (tester) async {
    final game = await _pump(tester, _scene(WeatherCondition.storm), animated: true);
    expect(game.paused, isFalse);
    final counter = _TickCounter();
    await game.add(counter);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    expect(counter.ticks, greaterThan(0), reason: 'resumed: ticking');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(game.paused, isTrue, reason: 'inactive is not looking');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    expect(game.paused, isTrue);
    final hidden = counter.ticks;
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    expect(counter.ticks, hidden, reason: 'hidden: no ticks');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(game.paused, isTrue, reason: 'inactive is not yet looking');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    expect(game.paused, isFalse);
    expect(counter.ticks, greaterThan(hidden), reason: 'resumed: ticking');
  });

  testWidgets('the first frame the stage paints is already tinted', (tester) async {
    AmbientStageGame? game;
    bool? tintAtFirstPaint;
    bool? paintedThatFrame;
    tester.binding.addPersistentFrameCallback((_) {
      if (tintAtFirstPaint != null) return;
      final found = find.byType(GameWidget<AmbientStageGame>).evaluate();
      if (found.isEmpty) return;
      game ??= (found.single.widget as GameWidget<AmbientStageGame>).game;
      final g = game!;
      if (!g.isAttached) return;
      paintedThatFrame = !g.renderBox.debugNeedsPaint;
      tintAtFirstPaint = g.children.whereType<SceneTintComponent>().any((c) => c.isMounted);
    });
    for (final animated in [false, true]) {
      game = null;
      tintAtFirstPaint = null;
      paintedThatFrame = null;
      await tester.pumpWidget(_app(_scene(WeatherCondition.rain), animated: animated));
      for (var i = 0; i < 5 && tintAtFirstPaint == null; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(paintedThatFrame, isTrue, reason: 'animated: $animated');
      expect(tintAtFirstPaint, isTrue, reason: 'animated: $animated');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the tint is recorded once per scene and size, not per frame', (tester) async {
    final game = await _pump(tester, _scene(WeatherCondition.fog), animated: true);
    expect(game.paused, isFalse);
    final tint = game.children.whereType<SceneTintComponent>().single;
    await tester.pump(const Duration(milliseconds: 16));
    final recorded = tint.debugRebuilds;
    expect(recorded, greaterThan(0));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tint.debugRebuilds, recorded);
    await tester.pumpWidget(_app(_scene(WeatherCondition.rain), animated: true));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tint.debugRebuilds, recorded + 1);
    tester.view.physicalSize = const Size(1000, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tint.debugRebuilds, recorded + 2);
  });

  testWidgets('leaving the chat frees the tint\'s recording', (tester) async {
    final game = await _pump(tester, _scene(WeatherCondition.fog));
    final tint = game.children.whereType<SceneTintComponent>().single;
    expect(tint.debugHasPicture, isTrue);
    await tester.pumpWidget(const SizedBox());
    expect(tint.isRemoved, isTrue);
    expect(tint.debugHasPicture, isFalse);
  });

  testWidgets('the sky mounts over the tint and the discs over the sky', (tester) async {
    final game = await _pump(tester, _scene(WeatherCondition.rain));
    final tint = game.children.whereType<SceneTintComponent>().single;
    final sky = game.children.whereType<SceneSkyLayer>().single;
    final discs = game.children.whereType<SceneDiscLayer>().single;
    expect(tint.priority, lessThan(sky.priority));
    expect(sky.priority, lessThan(discs.priority));
    expect(game.tokens.sky?.minute, 1110);
    expect(game.sky.shown, 1110);
  });

  testWidgets('a new minute sweeps the sky on an animated stage and snaps '
      'on a still one', (tester) async {
    SceneTokens at(int minute) => SceneSim.resolve(
      daypart: 'evening',
      condition: WeatherCondition.clear,
      temp: TempBand.cool,
      dark: true,
      level: SceneLevel.effects,
      minute: minute,
    );
    final game = await _pump(tester, at(1110), animated: true);
    expect(game.sky.shown, 1110);
    expect(game.paused, isFalse);

    await tester.pumpWidget(_app(at(360), animated: true));
    await tester.pump(const Duration(milliseconds: 50));
    expect(game.sky.sweeping, isTrue);
    expect(game.sky.target, 360);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(game.sky.sweeping, isFalse);
    expect(game.sky.shown, 360);

    await tester.pumpWidget(_app(at(900), animated: false));
    await tester.pump(const Duration(milliseconds: 50));
    expect(game.sky.sweeping, isFalse);
    expect(game.sky.shown, 900);
  });
}
