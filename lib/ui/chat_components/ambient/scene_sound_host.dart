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

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import 'package:front_porch_ai/services/chat/scene/scene_effects_sim.dart';
import 'package:front_porch_ai/services/chat/scene/scene_sound_output.dart';
import 'package:front_porch_ai/services/chat/scene/scene_sound_service.dart';
import 'package:front_porch_ai/services/chat/scene/scene_tokens.dart';
import 'package:front_porch_ai/services/tts_service.dart';

class SceneSoundHost extends StatefulWidget {
  const SceneSoundHost({
    super.key,
    required this.tokens,
    required this.enabled,
    required this.volume,
    required this.builder,
    this.output,
    this.overlayOutput,
    this.rootPath,
  });

  final SceneTokens tokens;

  final bool enabled;

  final double volume;

  final Widget Function(BuildContext context, ValueChanged<SceneFlash> onFlash) builder;

  final SceneSoundOutput Function()? output;

  final SceneSoundOutput Function()? overlayOutput;

  final String? rootPath;

  @override
  State<SceneSoundHost> createState() => _SceneSoundHostState();
}

class _SceneSoundHostState extends State<SceneSoundHost> with WidgetsBindingObserver, WindowListener {
  late final SceneSoundService _sound = SceneSoundService(
    output: widget.output ?? AudioplayersSceneSoundOutput.new,
    overlayOutput: widget.overlayOutput ?? AudioplayersSceneSoundOutput.new,
    audioRootPath: widget.rootPath,
  );

  TtsService? _tts;
  bool _appShown = true;
  bool _minimised = false;
  bool _focused = true;
  bool _inRail = false;
  Timer? _frameWatch;

  static const double _kRailEdge = 400;
  static const Duration _kFramePoll = Duration(seconds: 1);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    windowManager.addListener(this);
    _frameWatch = Timer.periodic(_kFramePoll, (_) => _checkFrame());
    _checkFrame();
    unawaited(_syncFocus());
    _sync();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    TtsService? tts;
    try {
      tts = Provider.of<TtsService>(context, listen: false);
    } on ProviderNotFoundException {
      /* no-op */
    }
    if (identical(tts, _tts)) return;
    _tts?.removeListener(_onVoice);
    _tts = tts?..addListener(_onVoice);
    _onVoice();
  }

  @override
  void didUpdateWidget(SceneSoundHost old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _frameWatch?.cancel();
    _tts?.removeListener(_onVoice);
    WidgetsBinding.instance.removeObserver(this);
    windowManager.removeListener(this);
    unawaited(_sound.dispose());
    super.dispose();
  }

  void _sync() => _sound.update(tokens: widget.tokens, enabled: widget.enabled, volume: widget.volume);

  void _onVoice() => _sound.speaking = _tts?.isSpeaking ?? false;

  void _onVisibility() => _sound.visible = _appShown && !_minimised && _focused && !_inRail;

  Future<void> _syncFocus() async {
    try {
      final focused = await windowManager.isFocused();
      if (!mounted || focused == _focused) return;
      _focused = focused;
      _onVisibility();
    } catch (_) {
      /* no-op */
    }
  }

  Future<void> _checkFrame() async {
    bool? rail;
    try {
      final size = await windowManager.getSize();
      rail = size.width < _kRailEdge || size.height < _kRailEdge * 0.6;
    } catch (_) {
      return;
    }
    if (!mounted || rail == _inRail) return;
    _inRail = rail;
    _onVisibility();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appShown = state == AppLifecycleState.resumed;
    _onVisibility();
  }

  @override
  void onWindowFocus() {
    _focused = true;
    _onVisibility();
  }

  @override
  void onWindowBlur() {
    _focused = false;
    _onVisibility();
  }

  @override
  void onWindowMinimize() {
    _minimised = true;
    _onVisibility();
  }

  @override
  void onWindowRestore() {
    _minimised = false;
    _onVisibility();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _sound.onFlash);
}
