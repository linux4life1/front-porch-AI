// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:path/path.dart' as p;

import '../zonos_model_pack.dart';

const voiceDesignerModelRevision = '680397a54fcb7164b8bbcbb6c124b15f225f0806';

enum VoiceDesigner {
  moss(
    'MOSS',
    'MOSS-VoiceGenerator-GGUF',
    'moss_voicegen_bf16_codec_f16_decode.gguf',
    6022982624,
    '6c69ba22816917ed16ef6991a7c0c848d86cde7071e9f6554ad867b47b268769',
    11,
  ),
  qwen(
    'Qwen VoiceDesign',
    'Qwen3-TTS-12Hz-1.7B-VoiceDesign-GGUF',
    'qwen3-tts-12hz-1.7b-voicedesign-q8_0.gguf',
    2817000064,
    'b86e03d1d2077bbaed157ab7a7fc646c3e309e69afa52c5e1c86b622b4715057',
    7,
  );

  const VoiceDesigner(this.label, this.source, this.filename, this.bytes, this.sha256, this.memoryGiB);

  final String label;
  final String source;
  final String filename;
  final int bytes;
  final String sha256;
  final int memoryGiB;

  String get directoryName => 'voice-design-$name-$voiceDesignerModelRevision';

  ZonosModelPack modelPack(Directory models, void Function() onChanged) => ZonosModelPack(
    models,
    packDirectory: directoryName,
    label: label,
    assets: {filename: (bytes: bytes, sha: sha256, source: null)},
    source: Uri.parse('https://huggingface.co/audio-cpp/audio.cpp-gguf/resolve/$voiceDesignerModelRevision/$source/'),
    onChanged: onChanged,
  );

  File modelFile(ZonosModelPack pack) => File(p.join(pack.directory.path, filename));
}

Map<String, Object?> voiceModelStatusJson(ZonosModelStatus status) => {'phase': status.phase.name, 'progress': status.progress, 'error': status.error};
