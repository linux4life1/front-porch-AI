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

import 'package:front_porch_ai/services/tts/voice_creation/voice_creation.dart';

import 'package:flutter/widgets.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/web_server_host.dart';
import 'package:front_porch_ai/utils/native_exit.dart';
import 'package:provider/provider.dart';

import 'window_bounds_tracker.dart';

class AppShutdown {
  bool get started => _started;
  bool _started = false;

  Future<void> run(BuildContext context, WindowBoundsTracker bounds) async {
    if (_started) return;
    _started = true;
    await VoiceCreation.stopAll();
    await bounds.save();

    try {
      await Provider.of<ChatService>(context, listen: false).flushPendingSaves();
    } catch (e) {
      debugPrint('AG_DEBUG: Error flushing chat save on window close: $e');
    }

    try {
      final koboldService = Provider.of<KoboldService>(context, listen: false);
      if (koboldService.isRunning || koboldService.isStarting) {
        await koboldService.stopKobold();
      }
    } catch (e) {
      debugPrint('AG_DEBUG: Error stopping Kobold on window close: $e');
    }

    try {
      final oc = Provider.of<OpenCodeManager>(context, listen: false);
      if (oc.isRunning) await oc.stop();
    } catch (e) {
      debugPrint('AG_DEBUG: Error stopping OpenCode on window close: $e');
    }

    if (UpdateService.isSupported) {
      final updateService = Provider.of<UpdateService>(context, listen: false);
      if (updateService.hasPendingInstaller) {
        await updateService.installOnClose();
      }
    }

    try {
      final webServer = Provider.of<WebServerHost>(context, listen: false);
      if (webServer.isRunning) {
        await webServer.stop();
      }
    } catch (e) {
      debugPrint('AG_DEBUG: Error stopping web server on close: $e');
    }

    if (Platform.isLinux || Platform.isWindows) {
      exit(0);
    } else {
      exitWithoutNativeFinalizers(0);
    }
  }
}
