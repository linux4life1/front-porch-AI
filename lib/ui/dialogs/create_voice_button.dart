// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/zonos_accent.dart';
import '../../services/tts/voice_creation/voice_creation.dart';
import '../../services/tts_service.dart';
import '../widgets/warm_dialog.dart';
import 'create_voice_dialog.dart';
import 'manage_voices_dialog.dart';
import 'tts_settings/zonos_model_download.dart';

export 'desktop_voice_selection.dart';

class CreateVoiceButton extends StatelessWidget {
  const CreateVoiceButton({
    super.key,
    required this.accent,
    required this.onSelected,
    this.saveAction = 'Save',
    this.voiceFor,
    this.characterName,
    this.focusNode,
    this.pending,
    this.recovered,
  });
  final ZonosAccent? accent;
  final ValueChanged<DesktopVoiceSelection> onSelected;
  final String saveAction;
  final String? voiceFor;
  final String? characterName;
  final FocusNode? focusNode;
  final DesktopVoiceSelection? pending;
  final DesktopVoiceSelection? recovered;

  @override
  Widget build(BuildContext context) {
    final tts = context.watch<TtsService?>();
    if (tts == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              focusNode: focusNode,
              icon: const Icon(Icons.record_voice_over_outlined, size: 18),
              label: Text(pending == null ? 'Create voice' : 'Change voice'),
              onPressed: () async {
                final selected = await showWarmDialogOf<DesktopVoiceSelection>(
                  context,
                  builder: (_) => CreateVoiceDialog(
                    previous: pending,
                    recovered: recovered,
                    tts: tts,
                    accent: accent,
                    saveAction: saveAction,
                    voiceFor: voiceFor,
                    characterName: characterName,
                  ),
                );
                if (selected == null) return;
                if (context.mounted) {
                  onSelected(selected);
                } else {
                  selected.discard();
                }
              },
            ),
            ManageVoicesButton(tts.voiceCreation),
          ],
        ),
        if (pending != null) VoiceChatNotice(tts.creatorChatStatus),
      ],
    );
  }
}

class VoiceDesignerDownloads extends StatelessWidget {
  const VoiceDesignerDownloads({super.key, required this.tts, this.provider});
  final TtsService tts;
  final VoiceDesigner? provider;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: tts,
    builder: (context, _) {
      final creation = tts.voiceCreation;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final designer in provider == null ? VoiceDesigner.values : [provider!])
            if (creation.modelStatus(designer) case final status?)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: VoiceModelDownload(
                  model: status,
                  label: designer.label,
                  bytes: designer.bytes,
                  download: () => creation.install(designer),
                  cancel: () => creation.cancelInstall(designer),
                ),
              ),
        ],
      );
    },
  );
}
