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

import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:window_manager/window_manager.dart';

import 'package:front_porch_ai/services/chat/scene/scene_effects.dart';
import 'package:front_porch_ai/services/chat/scene/scene_effects_sim.dart';
import 'package:front_porch_ai/services/chat/scene/scene_tokens.dart';
import 'ambient_stage_game.dart';

class AmbientStage extends StatefulWidget {
  const AmbientStage({super.key, required this.tokens, this.animated = false, this.generating = false, this.onFlash});

  final SceneTokens tokens;

  final bool animated;

  final bool generating;

  final ValueChanged<SceneFlash>? onFlash;

  @override
  State<AmbientStage> createState() => _AmbientStageState();
}

class _AmbientStageState extends State<AmbientStage> with WidgetsBindingObserver, WindowListener {
  late final AmbientStageGame _game = AmbientStageGame(widget.tokens)..effectsFrozen = !widget.animated;
  bool _appVisible = true;
  StreamSubscription<SceneFlash>? _flashes;

  bool _windowFocused = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    windowManager.addListener(this);
    _flashes = _game.flashes.listen((flash) => widget.onFlash?.call(flash));
    _applyPause();
    _readWindowFocus();
  }

  Future<void> _readWindowFocus() async {
    try {
      final focused = await windowManager.isFocused();
      if (!mounted) return;
      _windowFocused = focused;
      _applyPause();
    } on MissingPluginException {
      /* no-op */
    } catch (e, st) {
      debugPrint('AmbientStage: could not read window focus: $e\n$st');
    }
  }

  @override
  void dispose() {
    final flashes = _flashes;
    if (flashes != null) unawaited(flashes.cancel());
    WidgetsBinding.instance.removeObserver(this);
    windowManager.removeListener(this);
    super.dispose();
  }

  @override
  void didUpdateWidget(AmbientStage old) {
    super.didUpdateWidget(old);
    _game.effectsFrozen = !widget.animated;
    _game.tokens = widget.tokens;
    _applyPause();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appVisible = state == AppLifecycleState.resumed;
    _applyPause();
  }

  @override
  void onWindowBlur() {
    _windowFocused = false;
    _applyPause();
  }

  @override
  void onWindowFocus() {
    _windowFocused = true;
    _applyPause();
  }

  @override
  void onWindowMinimize() {
    _appVisible = false;
    _applyPause();
  }

  @override
  void onWindowRestore() {
    _appVisible = true;
    _applyPause();
  }

  bool get shouldRun => widget.animated && _appVisible && _windowFocused && !_pausedForReply;

  bool get _pausedForReply => widget.generating && widget.tokens.pauseWhileGenerating && widget.tokens.level == SceneLevel.effects;

  void _applyPause() {
    if (shouldRun) {
      if (_game.paused) _game.resumeEngine();
    } else if (!_game.paused) {
      _game.pauseEngine();
      if (!widget.animated) _game.repaintOnce();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeFocus(child: GameWidget(game: _game, autofocus: false));
  }
}
