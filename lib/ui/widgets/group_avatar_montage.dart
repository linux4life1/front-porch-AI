// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'dart:io';

import 'package:flutter/material.dart';

import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';
import 'package:front_porch_ai/utils/utils.dart';

class GroupAvatarMontage extends StatelessWidget {
  final List<File> images;

  final double side;

  const GroupAvatarMontage({super.key, required this.images, required this.side});

  Widget _cell(BuildContext context, File? img, double w, double h) {
    Widget box({File? picture, bool icon = false}) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerOf(context),
        borderRadius: BorderRadius.circular(6),
        image: picture != null
            ? DecorationImage(
                image: ResizeImage(FileImage(picture), width: kPortraitMontageDecodeWidth),
                fit: BoxFit.cover,
              )
            : null,
      ),
      child: icon ? Icon(Icons.person, size: (w < h ? w : h) * 0.5, color: AppColors.iconSecondary(context)) : null,
    );
    if (img == null) return box();
    return RealPortrait(
      file: img,
      portrait: (_, file) => box(picture: file),
      noPortrait: (_) => box(icon: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    const gap = 3.0;
    final n = images.length;

    if (n <= 1) {
      return _cell(context, n == 1 ? images[0] : null, side, side);
    }

    final half = (side - gap) / 2;
    if (n == 2) {
      return SizedBox(
        width: side,
        height: side,
        child: Row(
          children: [
            _cell(context, images[0], half, side),
            const SizedBox(width: gap),
            _cell(context, images[1], half, side),
          ],
        ),
      );
    }
    if (n == 3) {
      return SizedBox(
        width: side,
        height: side,
        child: Column(
          children: [
            Row(
              children: [
                _cell(context, images[0], half, half),
                const SizedBox(width: gap),
                _cell(context, images[1], half, half),
              ],
            ),
            const SizedBox(height: gap),
            _cell(context, images[2], half, half), // centered by the Column
          ],
        ),
      );
    }
    Widget tile(int i) => _cell(context, i < n ? images[i] : null, half, half);
    Widget row(int a, int b) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        tile(a),
        const SizedBox(width: gap),
        tile(b),
      ],
    );
    return SizedBox(
      width: side,
      height: side,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          row(0, 1),
          const SizedBox(height: gap),
          row(2, 3),
        ],
      ),
    );
  }
}
