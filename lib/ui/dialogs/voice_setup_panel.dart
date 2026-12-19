// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import '../../services/tts/voice_creation/voice_creation.dart';
import '../../services/tts/zonos_model_pack.dart';
import '../theme/app_colors.dart';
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
        if (creator.libraryFull) ...[Text(creator.fullLibraryMessage), ManageVoicesButton(creator)],
      ],
    );
  }
}

class VoiceCreatorPanels extends StatelessWidget {
  const VoiceCreatorPanels({super.key, required this.wide, required this.describe, required this.audition});

  final bool wide;
  final Widget describe;
  final Widget audition;

  static Widget panel(BuildContext context, String heading, List<Widget> controls) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      border: Border.all(color: AppColors.borderOf(context)),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(heading, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        ...controls,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      const Text('Saved voices are shared on the host computer. Card exports don’t include the recording.'),
      const SizedBox(height: 8),
      if (wide)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: describe),
            const SizedBox(width: 12),
            Expanded(child: audition),
          ],
        )
      else ...[
        describe,
        const SizedBox(height: 10),
        audition,
      ],
    ],
  );
}
