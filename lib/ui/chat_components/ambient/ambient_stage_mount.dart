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

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/scene/scene_resolver.dart';
import 'ambient_stage.dart';
import 'scene_sound_host.dart';

class AmbientStageMount extends StatelessWidget {
  const AmbientStageMount({super.key});

  @override
  Widget build(BuildContext context) {
    return Selector2<
      ChatService,
      StorageService,
      (SceneTokens?, bool generating, bool sound, double volume, String? rootPath)
    >(
      selector: (_, chat, storage) => (
        sceneTokensFor(chat),
        chat.isGenerating || chat.isSettlingTurn,
        storage.appearance.sceneSound,
        storage.appearance.sceneSoundVolume,
        storage.rootPath,
      ),
      builder: (context, scene, _) {
        final (tokens, generating, sound, volume, rootPath) = scene;
        if (tokens == null) return const SizedBox.shrink();
        return Positioned.fill(
          child: IgnorePointer(
            child: SceneSoundHost(
              tokens: tokens,
              enabled: sound,
              volume: volume,
              rootPath: rootPath,
              builder: (context, onFlash) => AmbientStage(
                tokens: tokens,
                animated: tokens.hasMotion && !MediaQuery.disableAnimationsOf(context),
                generating: generating,
                onFlash: onFlash,
              ),
            ),
          ),
        );
      },
    );
  }
}
