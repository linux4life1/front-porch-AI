// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'package:flutter/material.dart';

const double kReadingFontSize = 14.0;

const double kReadingScaleMin = 0.7;
const double kReadingScaleMax = 2.0;

TextScaler readingTextScaler(double textScale) =>
    TextScaler.linear(textScale.clamp(kReadingScaleMin, kReadingScaleMax));

class ReadingSizeScope extends StatelessWidget {
  const ReadingSizeScope({super.key, required this.textScale, required this.child});

  final double textScale;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: readingTextScaler(textScale)),
      child: child,
    );
  }
}

const double kSidebarHelpFontSize = 13.0;

TextStyle readingSurfaceStyle({required Color color, FontWeight? fontWeight, FontStyle? fontStyle, double? height}) {
  return TextStyle(
    color: color,
    fontSize: kReadingFontSize,
    fontWeight: fontWeight,
    fontStyle: fontStyle,
    height: height,
  );
}
