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

import 'dart:io';
import 'package:front_porch_ai/services/tts_voice_info.dart';

abstract class TtsEngine {
  String get engineName;

  String get engineId;

  Future<bool> get isAvailable;

  Future<File?> generateAudio(String text, String voice, double speed, {void Function(double progress)? onProgress});

  List<TtsVoiceInfo> get availableVoices;

  Future<bool> ensureModelReady({void Function(double)? onProgress}) async => true;
}
