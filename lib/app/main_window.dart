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

import 'package:flutter/material.dart';
import 'package:front_porch_ai/app_version.dart';
import 'package:front_porch_ai/ui/window_chrome.dart';
import 'package:front_porch_ai/ui/window_size_env.dart';
import 'package:front_porch_ai/utils/utils.dart' show StartupTrace;
// ignore: depend_on_referenced_packages
import 'package:screen_retriever/screen_retriever.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

String windowPrefKey(String key) => isPreRelease ? 'beta_$key' : key;

Future<bool> windowBoundsVisible(Rect bounds) async {
  const double kOffscreenSentinel = -30000;
  if (bounds.left <= kOffscreenSentinel || bounds.top <= kOffscreenSentinel) {
    return false;
  }
  try {
    final displays = await screenRetriever.getAllDisplays();
    for (final d in displays) {
      final origin = d.visiblePosition ?? Offset.zero;
      final size = d.visibleSize ?? d.size;
      final screen = Rect.fromLTWH(origin.dx, origin.dy, size.width, size.height);
      final overlap = bounds.intersect(screen);
      if (overlap.width > 120 && overlap.height > 60) return true;
    }
    return false;
  } catch (e) {
    debugPrint('Failed to enumerate displays for window restore: $e');
    return true;
  }
}

Future<void> showMainWindow({Color? background}) async {
  final forcedSize = WindowSizeEnv.sizeFromEnvironment();
  final windowOptions = mainWindowOptions(size: forcedSize, background: background);

  if (Platform.isWindows) {
    await WidgetsBinding.instance.waitUntilFirstFrameRasterized;
  }

  await windowManager.waitUntilReadyToShow(windowOptions, () async {
    if (forcedSize != null) {
      await windowManager.setSize(forcedSize);
    } else {
      try {
        final prefs = await SharedPreferences.getInstance();
        final windowWidth = prefs.getDouble(windowPrefKey('window_width'));
        final windowHeight = prefs.getDouble(windowPrefKey('window_height'));
        final windowX = prefs.getDouble(windowPrefKey('window_x'));
        final windowY = prefs.getDouble(windowPrefKey('window_y'));
        final windowMaximized = prefs.getBool(windowPrefKey('window_maximized')) ?? false;

        Rect? savedBounds;
        if (windowX != null && windowY != null && windowWidth != null && windowHeight != null) {
          final candidate = Rect.fromLTWH(windowX, windowY, windowWidth, windowHeight);
          if (await windowBoundsVisible(candidate)) {
            savedBounds = candidate;
          }
        }

        if (windowMaximized) {
          if (savedBounds != null) {
            await windowManager.setBounds(savedBounds);
          }
          await windowManager.maximize();
        } else if (savedBounds != null) {
          await windowManager.setBounds(savedBounds);
        }
      } catch (e) {
        debugPrint('Failed to restore window state: $e');
      }
    }

    if (Platform.isWindows) {
      await WidgetsBinding.instance.endOfFrame;
    }
    await windowManager.show();
    await windowManager.focus();
    await windowManager.setPreventClose(true);
    await windowManager.setTitleBarStyle(TitleBarStyle.normal, windowButtonVisibility: true);
  });
  StartupTrace.mark('window shown (waitUntilReadyToShow)');
}
