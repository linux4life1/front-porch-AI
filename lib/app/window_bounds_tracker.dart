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

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/ui/window_size_env.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

import 'main_window.dart';

class WindowBoundsTracker {
  double _normalWidth = 1280;
  double _normalHeight = 720;
  double? _normalX;
  double? _normalY;

  Future<void> captureInitial() async {
    try {
      if (!await windowManager.isMaximized()) {
        final size = await windowManager.getSize();
        final position = await windowManager.getPosition();
        _normalWidth = size.width;
        _normalHeight = size.height;
        _normalX = position.dx;
        _normalY = position.dy;
      }
    } catch (e) {
      debugPrint('Failed to capture initial window bounds: $e');
    }
  }

  Future<void> onResized() async {
    try {
      if (!await windowManager.isMaximized()) {
        final size = await windowManager.getSize();
        _normalWidth = size.width;
        _normalHeight = size.height;
      }
    } catch (e) {
      debugPrint('Failed to capture window size: $e');
    }
  }

  Future<void> onMoved() async {
    try {
      if (!await windowManager.isMaximized()) {
        final pos = await windowManager.getPosition();
        _normalX = pos.dx;
        _normalY = pos.dy;
      }
    } catch (e) {
      debugPrint('Failed to capture window position: $e');
    }
  }

  Future<void> onUnmaximized() async {
    try {
      final size = await windowManager.getSize();
      final pos = await windowManager.getPosition();
      _normalWidth = size.width;
      _normalHeight = size.height;
      _normalX = pos.dx;
      _normalY = pos.dy;
    } catch (e) {
      debugPrint('Failed to capture window bounds after unmaximize: $e');
    }
  }

  Future<void> save() async {
    try {
      final isMax = await windowManager.isMaximized();
      final isMin = await windowManager.isMinimized();
      final prefs = await SharedPreferences.getInstance();
      final persistSize = !WindowSizeEnv.active;

      if (isMax || isMin) {
        if (persistSize) {
          await prefs.setDouble(windowPrefKey('window_width'), _normalWidth);
          await prefs.setDouble(windowPrefKey('window_height'), _normalHeight);
        }
        await prefs.setDouble(windowPrefKey('window_x'), _normalX ?? 0.0);
        await prefs.setDouble(windowPrefKey('window_y'), _normalY ?? 0.0);
      } else {
        final size = await windowManager.getSize();
        final position = await windowManager.getPosition();
        _normalWidth = size.width;
        _normalHeight = size.height;
        _normalX = position.dx;
        _normalY = position.dy;
        if (persistSize) {
          await prefs.setDouble(windowPrefKey('window_width'), size.width);
          await prefs.setDouble(windowPrefKey('window_height'), size.height);
        }
        await prefs.setDouble(windowPrefKey('window_x'), position.dx);
        await prefs.setDouble(windowPrefKey('window_y'), position.dy);
      }
      await prefs.setBool(windowPrefKey('window_maximized'), isMax);
    } catch (e) {
      debugPrint('Failed to save window state: $e');
    }
  }
}
