// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'app_palette.dart';
import 'app_colors.dart';
import 'accent_fit.dart';

/// Shared static Waifu Coder glass. One clipped blur on primary chrome, no
/// rain, game, ticker or repeated per-card backdrop filters.
class AeroChrome {
  const AeroChrome._();
  static bool enabled(BuildContext context) => Theme.of(context).extension<AppThemePalettes>()?.chrome == AppChrome.aero;
  static Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
  static Color _shine(AppPalette p, Brightness mode) => mode == Brightness.dark ? p.textPrimary : p.card;
  static Color frost(Brightness mode) => mode == Brightness.dark ? AppColors.frostAccent : AppColors.frostAccentLight;
  static bool _reads(AppPalette p, Color ground) => contrastRatio(p.textPrimary, ground) >= 4.5 && contrastRatio(p.textSecondary, ground) >= 4.5 && contrastRatio(p.textTertiary, ground) >= 4.5 && contrastRatio(p.amber, ground) >= 4.5;
  static Color _safePanelMix(AppPalette p, Color base, Color tint, double amount) {
    for (var step = amount; step > 0; step -= .01) {
      final blended = _mix(base, tint, step);
      if (_reads(p, blended)) return blended;
    }
    return base;
  }

  // All visible cards reuse the same few role gradients. Bound cache size
  // even when users rapidly change the accent in the picker.
  static final _panels = <(AppPalette, Brightness, Color?, bool), LinearGradient>{};
  static LinearGradient panelGradient(AppPalette p, Brightness mode, {Color? base, bool solid = false}) {
    if (_panels.length >= 64) _panels.clear();
    return _panels.putIfAbsent((p, mode, base, solid), () => _buildPanel(p, mode, base: base, solid: solid));
  }
  static LinearGradient _buildPanel(AppPalette p, Brightness mode, {Color? base, required bool solid}) {
    var surface = base ?? p.card;
    if (!_reads(p, surface)) {
      for (var step = .05; step <= 1; step += .05) {
        final candidate = _mix(surface, p.background, step);
        if (_reads(p, candidate)) { surface = candidate; break; }
      }
    }
    final ice = frost(mode);
    final body = _safePanelMix(p, surface, ice, .09);
    final colors = [_safePanelMix(p, body, _shine(p, mode), mode == Brightness.dark ? .18 : .52), body, body, _safePanelMix(p, body, ice, .13)];
    final grounds = glassGrounds(p, mode).toList(growable: false);
    double alpha = solid ? .88 : .52;
    while (alpha < 1 && !colors.every((c) => grounds.every((g) => _reads(p, Color.alphaBlend(c.withValues(alpha: alpha), g))))) {
      alpha = (alpha + .025).clamp(0.0, 1.0);
    }
    return LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: const [0, .13, .85, 1], colors: [for (final c in colors) c.withValues(alpha: alpha)]);
  }

  static LinearGradient skyGradient(AppPalette p, Brightness mode) {
    final dark = mode == Brightness.dark;
    final deep = p.background;
    return LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: const [0, .24, .46, .60, 1],
      colors: [_mix(deep, frost(mode), dark ? .20 : .12), _mix(deep, frost(mode), dark ? .32 : .22), _mix(deep, p.sage, dark ? .32 : .20), _mix(deep, frost(mode), dark ? .30 : .12), deep]);
  }

  static LinearGradient actionGradient(AppPalette p, Brightness mode) {
    final dark = mode == Brightness.dark;
    final base = p.amber;
    return LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: const [0, .47, .5, 1],
      colors: [_mix(base, p.card, dark ? .08 : .06), base, _mix(base, p.background, dark ? .09 : .06), _mix(base, p.card, dark ? .06 : .10)]);
  }
  static LinearGradient actionSheen(AppPalette p, Brightness mode) {
    Color safe(Color color, double alpha) {
      for (var amount = alpha; amount > 0; amount -= .01) {
        final overlay = color.withValues(alpha: amount);
        if (contrastRatio(p.onAccent, Color.alphaBlend(overlay, p.amber)) >= 4.5) return overlay;
      }
      return color.withValues(alpha: 0);
    }
    return LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: const [0, .47, .5, 1], colors: [safe(_shine(p, mode), .17), safe(_shine(p, mode), .05), safe(p.background, .08), safe(_shine(p, mode), .08)]);
  }
  static const towers = <(double, double, double)>[
    (0, .53, .065), (.07, .66, .04), (.115, .57, .055), (.18, .69, .035), (.22, .58, .07), (.295, .72, .04),
    (.34, .48, .065), (.415, .64, .055), (.48, .56, .04), (.53, .70, .06), (.60, .50, .05), (.66, .63, .065),
    (.73, .54, .06), (.80, .71, .045), (.85, .56, .07), (.93, .64, .07),
  ];
  static Iterable<(double, double, double, double)> get windows sync* {
    for (var i = 0; i < towers.length; i++) {
      final (x, top, width) = towers[i];
      final cols = (width / .012).floor().clamp(2, 5);
      for (var row = 0; top + .028 + row * .036 < .985; row++) {
        for (var col = 0; col < cols; col++) {
          if ((i * 17 + row * 7 + col * 3) % 11 < 5) yield (x + (col + .6) * width / (cols + 1), top + .028 + row * .036, .004, .009);
        }
      }
    }
  }
  static Color skylineInk(AppPalette p, Brightness mode) => (mode == Brightness.dark ? p.background : p.border).withValues(alpha: mode == Brightness.dark ? .64 : .38);
  static Color windowInk(AppPalette p, Brightness mode) => (mode == Brightness.dark ? p.honey : p.card).withValues(alpha: mode == Brightness.dark ? .28 : .65);
  static Iterable<Color> glassGrounds(AppPalette p, Brightness mode) sync* {
    for (final sky in skyGradient(p, mode).colors) {
      yield sky;
      final tower = Color.alphaBlend(skylineInk(p, mode), sky);
      yield tower;
      yield Color.alphaBlend(windowInk(p, mode), tower);
    }
    yield p.background;
    yield p.card;
  }
  static Color edge(AppPalette p, Brightness mode) => _mix(p.border, _shine(p, mode), mode == Brightness.dark ? .38 : .26);
  static BoxDecoration panel(BuildContext context, {Color? base, BorderRadiusGeometry? radius, BoxBorder? border}) => BoxDecoration(
    color: enabled(context) ? null : base, gradient: enabled(context) ? panelGradient(AppPalette.of(context), Theme.of(context).brightness, base: base) : null, borderRadius: radius, border: border);
  static Widget frostPane(BuildContext context, Widget child) => enabled(context)
      ? ClipRect(child: BackdropFilter(filter: ImageFilter.blur(sigmaX: 7, sigmaY: 7), child: child)) : child;
  static Widget sky(BuildContext context, Widget child) => enabled(context)
      ? previewSky(AppPalette.of(context), Theme.of(context).brightness, child)
      : child;

  /// The picker can paint Aero before it is selected, using the same geometry.
  static Widget previewSky(AppPalette p, Brightness mode, Widget child, {bool soften = true}) {
    final scene = CustomPaint(painter: _AeroSkyline(skylineInk(p, mode), windowInk(p, mode)));
    return DecoratedBox(
      decoration: BoxDecoration(gradient: skyGradient(p, mode)),
      child: Stack(fit: StackFit.passthrough, children: [
        Positioned.fill(child: RepaintBoundary(child: soften ? ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: 1.3, sigmaY: 1.3), child: scene) : scene)),
        child,
      ]),
    );
  }
  static Widget paneFill(BuildContext context, Widget child, {Color? base}) => enabled(context) ? Ink(decoration: panel(context, base: base), child: child) : child;
}
class _AeroSkyline extends CustomPainter {
  const _AeroSkyline(this.ink, this.lights);
  final Color ink, lights;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = ink;
    for (final (x, top, width) in AeroChrome.towers) canvas.drawRect(Rect.fromLTWH(x * size.width, top * size.height, width * size.width, (1 - top) * size.height), paint);
    paint.color = lights;
    for (final (x, y, w, h) in AeroChrome.windows) canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x * size.width, y * size.height, w * size.width, h * size.height), const Radius.circular(1)), paint);
  }
  @override
  bool shouldRepaint(_AeroSkyline oldDelegate) => ink != oldDelegate.ink || lights != oldDelegate.lights;
}
