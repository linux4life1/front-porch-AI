// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:front_porch_ai/app_version.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:window_manager/window_manager.dart';

WindowOptions mainWindowOptions({Size? size, bool? isMacOS, bool? isWindows, Color? background}) {
  final mac = isMacOS ?? Platform.isMacOS;
  final windows = isWindows ?? Platform.isWindows;
  return WindowOptions(
    size: size ?? const Size(1280, 720),
    center: true,
    backgroundColor: mac
        ? background ?? AppColors.background
        : windows
        ? null
        : Colors.transparent,
    skipTaskbar: false,
    titleBarStyle: TitleBarStyle.normal,
    windowButtonVisibility: true,
    title: appWindowTitle,
  );
}
