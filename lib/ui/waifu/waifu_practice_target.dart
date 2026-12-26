// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

// InheritedTheme also crosses the root navigator's dialog and menu routes.
class PracticeScope extends InheritedTheme {
  const PracticeScope({super.key, required super.child, required this.exit, required this.restart, required this.save, required this.finish});
  final VoidCallback exit, restart, finish;
  final ValueChanged<int> save;

  static PracticeScope? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<PracticeScope>();

  @override
  Widget wrap(BuildContext context, Widget child) => PracticeScope(exit: exit, restart: restart, save: save, finish: finish, child: child);

  @override
  bool updateShouldNotify(PracticeScope oldWidget) => false;
}

enum PracticeAim { board, chat, create, edit, draft, review, send, build, undo, redo, invite, finish, working }

class PracticeFocus extends InheritedWidget {
  const PracticeFocus({super.key, required this.aim, required super.child});
  final PracticeAim aim;
  @override
  bool updateShouldNotify(PracticeFocus oldWidget) => aim != oldWidget.aim;
}

/// Keeps the original control, constraints, focus and hit testing intact.
/// A dialog can supply its own next action instead of the workspace aim.
Widget practiceTarget(BuildContext context, Widget child, {PracticeAim? aim, bool active = true, bool reveal = true}) {
  if (PracticeScope.of(context) == null) return child;
  final matches = aim == null || context.dependOnInheritedWidgetOfExactType<PracticeFocus>()?.aim == aim;
  return PracticeTarget(
    active: active && matches,
    reveal: reveal,
    child: child is Text ? Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7), child: child) : child,
  );
}

class PracticeTarget extends StatefulWidget {
  const PracticeTarget({super.key, required this.child, required this.active, required this.reveal});
  final Widget child;
  final bool active, reveal;
  @override
  State<PracticeTarget> createState() => _PracticeTargetState();
}

class _PracticeTargetState extends State<PracticeTarget> {
  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(PracticeTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active) _reveal();
  }

  void _reveal() {
    if (!widget.active || !widget.reveal) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.active || ModalRoute.isCurrentOf(context) == false) return;
      Scrollable.ensureVisible(context, alignment: .5, duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 220));
    });
  }

  @override
  Widget build(BuildContext context) {
    final glow = AppColors.frostAccentOf(context);
    final edge = AppColors.cardOf(context);
    return CustomPaint(foregroundPainter: widget.active && ModalRoute.isCurrentOf(context) != false ? _Ring(glow, edge) : null, child: widget.child);
  }
}

class _Ring extends CustomPainter {
  const _Ring(this.glow, this.edge);
  final Color glow, edge;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = RRect.fromRectAndRadius((Offset.zero & size).deflate(1.8), const Radius.circular(12));
    final pen = Paint()..style = PaintingStyle.stroke;
    canvas.drawRRect(
      rect,
      pen
        ..color = edge
        ..strokeWidth = 6,
    );
    canvas.drawRRect(
      rect,
      pen
        ..color = glow
        ..strokeWidth = 3.5,
    );
    final dot = Offset(size.width - 6, 6);
    canvas.drawCircle(dot, 7, Paint()..color = edge);
    canvas.drawCircle(dot, 5, Paint()..color = glow);
  }

  @override
  bool? hitTest(Offset position) => false;
  @override
  bool shouldRepaint(_Ring old) => old.glow != glow || old.edge != edge;
}
