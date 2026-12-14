// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/tts/voice_creation/voice_creation_models.dart';
import 'package:front_porch_ai/services/tts/zonos_model_pack.dart';
import 'package:front_porch_ai/ui/dialogs/tts_settings/zonos_model_download.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';

import '../support/golden_app.dart';

void main() {
  testWidgets('Voice generator downloads distinguish progress, cancellation and retry', (tester) async {
    await expectThemedGoldens(
      tester,
      child: SizedBox(
        width: 375,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            VoiceModelDownload(
              model: (phase: ZonosModelPhase.downloading, progress: .42, error: null),
              label: VoiceDesigner.moss.label,
              bytes: VoiceDesigner.moss.bytes,
              download: () async => true,
              cancel: () => true,
            ),
            const SizedBox(height: 12),
            VoiceModelDownload(
              model: (phase: ZonosModelPhase.failed, progress: null, error: 'The model file failed its integrity check.'),
              label: VoiceDesigner.qwen.label,
              bytes: VoiceDesigner.qwen.bytes,
              download: () async => true,
            ),
          ],
        ),
      ),
      surface: const Size(410, 300),
      group: 'dialogs',
      name: 'voice_creator_model_download',
      themes: const [(theme: AppThemeId.harbor, brightness: Brightness.light), (theme: AppThemeId.harbor, brightness: Brightness.dark)],
    );
    expect(find.text('Downloading MOSS model (42%)…'), findsOneWidget);
    expect(find.text('Cancel download'), findsOneWidget);
    expect(find.text('Retry download'), findsOneWidget);
  });
}
