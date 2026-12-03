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

import 'package:flutter/material.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

Future<void> jumpToMessage({
  required ScrollController controller,
  required List<ChatMessage> messages,
  required ChatMessage target,
  required GlobalKey? Function(ChatMessage) keyOf,
  int builtStart = 0,
  int? builtEnd,
  double alignment = 0.0,
}) async {
  if (!controller.hasClients) return;
  final index = messages.indexWhere((m) => identical(m, target));
  if (index < 0) return;
  final end = builtEnd ?? messages.length;
  final count = end - builtStart;
  if (count <= 0) return;
  final local = index - builtStart;
  if (local < 0 || local >= count) return;

  final reverse = controller.position.axisDirection == AxisDirection.up;
  if (keyOf(target)?.currentContext == null && count > 1) {
    final position = controller.position;
    final fraction = local / (count - 1);
    final along = reverse ? 1 - fraction : fraction;
    controller.jumpTo((position.maxScrollExtent * along).clamp(position.minScrollExtent, position.maxScrollExtent));
    await WidgetsBinding.instance.endOfFrame;
  }

  for (var step = 0; step < 500; step++) {
    final ctx = keyOf(target)?.currentContext;
    if (ctx != null) {
      await Scrollable.ensureVisible(
        ctx,
        alignment: alignment,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      );
      return;
    }

    int? lowest, highest;
    for (var p = 0; p < messages.length; p++) {
      if (keyOf(messages[p])?.currentContext != null) {
        lowest ??= p;
        highest = p;
      }
    }
    if (lowest == null || highest == null) return; // nothing built — bail

    final pos = controller.position;
    final older = index < lowest;
    final delta = pos.viewportDimension * 0.9;
    final next =
        (older
                ? (reverse ? pos.pixels + delta : pos.pixels - delta)
                : (reverse ? pos.pixels - delta : pos.pixels + delta))
            .clamp(pos.minScrollExtent, pos.maxScrollExtent);
    if ((next - pos.pixels).abs() < 0.5) return; // pinned at an edge — bail
    controller.jumpTo(next);
    await WidgetsBinding.instance.endOfFrame;
  }
}

class JumpFlash extends StatelessWidget {
  final bool flashed;
  final Widget child;

  const JumpFlash({super.key, required this.flashed, required this.child});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: flashed ? AppColors.porchHoneyOf(context).withValues(alpha: 0.16) : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
      ),
      child: child,
    );
  }
}
