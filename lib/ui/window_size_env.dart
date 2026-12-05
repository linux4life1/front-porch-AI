// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

class WindowSizeEnv {
  WindowSizeEnv._();

  static Size? sizeFromEnvironment({
    int width = const int.fromEnvironment('WINDOW_WIDTH', defaultValue: 0),
    int height = const int.fromEnvironment('WINDOW_HEIGHT', defaultValue: 0),
  }) {
    if (width <= 0 && height <= 0) return null;
    return Size((width > 0 ? width : 1280).toDouble(), (height > 0 ? height : 720).toDouble());
  }

  static bool get active => sizeFromEnvironment() != null;
}
