// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'accent_fit.dart';
import 'app_palette.dart';

/// Opaque, broad satin and restrained bevels. No pinstripes, glass or pulsing.
class OxygenChrome {
  const OxygenChrome._();
  static Color _mix(Color a, Color b, double f) => Color.lerp(a, b, f)!;
  static bool _reads(AppPalette p, Color c) => [p.textPrimary, p.textSecondary, p.textTertiary, p.amber].every((ink) => contrastRatio(ink, c) >= 4.5);
  static Color _safe(AppPalette p, Color base, Color goal, double amount) {
    for (var f = amount; f > 0; f -= .025) {
      final c = _mix(base, goal, f);
      if (_reads(p, c)) return c;
    }
    return base;
  }
  static final _cache = <(AppPalette, Brightness, Color), LinearGradient>{};
  static LinearGradient panelGradient(AppPalette p, Brightness mode, {Color? base}) {
    final requested = base ?? p.card;
    // Custom accent fitting checks the main palette grounds, not the
    // separate raised container. Bring an unsafe bevel base toward the
    // already fitted canvas before deriving any shadow/highlight stops.
    var fill = requested;
    if (!_reads(p, fill)) {
      for (var step = 1; step <= 40; step++) {
        final candidate = _mix(requested, p.background, step * .025);
        if (_reads(p, candidate)) {
          fill = candidate;
          break;
        }
      }
    }
    if (_cache.length >= 64) _cache.clear();
    return _cache.putIfAbsent((p, mode, requested), () {
      final dark = mode == Brightness.dark;
      final top = _safe(p, fill, dark ? p.textPrimary : p.card, dark ? .10 : .68);
      final bottom = _safe(p, fill, dark ? p.background : p.border, dark ? .20 : .18);
      return LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
        stops: const [0, .07, .46, .95, 1], colors: [top, top, fill, bottom, fill]);
    });
  }
  static LinearGradient skyGradient(AppPalette p, Brightness mode) {
    // Keep the actual rendered canvas within the weather contrast budget.
    final dark = mode == Brightness.dark;
    return LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: const [0, .24, 1], colors: [
      _mix(p.background, p.card, dark ? .10 : .65),
      p.background,
      _mix(p.background, dark ? p.deepWell : p.surface, dark ? .15 : .35),
    ]);
  }
  static Color edge(AppPalette p, Brightness mode) => _mix(p.border, p.background, mode == Brightness.dark ? .13 : .20);
  static Color plate(AppPalette p) => _safe(p, p.surface, p.amber, .16);
  static LinearGradient selectionGradient(AppPalette p, Brightness mode) {
    final base = _safe(p, p.surface, p.amber, .22);
    return panelGradient(p, mode, base: base);
  }
  static LinearGradient actionSheen(AppPalette p, Brightness mode) {
    Color safe(Color goal, double alpha) {
      for (var f = alpha; f > 0; f -= .01) {
        final c = goal.withValues(alpha: f);
        if (contrastRatio(p.onAccent, Color.alphaBlend(c, p.amber)) >= 4.5) return c;
      }
      return goal.withValues(alpha: 0);
    }
    return LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
      stops: const [0, .08, .48, 1], colors: [safe(p.textPrimary, .14), safe(p.textPrimary, .08), safe(p.textPrimary, .015), safe(p.deepWell, .12)]);
  }
  static LinearGradient actionGradient(AppPalette p, Brightness mode) {
    final g = actionSheen(p, mode);
    return LinearGradient(begin: g.begin, end: g.end, stops: g.stops,
      colors: [for (final c in g.colors) Color.alphaBlend(c, p.amber)]);
  }
  static Widget sky(AppPalette p, Brightness mode, Widget child) => DecoratedBox(
    decoration: BoxDecoration(gradient: skyGradient(p, mode)), child: child);
}
