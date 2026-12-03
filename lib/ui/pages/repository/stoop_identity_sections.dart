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

import 'package:front_porch_ai/models/character/trait_kit.dart';
import 'package:front_porch_ai/services/chat/birthday.dart';
import 'package:front_porch_ai/services/chat/chat.dart' show Pockets;
import 'package:front_porch_ai/ui/pages/repository/repository.dart' show StoopCollapsible;
import 'package:front_porch_ai/ui/pages/repository/stoop_glass.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

const _maxStoopPhrases = 24;
const _maxStoopPhraseChars = 160;

List<String> stoopPhrases(Object? raw) {
  final out = <String>[];
  for (final a in raw is List ? raw : const []) {
    if (out.length >= _maxStoopPhrases) break;
    if (a is! String) continue;
    final s = a.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (s.isEmpty) continue;
    out.add(s.length > _maxStoopPhraseChars ? '${s.substring(0, _maxStoopPhraseChars).trimRight()}…' : s);
  }
  return out;
}

List<Widget> _phraseRows(BuildContext context, String glyph, List<String> items) => [
  for (final a in items)
    Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(glyph, style: const TextStyle(fontSize: 12)),
          const SizedBox(width: 6),
          Expanded(
            child: Text(a, style: TextStyle(fontSize: 13, height: 1.35, color: AppColors.textPrimary(context))),
          ),
        ],
      ),
    ),
];

Widget _subLabel(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.only(bottom: 4),
  child: Text(
    text.toUpperCase(),
    style: TextStyle(
      fontSize: 10,
      letterSpacing: 0.8,
      fontWeight: FontWeight.w600,
      color: AppColors.textSecondary(context),
    ),
  ),
);

String? stoopBirthdayText(Object? raw, {DateTime? asOf}) {
  if (raw is! String) return null;
  final reading = BirthdayMath.read(raw, asOf ?? DateTime.now().toUtc());
  if (reading == null) return null;
  final b = reading.birth;
  return '${BirthdayMath.monthName(b.month)} ${b.day}, ${b.year} — age ${reading.age}';
}

Widget stoopBirthdaySection(BuildContext context, Map<String, dynamic> re, {DateTime? asOf}) {
  final line = stoopBirthdayText(re['birthday'], asOf: asOf);
  if (line == null) return const SizedBox.shrink();
  return StoopCollapsible(
    title: 'Birthday',
    initiallyExpanded: true,
    child: Text(line, style: TextStyle(color: stoopCream2(context), height: 1.5)),
  );
}

Widget stoopAmbitionsSection(BuildContext context, Map<String, dynamic> re) {
  final items = stoopPhrases(re['ambitions']);
  if (items.isEmpty) return const SizedBox.shrink();
  return StoopCollapsible(
    title: 'Ambitions (${items.length})',
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: _phraseRows(context, '🧭', items)),
  );
}

Widget stoopKitSection(BuildContext context, Map<String, dynamic> re) {
  final kit = TraitKitEntry.parse(re['traitKit']);
  if (kit.isEmpty) return const SizedBox.shrink();
  return StoopCollapsible(
    title: 'Boons & Bogies (${kit.length})',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final e in kit)
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.isBogey ? '🎲' : '🍀', style: const TextStyle(fontSize: 12)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      text: e.text,
                      children: [
                        TextSpan(
                          text:
                              ' — ${e.seedTierName}'
                              '${e.pinned ? ' · pinned' : ''}',
                          style: TextStyle(fontSize: 11, color: AppColors.textSecondary(context)),
                        ),
                      ],
                    ),
                    style: TextStyle(fontSize: 13, height: 1.35, color: AppColors.textPrimary(context)),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

Widget stoopPreferencesSection(BuildContext context, Map<String, dynamic> re) {
  final likes = stoopPhrases(re['likes']);
  final dislikes = stoopPhrases(re['dislikes']);
  if (likes.isEmpty && dislikes.isEmpty) return const SizedBox.shrink();
  return StoopCollapsible(
    title: 'Likes & Dislikes (${likes.length + dislikes.length})',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (likes.isNotEmpty) ...[_subLabel(context, 'Drawn to'), ..._phraseRows(context, '♥', likes)],
        if (likes.isNotEmpty && dislikes.isNotEmpty) const SizedBox(height: 8),
        if (dislikes.isNotEmpty) ...[_subLabel(context, 'Put off by'), ..._phraseRows(context, '✕', dislikes)],
      ],
    ),
  );
}

Widget stoopWardrobeSection(BuildContext context, Map<String, dynamic> re) {
  final p = Pockets.fromJson(re['inventory']);
  final worn = p.wornDisplay;
  final carrying = p.carryingDisplay;
  if (worn.isEmpty && carrying.isEmpty) return const SizedBox.shrink();
  return StoopCollapsible(
    title: 'Pockets & Wardrobe (${worn.length + carrying.length})',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (worn.isNotEmpty) ...[_subLabel(context, 'Wearing'), ..._phraseRows(context, '🧥', worn)],
        if (worn.isNotEmpty && carrying.isNotEmpty) const SizedBox(height: 8),
        if (carrying.isNotEmpty) ...[_subLabel(context, 'Carrying'), ..._phraseRows(context, '🎒', carrying)],
      ],
    ),
  );
}
