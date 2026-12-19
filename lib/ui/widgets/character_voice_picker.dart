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

import '../dialogs/manage_voices_dialog.dart';

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

class CharacterVoicePicker extends StatelessWidget {
  const CharacterVoicePicker({super.key, required this.value, required this.onChanged, this.dense = false, this.globalOverride, this.forCast = false});

  final String? value;

  final ValueChanged<String> onChanged;

  final bool dense;
  final String? globalOverride;
  final bool forCast;

  static String labelFor(String voiceId, List<TtsVoiceInfo> voices) {
    for (final v in voices) {
      if (v.id == voiceId) return v.name;
    }
    final underscore = voiceId.indexOf('_');
    if (underscore > 0 && underscore < voiceId.length - 1) {
      final tail = voiceId.substring(underscore + 1);
      return '${tail[0].toUpperCase()}${tail.substring(1)} ($voiceId)';
    }
    return voiceId;
  }

  @override
  Widget build(BuildContext context) {
    TtsService? tts;
    StorageService? storage;
    try {
      tts = context.watch<TtsService>();
      storage = context.watch<StorageService>();
    } on ProviderNotFoundException {
      tts = null;
    }
    if (tts == null || storage == null) {
      return Text('Text-to-speech is not available here, so no voice can be assigned.', style: TextStyle(color: AppColors.textTertiary(context), fontSize: 11));
    }
    final voices = globalOverride == null || forCast ? tts.characterVoices : tts.activeVoices;
    final assigned = value ?? '';
    final knownHere = voices.any((v) => v.id == assigned);

    final globalId = storage.ttsSettings.ttsVoiceModel;
    final globalLabel =
        globalOverride ?? (globalId.isEmpty ? 'Use the global voice (none picked yet)' : 'Use the global voice (${labelFor(globalId, voices)})');

    final picker = DropdownButtonFormField<String>(
      key: ValueKey((assigned, voices.map((voice) => voice.id).join(','))),
      initialValue: assigned,
      isExpanded: true,
      isDense: dense,
      dropdownColor: AppColors.surfaceContainerOf(context),
      style: TextStyle(color: AppColors.textPrimary(context)),
      decoration: InputDecoration(
        filled: true,
        fillColor: AppColors.surfaceContainerOf(context),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: dense ? 6 : 10),
      ),
      items: [
        DropdownMenuItem(
          value: '',
          child: Text(
            globalLabel,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: AppColors.textSecondary(context)),
          ),
        ),
        if (assigned.isNotEmpty && !knownHere)
          DropdownMenuItem(
            value: assigned,
            child: Text(
              assigned.startsWith('zonos-ref-') ? 'Unavailable local voice' : '${labelFor(assigned, voices)} — not available on this engine',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: AppColors.porchHoneyOf(context)),
            ),
          ),
        ...voices.map(
          (v) => DropdownMenuItem(
            value: v.id,
            child: Text(
              '${v.gender == 'Male'
                  ? '♂ '
                  : v.gender == 'Female'
                  ? '♀ '
                  : '⚬ '}'
              '${v.name}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ],
      onChanged: (v) => onChanged(v ?? ''),
    );
    if (!assigned.startsWith('zonos-ref-')) return picker;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        picker,
        if (globalOverride == null && (knownHere || tts.creatorChatStatus != 'Ready for chat.')) VoiceChatNotice(tts.creatorChatStatus),
        if (!knownHere)
          _MissingVoice(
            key: ValueKey((tts, assigned, storage.modelsDir.path, storage.ttsSettings.zonosGlobalVoice, voices.map((v) => (v.id, v.name)).join())),
            tts: tts,
            id: assigned,
          ),
      ],
    );
  }
}

class _MissingVoice extends StatefulWidget {
  const _MissingVoice({required super.key, required this.tts, required this.id});
  final TtsService tts;
  final String id;

  @override
  State<_MissingVoice> createState() => _MissingVoiceState();
}

class _MissingVoiceState extends State<_MissingVoice> {
  late final _warning = widget.tts.voiceCreation.missingVoice(widget.id);

  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
    future: _warning,
    builder: (context, result) {
      if (result.hasError) return const Text('Could not check this computer’s voice library.');
      return result.data == null ? const SizedBox.shrink() : Semantics(liveRegion: true, child: Text(result.data!));
    },
  );
}
