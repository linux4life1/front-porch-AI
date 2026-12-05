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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/pockets.dart';
import 'speaker_resolution.dart';

class InventoryInjection with SpeakerCardResolver {
  @override
  final bool Function() getIsGroupNonObserverMode;
  @override
  final String Function() getCurrentSpeakerIdForRealism;
  @override
  final List<CharacterCard> Function() getGroupCharacters;
  @override
  final String Function(CharacterCard) getCharacterIdFromCard;
  @override
  final CharacterCard? Function() getActiveCharacter;

  final Pockets? Function(String characterId) getPockets;

  final int Function() getCurrentDay;

  final List<({String item, bool gift, PocketSection section})> Function(String characterId) takePendingIntros;

  final String Function() getUserName;

  static List<({String item, bool gift, PocketSection section})> _noIntros(String _) => const [];
  static String _defaultUserName() => 'The user';

  InventoryInjection({
    required this.getIsGroupNonObserverMode,
    required this.getCurrentSpeakerIdForRealism,
    required this.getGroupCharacters,
    required this.getCharacterIdFromCard,
    required this.getActiveCharacter,
    required this.getPockets,
    required this.getCurrentDay,
    this.takePendingIntros = _noIntros,
    this.getUserName = _defaultUserName,
  });

  static const maxChars = 440;

  String buildInventoryInjection() {
    final card = speakerCard();
    if (card == null) return '';
    final p = getPockets(getCharacterIdFromCard(card));
    if (p == null || p.isEmpty) return '';

    final parts = [
      if (p.worn.isNotEmpty) 'wearing ${p.worn.map((i) => i.display).join(', ')}',
      if (p.carrying.isNotEmpty) 'carrying ${p.carrying.map((i) => i.display).join(', ')}',
    ];
    final aside = p.setAsideOn(getCurrentDay());

    final sentences = [
      if (parts.isNotEmpty) '${card.name} is ${parts.join('; ')}.',
      if (aside.isNotEmpty)
        'Set aside nearby, still ${card.name}\'s: '
            '${aside.map((e) => e.item.display).join(', ')}.',
    ];
    if (sentences.isEmpty) return '';

    final out = sentences.join(' ');
    return out.length <= maxChars ? out : '${out.substring(0, maxChars)}…';
  }

  String buildItemIntroInjection() {
    final card = speakerCard();
    if (card == null) return '';
    final intros = takePendingIntros(getCharacterIdFromCard(card));
    if (intros.isEmpty) return '';
    return [
      for (final n in intros)
        n.gift
            ? '[This reply: ${getUserName()} has just handed ${card.name} '
                  '${n.item} — they accept it in-scene, knowing it came '
                  'from ${getUserName()}.]'
            : '[This reply: ${card.name} just now notices ${n.item} '
                  '${switch (n.section) {
                    PocketSection.worn => 'on their person',
                    PocketSection.carrying => 'among their things',
                    PocketSection.setAside => 'sitting nearby',
                  }} '
                  'and has NO memory of how it got there. Before anything '
                  'else, they react with genuine surprise ("how did I end '
                  'up with ${n.item}?").]',
    ].join('\n');
  }
}
