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
// Shared Stoop styles follow the active app palette, including over cover art.

import 'package:flutter/material.dart';

import 'package:front_porch_ai/models/card_mode.dart';
import 'package:front_porch_ai/services/macro_resolver.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';

final MacroResolver _stoopMacros = MacroResolver();

String stoopResolveMacros(String text, String charName) {
  if (text.isEmpty || !text.contains('{')) return text;
  return _stoopMacros.resolve(
    text,
    MacroContext(userName: 'You', characterName: charName),
  );
}

String? stoopTokenLabel(int? tokens) {
  if (tokens == null || tokens <= 0) return null;
  if (tokens < 1000) return '$tokens';
  final s = (tokens / 1000).toStringAsFixed(1);
  return '${s.endsWith('.0') ? s.substring(0, s.length - 2) : s}k';
}

Color stoopBg0(BuildContext c) => AppColors.backgroundOf(c);
Color stoopBg1(BuildContext c) => AppColors.surfaceOf(c);
Color stoopCard(BuildContext c) => AppColors.cardOf(c);
Color stoopCard2(BuildContext c) => AppColors.surfaceContainerOf(c);
Color stoopBorder(BuildContext c) => AppColors.borderOf(c);
Color stoopBorderHi(BuildContext c) => Color.alphaBlend(
  AppColors.textPrimary(c).withValues(alpha: 0.14),
  stoopBorder(c),
);

Color stoopCream(BuildContext c) => AppColors.textPrimary(c);
Color stoopCream2(BuildContext c) => AppColors.textSecondary(c);
Color stoopMute(BuildContext c) => AppColors.slateMutedOf(c);
Color stoopFaint(BuildContext c) => AppColors.textTertiary(c);
Color stoopAmberText(BuildContext c) => AppColors.formAccentOf(c);
Color stoopEmberText(BuildContext c) => Theme.of(c).colorScheme.error;
Color stoopTealText(BuildContext c) => AppColors.journalAccentOf(c);
Color stoopDusk(BuildContext c) => AppColors.frostAccentOf(c);

Color stoopAmberSoft(BuildContext c) =>
    stoopAmberText(c).withValues(alpha: 0.12);
Color stoopTealSoft(BuildContext c) => stoopTealText(c).withValues(alpha: 0.12);

LinearGradient stoopCardGradient(BuildContext c) {
  final p = AppPalette.of(c);
  final mode = Theme.of(c).brightness;
  return switch (ThemeChrome.of(c)) {
    AppChrome.oxygen => OxygenChrome.panelGradient(p, mode, base: p.card),
    AppChrome.aqua => AquaChrome.panelGradient(p, mode, base: p.card),
    AppChrome.aero => AeroChrome.panelGradient(p, mode, base: p.card),
    AppChrome.flat => LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [p.surfaceContainer, p.card],
    ),
  };
}

/// Custom controls need the same finish and matching foreground as native
/// buttons. Oxygen distinguishes a selected segment from a primary action.
Color stoopActionInk(BuildContext c, {bool segment = false}) {
  final p = AppPalette.of(c);
  if (ThemeChrome.isAqua(c)) return AquaChrome.jewelInk(p);
  if (segment && ThemeChrome.isOxygen(c)) return p.textPrimary;
  return p.onAccent;
}

BorderRadius stoopControlRadius(BuildContext c, {double flat = 9}) =>
    AppCorners.of(c).circular(switch (ThemeChrome.of(c)) {
      AppChrome.oxygen => 7,
      AppChrome.aqua => 22,
      _ => flat,
    });

BoxDecoration stoopControl(
  BuildContext c, {
  bool active = false,
  bool segment = false,
  double flatRadius = 9,
}) {
  final p = AppPalette.of(c);
  final mode = Theme.of(c).brightness;
  final gradient = switch (ThemeChrome.of(c)) {
    AppChrome.oxygen when !active => OxygenChrome.panelGradient(
      p,
      mode,
      base: p.surfaceContainer,
    ),
    AppChrome.oxygen when segment => OxygenChrome.selectionGradient(p, mode),
    AppChrome.oxygen => OxygenChrome.actionGradient(p, mode),
    AppChrome.aqua =>
      active
          ? AquaChrome.actionGradient(p, mode)
          : AquaChrome.neutralGradient(p, mode),
    AppChrome.aero when active => AeroChrome.actionGradient(p, mode),
    AppChrome.aero => AeroChrome.panelGradient(
      p,
      mode,
      base: p.surfaceContainer,
    ),
    AppChrome.flat => null,
  };
  final embossed = ThemeChrome.isEmbossed(c);
  return BoxDecoration(
    color: gradient == null ? (active ? p.formAccent : p.surface) : null,
    gradient: gradient,
    borderRadius: stoopControlRadius(c, flat: flatRadius),
    border: embossed
        ? Border.all(color: active && segment ? p.amber : ThemeChrome.edge(c))
        : active
        ? null
        : Border.all(color: stoopBorderHi(c)),
    boxShadow: embossed
        ? [
            BoxShadow(
              color: ThemeChrome.edge(c).withValues(alpha: .35),
              blurRadius: 2,
              offset: const Offset(0, 1),
            ),
          ]
        : null,
  );
}

ButtonStyle stoopSecondaryButton(BuildContext c) =>
    ThemeChrome.neutralButtonStyle(c) ??
    OutlinedButton.styleFrom(
      foregroundColor: stoopCream2(c),
      side: BorderSide(color: stoopBorderHi(c)),
    );

TabBar stoopTabs(
  BuildContext c, {
  TabController? controller,
  required List<Widget> tabs,
}) {
  final embossed = ThemeChrome.isEmbossed(c);
  return TabBar(
    controller: controller,
    labelColor: embossed ? stoopActionInk(c, segment: true) : stoopAmberText(c),
    unselectedLabelColor: stoopMute(c),
    indicator: embossed ? stoopControl(c, active: true, segment: true) : null,
    indicatorSize: embossed ? TabBarIndicatorSize.tab : null,
    indicatorPadding: embossed
        ? const EdgeInsets.symmetric(horizontal: 6, vertical: 7)
        : EdgeInsets.zero,
    indicatorColor: stoopAmberText(c),
    dividerColor: stoopBorder(c).withValues(alpha: 0),
    labelStyle: const TextStyle(fontWeight: FontWeight.w600),
    tabs: tabs,
  );
}

TextStyle stoopDisplay(
  BuildContext c, {
  double size = 20,
  FontWeight weight = FontWeight.w600,
  Color? color,
}) => Theme.of(c).textTheme.titleLarge!.copyWith(
  fontSize: size,
  fontWeight: weight,
  letterSpacing: -0.3,
  height: 1.16,
  color: color ?? stoopCream(c),
);

BoxDecoration stoopPanel(
  BuildContext c, {
  double radius = 14,
  bool hi = false,
}) => BoxDecoration(
  gradient: stoopCardGradient(c),
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(color: hi ? stoopBorderHi(c) : stoopBorder(c)),
  boxShadow: const [
    BoxShadow(color: InkColors.shadow, blurRadius: 30, offset: Offset(0, 10)),
  ],
);

InputDecoration stoopInput(
  BuildContext c,
  String hint, {
  Widget? prefixIcon,
  Widget? suffixIcon,
  String? counterText,
}) {
  OutlineInputBorder line(Color color, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(9),
    borderSide: BorderSide(color: color, width: w),
  );
  final embossed = ThemeChrome.isEmbossed(c);
  final border = embossed ? ThemeChrome.fieldBorder(c) : line(stoopBorderHi(c));
  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: stoopFaint(c)),
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    counterText: counterText,
    filled: true,
    fillColor: embossed ? stoopCard(c) : stoopBg1(c),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    border: border,
    enabledBorder: border,
    focusedBorder: embossed
        ? ThemeChrome.fieldBorder(c, focused: true)
        : line(stoopAmberText(c), 1.4),
  );
}

enum StoopBadgeKind {
  pick,
  featured,
  group,
  world,
  climate,
  lore,
  nsfw,
  assistant,
  scenario,
}

/// The Stoop-side mirror of CardMode, derived from the raw card payload's
/// `extensions.front_porch_card_mode` block (Bot cards, PR #759). Defensive by
/// design: the mixed fleet must never crash on a malformed block, and anything
/// unknown reads as an ordinary character.
CardMode? stoopCardModeOf(Map<String, dynamic>? card) {
  final extensions = card?['extensions'];
  if (extensions is! Map) return null;
  final mode = extensions[cardModeExtension];
  if (mode is! Map || mode['version'] != 1) return null;
  return switch (mode['kind']) {
    'bot' => CardMode.bot,
    'scenario' => CardMode.scenario,
    _ => null,
  };
}

/// The server-derived `cardMode` field (list + detail rows) to a badge kind.
/// Defensive vocabulary: anything but the two known kinds reads as no badge,
/// so an older or renamed server value degrades to today's plain tile.
StoopBadgeKind? stoopModeBadgeKind(String? cardMode) => switch (cardMode) {
  'bot' => StoopBadgeKind.assistant,
  'scenario' => StoopBadgeKind.scenario,
  _ => null,
};

List<Widget> stoopWorldKindBadges({required bool climateEnabled}) => [
  const StoopBadge(StoopBadgeKind.world),
  StoopBadge(climateEnabled ? StoopBadgeKind.climate : StoopBadgeKind.lore),
];

class StoopBadge extends StatelessWidget {
  final StoopBadgeKind kind;
  const StoopBadge(this.kind, {super.key});

  @override
  Widget build(BuildContext context) {
    final (label, fg) = switch (kind) {
      StoopBadgeKind.pick => ('★ PICK', AppColors.onAccentOf(context)),
      StoopBadgeKind.featured => ('✦ FEATURED', AppColors.onAccentOf(context)),
      StoopBadgeKind.group => ('GROUP', stoopTealText(context)),
      StoopBadgeKind.world => ('WORLD', stoopAmberText(context)),
      StoopBadgeKind.climate => ('CLIMATE', stoopTealText(context)),
      StoopBadgeKind.lore => ('LORE', stoopCream(context)),
      StoopBadgeKind.nsfw => ('NSFW', stoopEmberText(context)),
      StoopBadgeKind.assistant => ('ASSISTANT', stoopDusk(context)),
      StoopBadgeKind.scenario => ('SCENARIO', stoopCream(context)),
    };
    final filled =
        kind == StoopBadgeKind.pick || kind == StoopBadgeKind.featured;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: filled ? stoopAmberText(context) : stoopCard(context),
        borderRadius: BorderRadius.circular(999),
        border: filled ? null : Border.all(color: fg.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

class StoopAmberButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool busy;
  final EdgeInsetsGeometry padding;
  const StoopAmberButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.busy = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !busy;
    final ink = stoopActionInk(context);
    final decoration = stoopControl(context, active: true);
    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: DecoratedBox(
        decoration: decoration,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: stoopControlRadius(context),
            onTap: enabled ? onPressed : null,
            child: Padding(
              padding: padding,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (busy)
                    SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: ink,
                      ),
                    )
                  else if (icon != null)
                    Icon(icon, size: 17, color: ink),
                  if (busy || icon != null) const SizedBox(width: 7),
                  Text(
                    label,
                    style: TextStyle(
                      color: ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class StoopLamp extends StatefulWidget {
  final String? caption;
  const StoopLamp({super.key, this.caption});

  @override
  State<StoopLamp> createState() => _StoopLampState();
}

class _StoopLampState extends State<StoopLamp>
    with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _t,
            builder: (context, _) {
              final v = Curves.easeInOut.transform(_t.value);
              return Opacity(
                opacity: 0.45 + 0.55 * v,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.formAccentOf(context),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.formAccentOf(context)
                            .withValues(alpha: 0.25 + 0.3 * v),
                        blurRadius: 18,
                        spreadRadius: 5,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          if (widget.caption != null) ...[
            const SizedBox(height: 16),
            Text(widget.caption!, style: TextStyle(color: stoopMute(context))),
          ],
        ],
      ),
    );
  }
}

Widget stoopEmpty(
  BuildContext context, {
  required String glyph,
  required String title,
  String? body,
  Widget? action,
}) {
  return Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 54),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(glyph, style: const TextStyle(fontSize: 34)),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: stoopCream2(context),
              fontWeight: FontWeight.w600,
              fontSize: 16,
            ),
          ),
          if (body != null) ...[
            const SizedBox(height: 6),
            Text(
              body,
              textAlign: TextAlign.center,
              style: TextStyle(color: stoopMute(context), height: 1.5),
            ),
          ],
          if (action != null) ...[const SizedBox(height: 16), action],
        ],
      ),
    ),
  );
}
