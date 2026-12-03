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

import 'dart:async';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/material.dart' show Colors;

import 'package:front_porch_ai/services/chat/scene/scene_effects.dart';
import 'package:front_porch_ai/services/chat/scene/scene_effects_sim.dart';
import 'package:front_porch_ai/services/chat/scene/scene_sky.dart';
import 'package:front_porch_ai/services/chat/scene/scene_tokens.dart';
import 'package:front_porch_ai/ui/theme/scene_palette.dart';
import 'scene_precipitation.dart';
import 'scene_sky_layer.dart';
import 'scene_sky_layers.dart';

class AmbientStageGame extends FlameGame {
  AmbientStageGame(SceneTokens tokens) : _tokens = tokens, sky = SceneSkyMotion(tokens.sky?.minute ?? 0) {
    pauseWhenBackgrounded = false;
  }

  SceneTokens _tokens;
  SceneTintComponent? _tint;

  final SceneSkyMotion sky;
  SceneEffectsSim? _effects;
  List<Component> _effectLayers = const [];
  final StreamController<SceneFlash> _flashes = StreamController<SceneFlash>.broadcast();

  bool effectsFrozen = false;

  SceneTokens get tokens => _tokens;

  SceneEffectsSim? get effects => _effects;

  Stream<SceneFlash> get flashes => _flashes.stream;

  set tokens(SceneTokens value) {
    if (value == _tokens) return;
    _tokens = value;
    _tint?.tokens = value;
    final minute = value.sky?.minute;
    if (minute != null) {
      sky.retarget(minute, sweep: !effectsFrozen && value.level == SceneLevel.effects);
    }
    _syncEffects();
    repaintOnce();
  }

  void repaintOnce() {
    if (paused) stepEngine(stepTime: 0);
  }

  @override
  void onAttach() {
    super.onAttach();
    update(0);
  }

  @override
  Color backgroundColor() => Colors.transparent;

  @override
  FutureOr<void> onLoad() {
    final tint = SceneTintComponent(_tokens);
    _tint = tint;
    add(tint);
    add(SceneSkyLayer());
    add(SceneDiscLayer());
    _syncEffects();
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _syncEffects();
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (effectsFrozen) return;
    _effects?.advance(dt);
    sky.advance(dt);
  }

  @override
  void onRemove() {
    removeAll(children);
    processLifecycleEvents();
    _tint = null;
    _effects = null;
    _effectLayers = const [];
    unawaited(_flashes.close());
    super.onRemove();
  }

  void _syncEffects() {
    final w = size.x;
    final h = size.y;
    if (!_tokens.hasEffects || w <= 0 || h <= 0) {
      _effects = null;
      if (_effectLayers.isNotEmpty) {
        removeAll(_effectLayers);
        _effectLayers = const [];
      }
      return;
    }
    final current = _effects;
    if (current == null ||
        current.seed != _tokens.seed ||
        current.spec != _tokens.effects ||
        current.width != w ||
        current.height != h) {
      _effects = SceneEffectsSim(spec: _tokens.effects, seed: _tokens.seed, width: w, height: h, onFlash: _flashes.add);
    }
    if (_effectLayers.isEmpty) {
      _effectLayers = [SceneCloudLayer(), SceneFogLayer(), ScenePrecipitation(), SceneLightningFlash()];
      addAll(_effectLayers);
    }
  }
}

class SceneTintComponent extends PositionComponent with HasGameReference<AmbientStageGame> {
  SceneTintComponent(SceneTokens tokens) : _tokens = tokens, super(priority: -1);

  SceneTokens _tokens;
  Picture? _picture;
  Size _pictureSize = Size.zero;

  @visibleForTesting
  int debugRebuilds = 0;

  @visibleForTesting
  bool get debugHasPicture => _picture != null;

  SceneTokens get tokens => _tokens;

  set tokens(SceneTokens value) {
    if (value == _tokens) return;
    _tokens = value;
    _dropPicture();
  }

  @override
  void render(Canvas canvas) {
    final w = game.size.x;
    final h = game.size.y;
    var picture = _picture;
    if (picture == null || w != _pictureSize.width || h != _pictureSize.height) {
      _dropPicture();
      _pictureSize = Size(w, h);
      picture = _record(_pictureSize);
      _picture = picture;
    }
    canvas.drawPicture(picture);
  }

  @override
  void onRemove() {
    _dropPicture();
    super.onRemove();
  }

  void _dropPicture() {
    _picture?.dispose();
    _picture = null;
  }

  Picture _record(Size size) {
    debugRebuilds++;
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final rect = Offset.zero & size;
    final paint = Paint();
    for (final layer in _tokens.layers) {
      paint.color = layer.paint;
      canvas.drawRect(rect, paint);
    }
    if (_tokens.haze > 0) {
      final centre = size.center(Offset.zero);
      final haze = Paint()
        ..shader = Gradient.radial(
          centre,
          centre.distance,
          [kSceneHaze.withValues(alpha: _tokens.hazeCentreAlpha), kSceneHaze.withValues(alpha: _tokens.hazeEdgeAlpha)],
          const [0.15, 1.0],
        );
      canvas.drawRect(rect, haze);
    }
    return recorder.endRecording();
  }
}
