// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'accent_fit.dart';
import 'app_palette.dart';

/// Static, opaque pearl/graphite finishes. The four-stop jewel highlight is
/// deliberately distinct from transparent, landscape-backed Aero glass.
class AquaChrome {
  const AquaChrome._();

  static Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
  static Color _shine(AppPalette p, Brightness mode) => mode == Brightness.dark ? p.textPrimary : p.card;
  static bool _reads(AppPalette p, Color fill) => [p.textPrimary, p.textSecondary, p.textTertiary, p.amber].every((ink) => contrastRatio(ink, fill) >= 4.5);
  static Color _safeMix(AppPalette p, Color base, Color target, double amount) {
    for (var v = amount; v > 0; v -= .025) {
      final candidate = _mix(base, target, v);
      if (_reads(p, candidate)) return candidate;
    }
    return base;
  }

  static final _panels = <(AppPalette, Brightness, Color?), LinearGradient>{};
  static LinearGradient panelGradient(AppPalette p, Brightness mode, {Color? base}) {
    if (_panels.length >= 64) _panels.clear();
    return _panels.putIfAbsent((p, mode, base), () {
      final dark = mode == Brightness.dark;
      var fill = base ?? p.card;
      if (!_reads(p, fill)) {
        for (var n = .05; n <= 1.001; n += .05) {
          final candidate = _mix(fill, p.background, n.clamp(0.0, 1.0));
          if (_reads(p, candidate)) { fill = candidate; break; }
        }
      }
      final highlight = _safeMix(p, fill, _shine(p, mode), dark ? .12 : .55);
      final bottom = _safeMix(p, fill, p.border, dark ? .07 : .10);
      return LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
        stops: const [0, .08, .55, .94, 1], colors: [highlight, fill, fill, bottom, highlight]);
    });
  }

  /// Classic polished silver toolbar versus white reading content.
  static final _metal = <(AppPalette, Brightness, Color?), LinearGradient>{};
  static LinearGradient metalGradient(AppPalette p, Brightness mode, {Color? base}) {
    if (_metal.length >= 64) _metal.clear();
    return _metal.putIfAbsent((p, mode, base), () {
      final dark = mode == Brightness.dark;
      final fill = panelGradient(p, mode, base: base ?? p.surface).colors[1];
      final rim = _safeMix(p, fill, _shine(p, mode), dark ? .18 : .92);
      final low = _safeMix(p, fill, p.border, dark ? .16 : .40);
      return LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
        stops: const [0, .035, .38, .89, 1], colors: [rim, rim, fill, low, rim]);
    });
  }

  /// Pearl-blue wallpaper wash, original geometry; no city or authentic OS asset.
  static LinearGradient skyGradient(AppPalette p, Brightness mode) {
    final dark = mode == Brightness.dark;
    // The chat ambient layers can paint over this same canvas. Bound the
    // graphite wash so bright fog still leaves the primary ink readable.
    return LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
      stops: const [0, .20, .65, 1], colors: [
        _mix(p.background, p.card, dark ? .14 : .65),
        p.background,
        _safeMix(p, p.background, p.amber, dark ? .03 : .10),
        _safeMix(p, p.background, p.amber, dark ? .045 : .16),
      ]);
  }

  /// A one-pixel stripe every four logical px. Same spec on CSS and canvas.
  static const stripePeriod = 4.0;
  static const stripeThickness = 1.0;
  static Color stripeInk(AppPalette p, Brightness mode) {
    final dark = mode == Brightness.dark;
    final shade = dark ? p.deepWell : p.textPrimary;
    // A graphite groove is darker than its surrounding grey rather than a
    // white stripe. For custom accents barely at the WCAG floor, reduce the
    // stripe before reducing foreground contrast.
    final grounds = [...skyGradient(p, mode).colors, ...metalGradient(p, mode, base: p.surface).colors];
    for (var alpha = dark ? .35 : .075; alpha > 0; alpha -= .005) {
      final overlay = shade.withValues(alpha: alpha);
      if (grounds.every((ground) => _reads(p, Color.alphaBlend(overlay, ground)))) return overlay;
    }
    return shade.withValues(alpha: 0);
  }

  static Color edge(AppPalette p, Brightness mode) => _mix(p.border, mode == Brightness.dark ? p.textSecondary : p.background, .12);

  /// Neutral metal control (opaque), glossier than a content panel.
  static LinearGradient neutralGradient(AppPalette p, Brightness mode) => metalGradient(p, mode, base: p.surfaceContainer);

  /// Original Aqua jelly controls use a brighter fill than the dark blue
  /// link/focus accent. Keep the user's chosen hue; gray stays gray.
  static Color jewelFill(AppPalette p) {
    final hsl = HSLColor.fromColor(p.amber);
    return hsl.lightness < .63 ? hsl.withLightness(.63).toColor() : p.amber;
  }
  static Color jewelInk(AppPalette p) => inkOn(jewelFill(p));

  /// Blue jewel control: sharp middle seam and lower inner highlight. Every
  /// overlay is reduced as necessary to keep the existing on-accent ink safe.
  static LinearGradient actionSheen(AppPalette p, Brightness mode) {
    Color safe(Color color, double alpha) {
      for (var v = alpha; v > 0; v -= .01) {
        final overlay = color.withValues(alpha: v);
        if (contrastRatio(p.onAccent, Color.alphaBlend(overlay, p.amber)) >= 4.5 &&
            contrastRatio(jewelInk(p), Color.alphaBlend(overlay, jewelFill(p))) >= 4.5) return overlay;
      }
      return color.withValues(alpha: 0);
    }
    final shine = _shine(p, mode);
    return LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: const [0, .12, .47, .50, .86, 1],
      colors: [safe(shine, .28), safe(shine, .17), safe(shine, .09), safe(p.deepWell, .18), safe(shine, .18), safe(shine, .28)]);
  }
  static LinearGradient actionGradient(AppPalette p, Brightness mode) {
    final sheen = actionSheen(p, mode);
    return LinearGradient(begin: sheen.begin, end: sheen.end, stops: sheen.stops,
      colors: [for (final c in sheen.colors) Color.alphaBlend(c, jewelFill(p))]);
  }

  /// The stripes are painted beneath the content, never across text and no
  /// backdrop filter or ticker is introduced. A static layer is repainted
  /// only on size/colour changes.
  static Widget texture(AppPalette p, Brightness mode, Widget child) => Stack(fit: StackFit.passthrough, children: [
    Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _AquaStripes(stripeInk(p, mode))))),
    child,
  ]);

  static Widget sky(AppPalette p, Brightness mode, Widget child) => DecoratedBox(
    decoration: BoxDecoration(gradient: skyGradient(p, mode)), child: texture(p, mode, child));
}

class _AquaStripes extends CustomPainter {
  const _AquaStripes(this.ink);
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = ink;
    for (var y = 0.0; y < size.height; y += AquaChrome.stripePeriod) {
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, AquaChrome.stripeThickness), paint);
    }
  }
  @override
  bool shouldRepaint(_AquaStripes oldDelegate) => oldDelegate.ink != ink;
}
