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
import 'studio_colors.dart';

@immutable
class CreatorPalette extends ThemeExtension<CreatorPalette> {
  const CreatorPalette({
    required this.bg,
    required this.side,
    required this.card,
    required this.raise,
    required this.fieldFill,
    required this.fieldBorder,
    required this.line,
    required this.ink,
    required this.prose,
    required this.muted,
    required this.faint,
    required this.label,
    required this.iconAccent,
    required this.amber,
    required this.amberInk,
    required this.chipSelectedFill,
    required this.chipSelectedInk,
    required this.bad,
    required this.ok,
    required this.warn,
  });

  final Color bg;

  final Color side;

  final Color card;

  final Color raise;

  final Color fieldFill;

  final Color fieldBorder;

  final Color line;

  final Color ink;

  final Color prose;

  final Color muted;

  final Color faint;

  final Color label;

  final Color iconAccent;

  final Color amber;

  final Color amberInk;

  final Color chipSelectedFill;

  final Color chipSelectedInk;

  final Color bad;

  final Color ok;

  final Color warn;

  static CreatorPalette? maybeOf(BuildContext context) => Theme.of(context).extension<CreatorPalette>();

  static CreatorPalette of(BuildContext context) => maybeOf(context) ?? CreatorPalette.app(context);

  factory CreatorPalette.studio(BuildContext context) => CreatorPalette(
    bg: StudioColors.bgOf(context),
    side: StudioColors.sideOf(context),
    card: StudioColors.cardOf(context),
    raise: StudioColors.raiseOf(context),
    fieldFill: StudioColors.bgOf(context),
    fieldBorder: StudioColors.lineOf(context),
    line: StudioColors.lineOf(context),
    ink: StudioColors.inkOf(context),
    prose: StudioColors.proseOf(context),
    muted: StudioColors.mutedOf(context),
    faint: StudioColors.faintOf(context),
    label: StudioColors.mutedOf(context),
    iconAccent: StudioColors.amberOf(context),
    amber: StudioColors.amberOf(context),
    amberInk: StudioColors.amberInkOf(context),
    chipSelectedFill: StudioColors.amberOf(context),
    chipSelectedInk: StudioColors.amberInkOf(context),
    bad: StudioColors.badOf(context),
    ok: StudioColors.tealOf(context),
    warn: StudioColors.honeyOf(context),
  );

  factory CreatorPalette.app(BuildContext context) => CreatorPalette(
    bg: AppColors.backgroundOf(context),
    side: AppColors.surfaceOf(context),
    card: AppColors.cardOf(context),
    raise: AppColors.surfaceContainerOf(context),
    fieldFill: AppColors.surfaceContainerOf(context),
    fieldBorder: AppColors.borderOf(context),
    line: AppColors.borderOf(context),
    ink: AppColors.textPrimary(context),
    prose: AppColors.textSecondary(context),
    muted: AppColors.textTertiary(context),
    faint: AppColors.textTertiary(context),
    label: AppColors.textPrimary(context),
    iconAccent: AppColors.resolve(context, Colors.amberAccent, Colors.amber.shade700),
    amber: AppColors.porchAmberOf(context),
    amberInk: AppColors.onChaosAccent,
    chipSelectedFill: AppColors.porchAmberOf(context),
    chipSelectedInk: AppColors.resolve(context, Colors.white, Colors.black87),
    bad: AppColors.negativeAccentOf(context),
    ok: Colors.green.shade300,
    warn: Colors.orange.shade300,
  );

  TextStyle get labelStyle => TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.4, color: label);

  @override
  CreatorPalette copyWith({
    Color? bg,
    Color? side,
    Color? card,
    Color? raise,
    Color? fieldFill,
    Color? fieldBorder,
    Color? line,
    Color? ink,
    Color? prose,
    Color? muted,
    Color? faint,
    Color? label,
    Color? iconAccent,
    Color? amber,
    Color? amberInk,
    Color? chipSelectedFill,
    Color? chipSelectedInk,
    Color? bad,
    Color? ok,
    Color? warn,
  }) => CreatorPalette(
    bg: bg ?? this.bg,
    side: side ?? this.side,
    card: card ?? this.card,
    raise: raise ?? this.raise,
    fieldFill: fieldFill ?? this.fieldFill,
    fieldBorder: fieldBorder ?? this.fieldBorder,
    line: line ?? this.line,
    ink: ink ?? this.ink,
    prose: prose ?? this.prose,
    muted: muted ?? this.muted,
    faint: faint ?? this.faint,
    label: label ?? this.label,
    iconAccent: iconAccent ?? this.iconAccent,
    amber: amber ?? this.amber,
    amberInk: amberInk ?? this.amberInk,
    chipSelectedFill: chipSelectedFill ?? this.chipSelectedFill,
    chipSelectedInk: chipSelectedInk ?? this.chipSelectedInk,
    bad: bad ?? this.bad,
    ok: ok ?? this.ok,
    warn: warn ?? this.warn,
  );

  @override
  CreatorPalette lerp(CreatorPalette? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return CreatorPalette(
      bg: mix(bg, other.bg),
      side: mix(side, other.side),
      card: mix(card, other.card),
      raise: mix(raise, other.raise),
      fieldFill: mix(fieldFill, other.fieldFill),
      fieldBorder: mix(fieldBorder, other.fieldBorder),
      line: mix(line, other.line),
      ink: mix(ink, other.ink),
      prose: mix(prose, other.prose),
      muted: mix(muted, other.muted),
      faint: mix(faint, other.faint),
      label: mix(label, other.label),
      iconAccent: mix(iconAccent, other.iconAccent),
      amber: mix(amber, other.amber),
      amberInk: mix(amberInk, other.amberInk),
      chipSelectedFill: mix(chipSelectedFill, other.chipSelectedFill),
      chipSelectedInk: mix(chipSelectedInk, other.chipSelectedInk),
      bad: mix(bad, other.bad),
      ok: mix(ok, other.ok),
      warn: mix(warn, other.warn),
    );
  }
}

extension CreatorPaletteLookup on BuildContext {
  CreatorPalette? get creatorPalette => CreatorPalette.maybeOf(this);
}
