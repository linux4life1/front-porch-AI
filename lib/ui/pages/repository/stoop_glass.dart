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
// The Stoop design core — "porch at dusk", matching hub.frontporchai.app.
// Every Stoop surface styles itself through these tokens and building blocks
// (palette constants live in AppColors, `stoop*` block): warm brown-black
// surfaces, amber lamplight, teal secondary, cream text, serif display
// headings. Amber = primary, teal = tags/links/GROUP, ember = danger/NSFW,
// dusk blue = ASSISTANT card mode. No purple, ever (hub rule). Light mode is
// the warm-daylight derivation.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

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

Color stoopBg0(BuildContext c) =>
    AppColors.resolve(c, AppColors.stoopBg0, AppColors.stoopBg0Light);
Color stoopBg1(BuildContext c) =>
    AppColors.resolve(c, AppColors.stoopBg1, AppColors.stoopBg1Light);
Color stoopCard(BuildContext c) =>
    AppColors.resolve(c, AppColors.stoopCard, AppColors.stoopCardLight);
Color stoopCard2(BuildContext c) =>
    AppColors.resolve(c, AppColors.stoopCard2, AppColors.stoopCard2Light);
Color stoopBorder(BuildContext c) =>
    AppColors.resolve(c, AppColors.stoopBorder, AppColors.stoopBorderLight);
Color stoopBorderHi(BuildContext c) =>
    AppColors.resolve(c, AppColors.stoopBorderHi, AppColors.stoopBorderHiLight);

Color stoopCream(BuildContext c) =>
    AppColors.resolve(c, AppColors.stoopCream, AppColors.stoopCreamLight);
Color stoopCream2(BuildContext c) =>
    AppColors.resolve(c, AppColors.stoopCream2, AppColors.stoopCream2Light);
Color stoopMute(BuildContext c) =>
    AppColors.resolve(c, AppColors.stoopMute, AppColors.stoopMuteLight);
Color stoopFaint(BuildContext c) =>
    AppColors.resolve(c, AppColors.stoopFaint, AppColors.stoopFaintLight);

Color stoopAmberText(BuildContext c) =>
    AppColors.resolve(c, AppColors.stoopAmberHi, AppColors.stoopAmberTextLight);

Color stoopEmberText(BuildContext c) => AppColors.resolve(
  c,
  AppColors.stoopEmberText,
  AppColors.stoopEmberTextLight,
);

Color stoopTealText(BuildContext c) =>
    AppColors.resolve(c, AppColors.stoopTealText, AppColors.stoopTealTextLight);

Color stoopDusk(BuildContext c) =>
    AppColors.resolve(c, AppColors.stoopDusk, AppColors.stoopDuskLight);

Color stoopAmberSoft(BuildContext c) =>
    AppColors.stoopAmber.withValues(alpha: 0.12);
Color stoopTealSoft(BuildContext c) =>
    AppColors.stoopTeal.withValues(alpha: 0.12);

const LinearGradient stoopAmberGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [AppColors.stoopAmberHi, AppColors.stoopAmber],
);

const LinearGradient stoopEmberGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [
    Color(0xFFF0925A), // theme-keep: Stoop ember button, fixed in every theme
    AppColors.stoopEmber,
  ],
);

LinearGradient stoopCardGradient(BuildContext c) => LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [stoopCard2(c), stoopCard(c)],
);

TextStyle stoopDisplay(
  BuildContext c, {
  double size = 20,
  FontWeight weight = FontWeight.w600,
  Color? color,
}) => GoogleFonts.fraunces(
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
  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: stoopFaint(c)),
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    counterText: counterText,
    filled: true,
    fillColor: stoopBg1(c),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    border: line(stoopBorderHi(c)),
    enabledBorder: line(stoopBorderHi(c)),
    focusedBorder: line(AppColors.stoopAmberDeep, 1.4),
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
    final (label, fg, bg, borderColor, gradient) = switch (kind) {
      StoopBadgeKind.pick => (
        '★ PICK',
        AppColors.stoopAmberInk,
        null,
        null,
        stoopAmberGradient,
      ),
      StoopBadgeKind.featured => (
        '✦ FEATURED',
        AppColors.stoopAmberInk,
        null,
        null,
        stoopAmberGradient,
      ),
      StoopBadgeKind.group => (
        'GROUP',
        AppColors.stoopTealText,
        const Color(0xBF06201B), // theme-keep: badge over cover art
        AppColors.stoopTeal.withValues(alpha: 0.45),
        null,
      ),
      StoopBadgeKind.world => (
        'WORLD',
        AppColors.stoopAmberHi,
        const Color(0xBF241502), // theme-keep: badge over cover art
        AppColors.stoopAmber.withValues(alpha: 0.45),
        null,
      ),
      StoopBadgeKind.climate => (
        'CLIMATE',
        AppColors.stoopTealText,
        const Color(0xBF06201B), // theme-keep: badge over cover art
        AppColors.stoopTeal.withValues(alpha: 0.45),
        null,
      ),
      StoopBadgeKind.lore => (
        'LORE',
        AppColors.stoopCream,
        const Color(0xBF1A1610), // theme-keep: badge over cover art
        AppColors.stoopBorderHi.withValues(alpha: 0.8),
        null,
      ),
      StoopBadgeKind.nsfw => (
        'NSFW',
        AppColors.stoopEmberText,
        const Color(0xBF2A0F04), // theme-keep: badge over cover art
        AppColors.stoopEmber.withValues(alpha: 0.5),
        null,
      ),
      StoopBadgeKind.assistant => (
        'ASSISTANT',
        AppColors.stoopDusk,
        const Color(0xBF0A1A26), // theme-keep: badge over cover art
        AppColors.stoopDusk.withValues(alpha: 0.45),
        null,
      ),
      StoopBadgeKind.scenario => (
        'SCENARIO',
        AppColors.stoopCream,
        const Color(0xBF1A1610), // theme-keep: badge over cover art
        AppColors.stoopBorderHi.withValues(alpha: 0.8),
        null,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        gradient: gradient,
        borderRadius: BorderRadius.circular(999),
        border: borderColor != null ? Border.all(color: borderColor) : null,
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
    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: stoopAmberGradient,
          borderRadius: BorderRadius.circular(9),
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: AppColors.stoopAmber.withValues(alpha: 0.25),
                    blurRadius: 18,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(9),
            onTap: enabled ? onPressed : null,
            child: Padding(
              padding: padding,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (busy)
                    const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.stoopAmberInk,
                      ),
                    )
                  else if (icon != null)
                    Icon(icon, size: 17, color: AppColors.stoopAmberInk),
                  if (busy || icon != null) const SizedBox(width: 7),
                  Text(
                    label,
                    style: const TextStyle(
                      color: AppColors.stoopAmberInk,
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
                    color: AppColors.stoopAmberHi,
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.stoopAmber.withValues(
                          alpha: 0.25 + 0.3 * v,
                        ),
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
