// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import '../../services/tts/voice_creation/voice_creation.dart';
import '../../services/tts/zonos_model_pack.dart';
import 'manage_voices_dialog.dart';

class VoiceSetupPanel extends StatelessWidget {
  const VoiceSetupPanel(this.creator, this.provider, {super.key});
  final VoiceCreation creator;
  final VoiceDesigner provider;

  @override
  Widget build(BuildContext context) {
    final model = creator.modelStatus(provider);
    final missing = [if (model?.phase != ZonosModelPhase.ready) provider.label, if (!creator.rendererReady) 'ZONOS3'];
    final total = (creator.remainingBytes(provider) / (1 << 30)).toStringAsFixed(2);
    final error = (creator.setupErrorProvider == provider ? creator.setupError : null) ?? model?.error ?? creator.rendererStatus.error;
    final progress = model?.phase == ZonosModelPhase.ready ? creator.rendererStatus.progress : model?.progress;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('${provider.label} creates the sample. ZONOS3 plays dialogue. Allow ${provider.memoryGiB} GiB free memory.'),
        if (creator.settingUp) ...[
          LinearProgressIndicator(value: progress),
          Semantics(
            liveRegion: true,
            child: Text('Setting up ${missing.firstOrNull ?? 'voice models'}${progress == null ? '…' : ' · ${(progress * 100).round()}%'}'),
          ),
          OutlinedButton(onPressed: creator.cancelSetup, child: const Text('Cancel download')),
        ] else if (missing.isNotEmpty) ...[
          if (error != null) Semantics(liveRegion: true, child: Text(error)),
          FilledButton(onPressed: () => creator.setup(provider), child: Text('${error == null ? 'Download' : 'Retry'} ${missing.join(' and ')} · $total GiB')),
        ] else
          const Text('Both models ready.'),
        if (creator.libraryFull) ...[const Text('All 64 slots are full. Delete an unused voice to continue.'), ManageVoicesButton(creator)],
      ],
    );
  }
}
