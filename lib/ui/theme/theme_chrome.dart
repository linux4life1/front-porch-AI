// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'app_palette.dart';
import 'aero_chrome.dart';
import 'aqua_chrome.dart';
import 'app_corners.dart';

/// Dispatch only appearance; flat and Aero retain their original rendering.
class ThemeChrome {
  const ThemeChrome._();
  static AppChrome of(BuildContext context) => Theme.of(context).extension<AppThemePalettes>()?.chrome ?? AppChrome.flat;
  static bool enabled(BuildContext context) => of(context) != AppChrome.flat;
  static bool isAqua(BuildContext context) => of(context) == AppChrome.aqua;
  static bool isAero(BuildContext context) => of(context) == AppChrome.aero;

  static BoxDecoration panel(BuildContext context, {Color? base, BorderRadiusGeometry? radius, BoxBorder? border}) => isAqua(context)
      ? BoxDecoration(gradient: _aquaPanel(context, base), borderRadius: radius, border: border)
      : AeroChrome.panel(context, base: base, radius: radius, border: border);

  static LinearGradient _aquaPanel(BuildContext context, Color? base) {
    final p = AppPalette.of(context);
    final mode = Theme.of(context).brightness;
    return base == p.surface || base == p.surfaceContainer
        ? AquaChrome.metalGradient(p, mode, base: base)
        : AquaChrome.panelGradient(p, mode, base: base);
  }

  static OutlineInputBorder fieldBorder(BuildContext context, {bool focused = false}) => OutlineInputBorder(
    borderRadius: AppCorners.of(context).circular(20),
    borderSide: BorderSide(color: focused ? AppPalette.of(context).amber : edge(context), width: focused ? 1.5 : 1),
  );

  static Color edge(BuildContext context) => isAqua(context)
      ? AquaChrome.edge(AppPalette.of(context), Theme.of(context).brightness)
      : AeroChrome.edge(AppPalette.of(context), Theme.of(context).brightness);

  static Widget paneFill(BuildContext context, Widget child, {Color? base}) => isAqua(context) ? Ink(decoration: panel(context, base: base), child: child) : AeroChrome.paneFill(context, child, base: base);
  static Widget frostPane(BuildContext context, Widget child) => AeroChrome.frostPane(context, child);

  static Widget sky(BuildContext context, Widget child) => isAqua(context)
      ? AquaChrome.sky(AppPalette.of(context), Theme.of(context).brightness, child)
      : AeroChrome.sky(context, child);

  static Widget texture(BuildContext context, Widget child) => isAqua(context)
      ? AquaChrome.texture(AppPalette.of(context), Theme.of(context).brightness, child)
      : child;

  static ButtonStyle? neutralButtonStyle(BuildContext context) {
    if (!isAqua(context)) return null;
    final p = AppPalette.of(context);
    return ButtonStyle(
      shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: AppCorners.of(context).circular(20))),
      backgroundColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.disabled) ? Colors.transparent : p.surfaceContainer),
      side: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.disabled) ? BorderSide.none : BorderSide(color: p.border)),
      foregroundColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.disabled) ? null : p.textPrimary),
      backgroundBuilder: (context, states, child) => states.contains(WidgetState.disabled)
          ? child ?? const SizedBox.shrink()
          : DecoratedBox(decoration: BoxDecoration(gradient: AquaChrome.neutralGradient(p, Theme.of(context).brightness)), child: child),
    );
  }

  static Widget toolbar(BuildContext context, Widget child) {
    final style = neutralButtonStyle(context);
    return style == null ? child : DecoratedBox(
      decoration: BoxDecoration(gradient: AquaChrome.metalGradient(AppPalette.of(context), Theme.of(context).brightness), border: Border(bottom: BorderSide(color: edge(context)))),
      child: IconButtonTheme(data: IconButtonThemeData(style: style), child: child),
    );
  }

  static Widget header(BuildContext context, Color base) => DecoratedBox(
    decoration: panel(context, base: base), child: isAqua(context) ? texture(context, const SizedBox.expand()) : null);
}
