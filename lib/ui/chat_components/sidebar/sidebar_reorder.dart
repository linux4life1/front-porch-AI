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

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'package:front_porch_ai/ui/theme/app_colors.dart';

class SidebarReorderLock extends InheritedWidget {
  final bool locked;

  const SidebarReorderLock({super.key, required this.locked, required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SidebarReorderLock>()?.locked ?? false;

  @override
  bool updateShouldNotify(SidebarReorderLock oldWidget) => oldWidget.locked != locked;
}

class SidebarReorderHandle extends StatelessWidget {
  static const double size = 16;

  final int index;

  final String label;

  const SidebarReorderHandle({super.key, required this.index, this.label = 'Drag to reorder'});

  @override
  Widget build(BuildContext context) {
    if (SidebarReorderLock.of(context)) {
      return const SizedBox.square(dimension: size);
    }
    return ReorderableDragStartListener(
      index: index,
      child: Tooltip(
        message: label,
        child: Icon(Icons.drag_handle, size: size, color: AppColors.textTertiary(context)),
      ),
    );
  }
}

Widget opaqueReorderHandle(Widget handle) =>
    GestureDetector(behavior: HitTestBehavior.opaque, onTap: () {}, child: handle);

class ReorderScrollPump extends InheritedWidget {
  final ValueNotifier<bool> dragging;

  final void Function(PointerSignalEvent event) onWheel;

  const ReorderScrollPump({super.key, required this.dragging, required this.onWheel, required super.child});

  static ReorderScrollPump? maybeOf(BuildContext context) =>
      context.getElementForInheritedWidgetOfExactType<ReorderScrollPump>()?.widget as ReorderScrollPump?;

  void reportDrag(bool active) => dragging.value = active;

  @override
  bool updateShouldNotify(ReorderScrollPump oldWidget) => false;
}

class WheelPump extends StatelessWidget {
  final ReorderScrollPump? pump;
  final Widget child;

  const WheelPump({super.key, required this.pump, required this.child});

  @override
  Widget build(BuildContext context) {
    final pump = this.pump;
    if (pump == null) return child;
    return ValueListenableBuilder<bool>(
      valueListenable: pump.dragging,
      builder: (context, dragging, child) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerSignal: dragging ? pump.onWheel : null,
        child: child,
      ),
      child: child,
    );
  }
}
