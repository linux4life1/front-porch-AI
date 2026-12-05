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

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class AudioPlayback {
  AudioPlayback._();

  static const _channel = MethodChannel('front_porch_ai/audio_support');
  static Future<bool>? _available;

  @visibleForTesting
  static bool? debugProbeOverride;

  static const missingMessage =
      'Sound is off: this computer is missing the GStreamer base plugins. '
      'Install gstreamer1.0-plugins-base (Debian/Ubuntu), gst-plugins-base '
      '(Arch) or gstreamer1-plugins-base (Fedora), then restart Front Porch AI.';

  static Future<bool> available() => _available ??= _probe();

  static Future<AudioPlayer?> create() async => await available() ? AudioPlayer() : null;

  static Future<bool> _probe() async {
    if (!(debugProbeOverride ?? Platform.isLinux)) return true;
    try {
      return await _channel.invokeMethod<bool>('canPlay') ?? true;
    } on MissingPluginException {
      return true;
    } catch (e) {
      debugPrint('[Audio] playback probe failed, assuming available: $e');
      return true;
    }
  }

  @visibleForTesting
  static void debugReset() {
    _available = null;
    debugProbeOverride = null;
  }
}
