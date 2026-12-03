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

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/tts/piper_voice_import.dart';
import 'package:front_porch_ai/services/tts/sherpa_piper_engine.dart';

Future<String> installCustomPiperVoice({
  required String onnxPath,
  required String root,
  required Set<String> catalogKeys,
  required Future<bool> Function(String key) isVoiceInstalled,
  required String voicesDirPath,
}) async {
  final onnxFile = File(onnxPath);
  if (!await onnxFile.exists()) {
    throw FormatException('File not found: $onnxPath');
  }
  final configFile = File('$onnxPath.json');
  if (!await configFile.exists()) {
    throw FormatException(
      'No matching config found — expected "${p.basename(onnxPath)}.json" '
      'next to the model. Piper voices always ship as a .onnx + '
      '.onnx.json pair.',
    );
  }
  final Map<String, dynamic> config;
  try {
    config = jsonDecode(await configFile.readAsString()) as Map<String, dynamic>;
  } catch (_) {
    throw const FormatException('The .onnx.json file is not valid JSON.');
  }
  final invalid = validatePiperConfig(config);
  if (invalid != null) throw FormatException(invalid);

  var key = p
      .basenameWithoutExtension(onnxPath)
      .replaceAll(RegExp(r'[^A-Za-z0-9_+.\-]'), '-')
      .replaceFirst(RegExp(r'^\.+'), '')
      .replaceFirst(RegExp(r'\.+$'), '');
  if (key.isEmpty || key == '.' || key == '..') key = 'custom-voice';
  if (catalogKeys.contains(key) ||
      (!await isVoiceInstalled(key) && Directory(SherpaPiperEngine.modelDir(root, key)).existsSync())) {
    key = '$key-custom';
  }
  if (await isVoiceInstalled(key)) {
    throw FormatException(
      'A voice named "$key" is already installed. Rename the file to '
      'import it under a different name.',
    );
  }
  final bundleDir = Directory(SherpaPiperEngine.modelDir(root, key));
  await bundleDir.create(recursive: true);
  try {
    final sink = File(p.join(bundleDir.path, '$key.onnx')).openWrite();
    try {
      sink.add(await onnxFile.readAsBytes());
      sink.add(encodeOnnxMetadataProps(piperMetadataFor(config)));
    } finally {
      await sink.close();
    }

    await File(p.join(bundleDir.path, 'tokens.txt')).writeAsString(tokensFromPiperConfig(config));

    await _ensureEspeakData(bundleDir.path, root);

    await configFile.copy(p.join(voicesDirPath, '$key.onnx.json'));
  } catch (_) {
    if (await bundleDir.exists()) await bundleDir.delete(recursive: true);
    rethrow;
  }
  return key;
}

Future<void> _ensureEspeakData(String bundlePath, String root) async {
  final dst = Directory(p.join(bundlePath, 'espeak-ng-data'));
  if (await dst.exists()) return;
  final sherpaRoot = Directory(p.join(root, 'system', 'piper_models', 'sherpa'));
  if (await sherpaRoot.exists()) {
    await for (final d in sherpaRoot.list()) {
      if (d is! Directory) continue;
      final src = Directory(p.join(d.path, 'espeak-ng-data'));
      if (await src.exists() && File(p.join(src.path, 'phontab')).existsSync()) {
        await _copyDir(src, dst);
        return;
      }
    }
  }
  await ModelFetch.fetchAndExtractTarBz2(
    'https://github.com/k2-fsa/sherpa-onnx/releases/download/'
    'tts-models/espeak-ng-data.tar.bz2',
    dst.path,
  );
}

Future<void> _copyDir(Directory src, Directory dst) async {
  await dst.create(recursive: true);
  await for (final entity in src.list(recursive: true)) {
    final rel = p.relative(entity.path, from: src.path);
    if (entity is Directory) {
      await Directory(p.join(dst.path, rel)).create(recursive: true);
    } else if (entity is File) {
      await entity.copy(p.join(dst.path, rel));
    }
  }
}
