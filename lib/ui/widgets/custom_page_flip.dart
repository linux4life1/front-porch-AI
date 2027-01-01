// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:front_porch_ai/ui/theme/ink_colors.dart';

class CustomPageFlip extends StatefulWidget {
  final IndexedWidgetBuilder leaf;
  final int count;
  final bool spread;
  final int initialPage;
  final ValueChanged<int> onPageFlipped;
  final VoidCallback onFlipStart;

  const CustomPageFlip({
    super.key,
    required this.leaf,
    required this.count,
    required this.spread,
    required this.initialPage,
    required this.onPageFlipped,
    required this.onFlipStart,
  });

  @override
  State<CustomPageFlip> createState() => CustomPageFlipState();
}

class CustomPageFlipState extends State<CustomPageFlip> with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(vsync: this, duration: const Duration(milliseconds: 440));
  late int _page = widget.initialPage;
  int _direction = 0;
  double _drag = 0;

  @override
  void didUpdateWidget(CustomPageFlip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialPage != widget.initialPage || widget.spread != oldWidget.spread || widget.count != oldWidget.count) {
      _motion.stop();
      _direction = 0;
      _drag = 0;
      _page = widget.initialPage;
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  void nextPage() => _start(1);
  void previousPage() => _start(-1);
  bool _can(int d) => _page + d >= 0 && _page + d < widget.count;

  void _start(int d) {
    if (_direction != 0 || !_can(d)) return;
    setState(() => _direction = d);
    _motion.value = 0;
    _settle(true);
  }

  Future<void> _settle(bool commit) async {
    if (_direction == 0 || _motion.isAnimating) return;
    if (commit) widget.onFlipStart();
    if (!MediaQuery.disableAnimationsOf(context)) {
      try {
        await _motion.animateTo(commit ? 1 : 0, curve: Curves.easeInOutCubic).orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (!mounted || _direction == 0) return;
    setState(() {
      if (commit) _page += _direction;
      _direction = 0;
    });
    if (commit) widget.onPageFlipped(_page);
  }

  void goToPage(int page) {
    _motion.stop();
    setState(() {
      _direction = 0;
      _page = page.clamp(0, widget.count - 1);
    });
    widget.onPageFlipped(_page);
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {const SingleActivator(LogicalKeyboardKey.arrowLeft): previousPage, const SingleActivator(LogicalKeyboardKey.arrowRight): nextPage},
    child: Focus(
      autofocus: true,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final width = bounds.maxWidth;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (event) {
              Focus.of(context).requestFocus();
              if (event.localPosition.dx < width * .24) previousPage();
              if (event.localPosition.dx > width * .76) nextPage();
            },
            onHorizontalDragStart: (_) => _drag = 0,
            onHorizontalDragUpdate: (event) {
              if (_motion.isAnimating) return;
              _drag -= event.delta.dx;
              final d = _drag.sign.toInt();
              if (d == 0 || !_can(d)) {
                _motion.value = 0;
                return;
              }
              if (_direction != d) setState(() => _direction = d);
              _motion.value = (_drag.abs() / width).clamp(0, 1);
            },
            onHorizontalDragEnd: (event) {
              final velocity = -(event.primaryVelocity ?? 0) * _direction;
              _settle(velocity > 320 || velocity > -320 && _motion.value > .32);
            },
            onHorizontalDragCancel: () => _settle(false),
            child: _sheets(context, width),
          );
        },
      ),
    ),
  );

  Widget _sheets(BuildContext context, double width) {
    Widget leaf(int i) => RepaintBoundary(key: ValueKey(i), child: widget.leaf(context, i));
    final d = _direction;
    final first = widget.spread ? _page * 2 : _page;
    if (d == 0) {
      if (!widget.spread) return leaf(first);
      return Row(
        children: [
          Expanded(child: leaf(first)),
          Expanded(child: leaf(first + 1)),
        ],
      );
    }
    // The stationary leaves stay put. The back of the moving sheet is
    // the facing page of the destination, never mirrored outgoing text.
    final forward = d > 0;
    final front = first + (widget.spread && forward ? 1 : 0);
    final back = front + d;
    final wide = widget.spread;
    final stationary = wide
        ? Row(
            children: [
              Expanded(child: leaf(first + (forward ? 0 : -2))),
              Expanded(child: leaf(first + (forward ? 3 : 1))),
            ],
          )
        : leaf(forward ? back : front);
    final recto = leaf(front);
    final verso = leaf(back);
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          stationary,
          AnimatedBuilder(
            animation: _motion,
            builder: (context, _) {
              final p = MediaQuery.disableAnimationsOf(context) ? 0.0 : _motion.value;
              final lift = math.sin(p * math.pi);
              final reverse = wide ? p >= .5 : !forward;
              final right = forward != reverse;
              final angle = wide ? -d * math.pi * (p - (reverse ? 1 : 0)) : -.18 * lift;
              final matrix = Matrix4.identity()
                ..setEntry(3, 2, -.36 / width)
                ..rotateY(angle)
                ..setEntry(1, 0, -d * .026 * lift);
              return Align(
                alignment: right ? Alignment.centerRight : Alignment.centerLeft,
                child: SizedBox(
                  width: wide ? width / 2 : width,
                  height: double.infinity,
                  child: Transform.translate(
                    offset: Offset(wide ? 0 : -width * (forward ? p : 1 - p), 0),
                    child: Transform(
                      alignment: right ? Alignment.centerLeft : Alignment.centerRight,
                      transform: matrix,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          boxShadow: [BoxShadow(color: InkColors.dim(.32 * lift), blurRadius: 32 * lift, offset: Offset(-d * 12 * lift, 4 * lift))],
                        ),
                        child: DecoratedBox(
                          position: DecorationPosition.foreground,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: right ? Alignment.centerLeft : Alignment.centerRight,
                              end: right ? Alignment.centerRight : Alignment.centerLeft,
                              stops: [0, .18, .45 + .32 * p, 1],
                              colors: [
                                InkColors.dim(.27 * lift),
                                InkColors.dim(.08 * lift),
                                InkColors.onImage.withValues(alpha: .17 * lift),
                                InkColors.dim(.13 * lift),
                              ],
                            ),
                          ),
                          child: reverse ? verso : recto,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
