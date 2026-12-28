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

import '../../dialogs/create_voice_button.dart';
import '../../dialogs/manage_voices_dialog.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/storage/settings/tts_settings.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';
import 'package:front_porch_ai/ui/dialogs/tts_settings_dialog.dart';
import 'package:front_porch_ai/ui/settings/widgets/widgets.dart';
import 'package:front_porch_ai/ui/settings/tabs/voice_media_tab/voice_media_tab.dart';

export 'package:front_porch_ai/ui/settings/tabs/voice_media_tab/voice_media_tab.dart' show CallSystemPromptField;

class VoiceMediaTab extends StatelessWidget {
  const VoiceMediaTab({super.key, this.dragCallBuffer, required this.onDragCallBufferChanged, required this.availableModels});

  final double? dragCallBuffer;
  final void Function(double?) onDragCallBufferChanged;
  final List<RemoteModelInfo> availableModels; // typed for shared state from shell (smallest fix for loose/edge)

  @override
  Widget build(BuildContext context) {
    final storageService = Provider.of<StorageService>(context);
    Provider.of<ModelManager>(context);
    final llmProvider = Provider.of<LLMProvider>(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VoiceMediaTtsSection(storageService.ttsSettings),
          VoiceMediaSttSection(
            storageService: storageService,
            llmProvider: llmProvider,
            availableModels: availableModels,
            dragCallBuffer: dragCallBuffer,
            onDragCallBufferChanged: onDragCallBufferChanged,
          ),

          const PhotoUnderstandingCard(),

          const VoiceMediaExpressionSection(),

          const SizedBox(height: 24),
          const ImageGenEnableSection(),
          const LegacyCleanupCard(),
        ],
      ),
    );
  }
}

class VoiceMediaTtsSection extends StatelessWidget {
  const VoiceMediaTtsSection(this.settings, {super.key});

  final TtsSettings settings;

  static String _engineDisplayName(String engineId) {
    switch (engineId) {
      case 'zonos3':
        return 'ZONOS3 Mini';
      case 'kokoro':
        return 'Kokoro TTS';
      case 'elevenlabs':
        return 'ElevenLabs';
      case 'openai':
        return 'OpenAI TTS';
      case 'piper':
        return 'Piper TTS';
      default:
        return 'TTS';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader('Text-to-Speech'),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: AppColors.cardOf(context), borderRadius: BorderRadius.circular(8)),
          child: Row(
            children: [
              Icon(Icons.volume_up, color: AppColors.porchAmberOf(context), size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_engineDisplayName(settings.ttsEngine), style: const TextStyle(fontWeight: FontWeight.bold)),
                    Text(
                      settings.ttsEnabled
                          ? () {
                              final voiceKey = settings.ttsVoiceModel;
                              if (voiceKey.isEmpty) {
                                return settings.ttsEngine == 'zonos3' ? 'Enabled — Voice: Savannah' : 'Enabled — Voice: Not set';
                              }
                              final ttsService = Provider.of<TtsService>(context, listen: false);
                              final match = ttsService.activeVoices.where((v) => v.id == voiceKey);
                              final displayName = match.isNotEmpty ? match.first.name : voiceKey;
                              return 'Enabled — Voice: $displayName';
                            }()
                          : 'Disabled',
                      style: TextStyle(fontSize: 12, color: AppColors.textSecondary(context)),
                    ),
                  ],
                ),
              ),
              ElevatedButton.icon(
                onPressed: () => showDialog(context: context, builder: (_) => TtsSettingsDialog()),
                icon: const Icon(Icons.settings, size: 16),
                label: const Text('Configure'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.formAccentOf(context),
                  foregroundColor: AppColors.onAccentOf(context),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
              ),
            ],
          ),
        ),
        ExpressiveSpeech(settings: settings, tts: context.watch<TtsService?>()),
        const AudioMissingNotice(),
        if (context.watch<TtsService?>() case final tts? when tts.supportsZonos) _VoiceCreationDownloads(tts: tts),
      ],
    );
  }
}

class _VoiceCreationDownloads extends StatefulWidget {
  const _VoiceCreationDownloads({required this.tts});
  final TtsService tts;

  @override
  State<_VoiceCreationDownloads> createState() => _VoiceCreationDownloadsState();
}

class _VoiceCreationDownloadsState extends State<_VoiceCreationDownloads> {
  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(widget.tts.voiceCreation.refresh));
  }

  @override
  Widget build(BuildContext context) {
    if (!context.watch<TtsService>().voiceCreation.supported) return ManageVoicesButton(widget.tts.voiceCreation);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        const SectionHeader('Voice generators'),
        const SizedBox(height: 8),
        VoiceDesignerDownloads(tts: widget.tts),
        ManageVoicesButton(widget.tts.voiceCreation),
      ],
    );
  }
}
