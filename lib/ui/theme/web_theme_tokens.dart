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

import 'app_colors.dart';
import 'aero_chrome.dart';
import 'aqua_chrome.dart';
import 'oxygen_chrome.dart';
import 'app_palette.dart';
import 'studio_colors.dart';

class WebThemeTokens {
  WebThemeTokens._();

  static Map<String, Object> wire(AppThemePalettes palettes, {required bool isDark}) => {
    'mode': isDark ? 'dark' : 'light',
    if (palettes.chrome != AppChrome.flat) 'chrome': palettes.chrome.name,
    'dark': {
      ...resolve(palettes.dark, Brightness.dark),
      if (palettes.chrome == AppChrome.aero) ...aero(palettes.dark, Brightness.dark),
      if (palettes.chrome == AppChrome.aqua) ...aqua(palettes.dark, Brightness.dark),
      if (palettes.chrome == AppChrome.oxygen) ...oxygen(palettes.dark, Brightness.dark),
    },
    'light': {
      ...resolve(palettes.light, Brightness.light),
      if (palettes.chrome == AppChrome.aero) ...aero(palettes.light, Brightness.light),
      if (palettes.chrome == AppChrome.aqua) ...aqua(palettes.light, Brightness.light),
      if (palettes.chrome == AppChrome.oxygen) ...oxygen(palettes.light, Brightness.light),
    },
  };

  /// Native geometry and gradient stops are the wire source of truth.
  static Map<String, String> aero(AppPalette p, Brightness brightness) {
    String gradient(LinearGradient g, String direction) =>
        'linear-gradient($direction, ${[for (var i = 0; i < g.colors.length; i++) '${css(g.colors[i])} ${(g.stops![i] * 100).toStringAsFixed(2)}%'].join(', ')})';
    final ink = AeroChrome.skylineInk(p, brightness);
    final lights = AeroChrome.windowInk(p, brightness);
    final skyline =
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 1000" preserveAspectRatio="none">'
        '<defs><filter id="soft"><feGaussianBlur stdDeviation="1.3"/></filter></defs><g filter="url(#soft)"><g fill="${css(ink.withValues(alpha: 1))}" fill-opacity="${ink.a}">'
        '${AeroChrome.towers.map((t) => '<rect x="${(t.$1 * 1000).round()}" y="${(t.$2 * 1000).round()}" width="${(t.$3 * 1000).round()}" height="${((1 - t.$2) * 1000).round()}"/>').join()}'
        '</g><g fill="${css(lights.withValues(alpha: 1))}" fill-opacity="${lights.a}">'
        '${AeroChrome.windows.map((t) => '<rect x="${(t.$1 * 1000).round()}" y="${(t.$2 * 1000).round()}" width="${(t.$3 * 1000).round()}" height="${(t.$4 * 1000).round()}" rx="1"/>').join()}'
        '</g></g></svg>';
    return {
      'aero-card': gradient(AeroChrome.panelGradient(p, brightness, base: p.card), 'to bottom'),
      'aero-surface': gradient(AeroChrome.panelGradient(p, brightness, base: p.surface), 'to bottom'),
      'aero-container': gradient(AeroChrome.panelGradient(p, brightness, base: p.surfaceContainer), 'to bottom'),
      'aero-sky': gradient(AeroChrome.skyGradient(p, brightness), 'to bottom'),
      'aero-skyline': 'url("data:image/svg+xml,${Uri.encodeComponent(skyline)}")',
      'aero-sheen': gradient(AeroChrome.actionSheen(p, brightness), 'to bottom'),
      'aero-action': gradient(AeroChrome.actionGradient(p, brightness), 'to bottom'),
      'aero-edge': css(AeroChrome.edge(p, brightness)),
      'on-accent': css(p.onAccent),
      // Unpinned text must follow the same mode-specific bubble ink as native.
      // The web's inline custom chat colours still override these root tokens.
      'chat-user-text': css(p.chat.userText),
      'chat-ai-text': css(p.chat.aiText),
    };
  }

  /// Aqua shares the exact original native stops and stripe geometry, with
  /// compact CSS tokens rather than a bitmap or SVG wallpaper.
  static Map<String, String> aqua(AppPalette p, Brightness brightness) {
    String gradient(LinearGradient g) =>
        'linear-gradient(to bottom, ${[for (var i = 0; i < g.colors.length; i++) '${css(g.colors[i])} ${(g.stops![i] * 100).toStringAsFixed(2)}%'].join(', ')})';
    final stripe = css(AquaChrome.stripeInk(p, brightness));
    final width = AquaChrome.stripeThickness;
    final period = AquaChrome.stripePeriod;
    return {
      'aqua-sky': gradient(AquaChrome.skyGradient(p, brightness)),
      'aqua-stripes': 'repeating-linear-gradient(to bottom, $stripe 0px, $stripe ${width}px, transparent ${width}px, transparent ${period}px)',
      'aqua-card': gradient(AquaChrome.panelGradient(p, brightness, base: p.card)),
      'aqua-surface': gradient(AquaChrome.metalGradient(p, brightness, base: p.surface)),
      'aqua-container': gradient(AquaChrome.metalGradient(p, brightness, base: p.surfaceContainer)),
      'aqua-control': gradient(AquaChrome.neutralGradient(p, brightness)),
      'aqua-sheen': gradient(AquaChrome.actionSheen(p, brightness)),
      'aqua-action': gradient(AquaChrome.actionGradient(p, brightness)),
      'aqua-jewel-ink': css(AquaChrome.jewelInk(p)),
      'aqua-edge': css(AquaChrome.edge(p, brightness)),
      'on-accent': css(p.onAccent),
      'chat-user-text': css(p.chat.userText),
      'chat-ai-text': css(p.chat.aiText),
    };
  }

  static Map<String, String> oxygen(AppPalette p, Brightness brightness) {
    String gradient(LinearGradient g) =>
        'linear-gradient(to bottom, ${[for (var i = 0; i < g.colors.length; i++) '${css(g.colors[i])} ${(g.stops![i] * 100).toStringAsFixed(2)}%'].join(', ')})';
    return {
      'oxygen-sky': gradient(OxygenChrome.skyGradient(p, brightness)),
      'oxygen-card': gradient(OxygenChrome.panelGradient(p, brightness, base: p.card)),
      'oxygen-surface': gradient(OxygenChrome.panelGradient(p, brightness, base: p.surface)),
      'oxygen-control': gradient(OxygenChrome.panelGradient(p, brightness, base: p.surfaceContainer)),
      'oxygen-selection': gradient(OxygenChrome.selectionGradient(p, brightness)),
      'oxygen-action': gradient(OxygenChrome.actionGradient(p, brightness)),
      'oxygen-edge': css(OxygenChrome.edge(p, brightness)),
      'oxygen-plate': css(OxygenChrome.plate(p)),
      'on-accent': css(p.onAccent),
      'chat-user-text': css(p.chat.userText),
      'chat-ai-text': css(p.chat.aiText),
    };
  }

  static Map<String, String> resolve(AppPalette p, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    Color pick(Color d, Color l) => dark ? d : l;
    final wash = dark ? Colors.white : Colors.black;
    final colors = <String, Color>{
      'bg': p.background,
      'surface': p.surface,
      'surface-2': p.surfaceContainer,
      'card': p.card,
      'border': p.border,
      'text': p.textPrimary,
      'muted': p.textSecondary,
      'faint': p.textTertiary,
      'text-strong': pick(Colors.white.withValues(alpha: 0.87), Colors.black87),
      'porch-terracotta': p.terracotta,
      'porch-honey': p.honey,
      'porch-amber': p.amber,
      'on-accent': pick(AppColors.onChaosAccent, Colors.white),
      'accent-ink': Colors.white,
      'sparkle': pick(Colors.amberAccent, const Color(0xFF92400E)),
      'user-bubble': p.chat.userBubble,
      'ai-bubble': p.chat.aiBubble,
      'dialogue': p.chat.dialogue,
      'action': p.chat.action,
      'danger': pick(AppColors.logError, const Color(0xFFB71C1C)),
      'ok': pick(Colors.greenAccent, const Color(0xFF1B5E20)),
      'logwarn': pick(const Color(0xFFF0C000), const Color(0xFF92400E)),
      'accent-amber': pick(Colors.amber, const Color(0xFF92400E)),
      'tag-text': pick(const Color(0xFFF0D492), p.honey),
      'group-accent-bright': pick(const Color(0xFFF0B195), p.terracotta),
      'bond-high': pick(AppColors.bondHigh, AppColors.bondHighLight),
      'bond-mid': pick(AppColors.bondMid, AppColors.bondMidLight),
      'bond-low': pick(AppColors.bondLow, AppColors.bondLowLight),
      'bond-neg': pick(AppColors.bondNeg, AppColors.bondNegLight),
      'guest-bg': pick(Colors.pinkAccent, AppColors.relationshipAccentLight).withValues(alpha: 0.9),
      'wash': wash,
      'scrim-ink': Colors.black,
      'image-ink': Colors.white,
      'image-scrim': AppColors.background,
      'info': pick(const Color(0xFF3B82F6), const Color(0xFF1D4ED8)),
      'warn': pick(Colors.amber, const Color(0xFF92400E)),
      'alert': pick(AppColors.alertRed, AppColors.alertRedLight),
      'quote-ink': pick(Colors.amberAccent, const Color(0xFF92400E)),
      'narration-ink': pick(AppColors.action, AppColors.actionLight),
      'growth-habit': pick(const Color(0xFF9EC97F), const Color(0xFF3F6212)),
      'growth-archive': pick(const Color(0xFF7E8798), const Color(0xFF5F6675)),
      'bogey': pick(const Color(0xFFB79BE0), const Color(0xFF7B4FB8)),
      'chip-well': pick(Colors.transparent, p.card),
      'growth-scar': pick(const Color(0xFFD99AA6), const Color(0xFF9D174D)),
      ..._realism(pick),
      ..._studio(p),
      ..._kobold(p, dark, wash),
    };
    return {for (final e in colors.entries) e.key: css(e.value)};
  }

  static Map<String, Color> _realism(Color Function(Color, Color) pick) => {
    'need-hunger': pick(Colors.orangeAccent, const Color(0xFFA03C08)),
    'need-bladder': pick(Colors.lightBlueAccent, const Color(0xFF075985)),
    'need-energy': pick(const Color(0xFFD97706), const Color(0xFF92400E)),
    'need-social': pick(Colors.pinkAccent, const Color(0xFF9D174D)),
    'need-fun': pick(Colors.deepPurpleAccent, const Color(0xFF6D28D9)),
    'need-hygiene': pick(Colors.cyanAccent, const Color(0xFF155E75)),
    'need-comfort': pick(Colors.greenAccent, const Color(0xFF1B5E20)),
    'need-other': pick(Colors.grey, const Color(0xFF575757)),
    'bond-up': pick(Colors.pinkAccent, const Color(0xFF9D174D)),
    'bond-down': pick(Colors.redAccent, const Color(0xFFB71C1C)),
    'negative-accent': pick(AppColors.negativeAccent, AppColors.negativeAccentLight),
    'trust-up': pick(AppColors.bondMid, const Color(0xFF1D4ED8)),
    'trust-down': pick(Colors.deepPurpleAccent, const Color(0xFF6D28D9)),
    'lust-up': pick(Colors.deepOrangeAccent, const Color(0xFFA3330F)),
    'lust-down': pick(Colors.lightBlueAccent, const Color(0xFF075985)),
    'lust-accent': pick(AppColors.lustAccent, AppColors.lustAccentLight),
    'lust-deep': pick(AppColors.lustDeep, AppColors.lustDeepLight),
    'frost-accent': pick(AppColors.frostAccent, AppColors.frostAccentLight),
  };

  static Map<String, Color> _studio(AppPalette p) => {
    'studio-bg': p.background,
    'studio-side': p.surface,
    'studio-card': p.studioCard,
    'studio-raise': p.studioRaise,
    'studio-line': p.border,
    'studio-line-strong': p.studioLineStrong,
    'studio-scrim': StudioColors.scrim,
    'studio-ink': p.ink,
    'studio-muted': p.muted,
    'studio-faint': p.faint,
    'studio-prose': p.studioProse,
    'studio-amber': p.amber,
    'studio-honey': p.honey,
    'studio-terra': p.terracotta,
    'studio-teal': p.studioTeal,
    'studio-bad': p.studioBad,
    'studio-amber-ink': p.studioAmberInk,
    'studio-avatar-from': p.studioCard,
    'studio-cover-from': p.studioRaise,
  };

  static Map<String, Color> _kobold(AppPalette p, bool dark, Color wash) {
    T pick<T>(T d, T l) => dark ? d : l;
    return {
      'kc-card': p.card,
      'kc-inset': p.insetPanel,
      'kc-sunken': p.sunken,
      'kc-ink': p.ink,
      'kc-muted': p.muted,
      'kc-faint': p.faint,
      'kc-amber': p.amber,
      'kc-amber-solid': p.formAccent,
      'kc-on-amber': AppColors.onPorchAmber,
      'kc-honey': p.honey,
      'kc-teal': p.sage,
      'kc-on-teal': AppColors.onJournalAccent,
      'kc-red': pick(AppColors.alertRed, AppColors.alertRedLight),
      'kc-line': wash.withValues(alpha: pick(0.1, 0.09)),
      'kc-line-strong': wash.withValues(alpha: pick(0.12, 0.11)),
    };
  }

  static String css(Color c) {
    final argb = c.toARGB32();
    final r = (argb >> 16) & 0xFF, g = (argb >> 8) & 0xFF, b = argb & 0xFF;
    final a = (argb >> 24) & 0xFF;
    if (a == 0xFF) {
      String hex(int v) => v.toRadixString(16).padLeft(2, '0');
      return '#${hex(r)}${hex(g)}${hex(b)}';
    }
    final alpha = double.parse((a / 255).toStringAsFixed(3));
    return 'rgba($r, $g, $b, $alpha)';
  }
}
