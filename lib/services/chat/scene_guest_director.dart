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

import 'dart:developer';

import 'package:front_porch_ai/models/models.dart';

class SceneGuestDirector {
  SceneGuestDirector({
    required List<CharacterCard> Function() getSceneGuestCards,
    required Future<void> Function(CharacterCard guest) generateGuestTurn,
    required String Function() getLatestAssistantText,
    required Future<String?> Function(String prompt) fireGateEval,
    required String Function(String text) stripThinkBlocks,
    required bool? Function(String text, String key) extractJsonBool,
    required String Function() getHostName,
    required bool Function() isEnabled,
  }) : _getSceneGuestCards = getSceneGuestCards,
       _generateGuestTurn = generateGuestTurn,
       _getLatestAssistantText = getLatestAssistantText,
       _fireGateEval = fireGateEval,
       _stripThinkBlocks = stripThinkBlocks,
       _extractJsonBool = extractJsonBool,
       _getHostName = getHostName,
       _isEnabled = isEnabled;

  final List<CharacterCard> Function() _getSceneGuestCards;
  final Future<void> Function(CharacterCard guest) _generateGuestTurn;
  final String Function() _getLatestAssistantText;
  final Future<String?> Function(String prompt) _fireGateEval;
  final String Function(String text) _stripThinkBlocks;
  final bool? Function(String text, String key) _extractJsonBool;
  final String Function() _getHostName;
  final bool Function() _isEnabled;

  static const int maxChimeInsPerTurn = 2;

  bool _running = false;

  CharacterCard? directlyAddressedGuest(String userText) {
    if (!_isEnabled()) return null;
    final text = userText.trim().replaceAll(RegExp(r'''^["'*_~“”]+|["'*_~“”]+$'''), '').trim();
    if (text.isEmpty) return null;
    if (_atMentionHit(_getHostName(), text) != null) return null;
    final at = atMentionedCard(_getSceneGuestCards(), text);
    if (at != null) return at;
    if (isVocativeAddress(_getHostName(), text)) return null;
    for (final guest in _getSceneGuestCards()) {
      if (isVocativeAddress(guest.name, text)) return guest;
    }
    return null;
  }

  bool hostDirectlyAddressed(String userText) {
    final text = userText.trim().replaceAll(RegExp(r'''^["'*_~“”]+|["'*_~“”]+$'''), '').trim();
    if (text.isEmpty) return false;
    return _atMentionHit(_getHostName(), text) != null || isVocativeAddress(_getHostName(), text);
  }

  static CharacterCard? directlyAddressedCard(List<CharacterCard> cards, String userText) {
    final text = _normalizeAddressText(userText);
    if (text.isEmpty) return null;
    final at = atMentionedCard(cards, text);
    if (at != null) return at;
    for (final card in cards) {
      if (isVocativeAddress(card.name, text)) return card;
    }
    return null;
  }

  static String _normalizeAddressText(String userText) =>
      userText.trim().replaceAll(RegExp(r'''^["'*_~“”]+|["'*_~“”]+$'''), '').trim();

  static CharacterCard? atMentionedCard(List<CharacterCard> cards, String text) {
    CharacterCard? best;
    (int, int)? bestHit; // (start, matchedLength)
    for (final card in cards) {
      final hit = _atMentionHit(card.name, text);
      if (hit == null) continue;
      if (bestHit == null || hit.$1 < bestHit.$1 || (hit.$1 == bestHit.$1 && hit.$2 > bestHit.$2)) {
        bestHit = hit;
        best = card;
      }
    }
    return best;
  }

  static (int, int)? _atMentionHit(String name, String text) {
    if (!text.contains('@')) return null;
    (int, int)? best;
    for (final n in _nameVariants(name)) {
      final m = RegExp('(?<![\\w.\\-+])@${RegExp.escape(n)}(?![\\w\\-])', caseSensitive: false).firstMatch(text);
      if (m == null) continue;
      final len = m.end - m.start;
      if (best == null || m.start < best.$1 || (m.start == best.$1 && len > best.$2)) {
        best = (m.start, len);
      }
    }
    return best;
  }

  static bool isVocativeAddress(String name, String text) {
    for (final n in _nameVariants(name)) {
      final e = RegExp.escape(n);
      final leading = RegExp('^@?$e(\\s*[,:;.!?…]|\\s+[\\-–—])', caseSensitive: false);
      final bare = RegExp('^@?$e[\\s.!?…]*\$', caseSensitive: false);
      final trailing = RegExp('([,;:]|\\s[\\-–—])\\s*$e\\s*[.!?…]*\$', caseSensitive: false);
      if (leading.hasMatch(text) || bare.hasMatch(text) || trailing.hasMatch(text)) {
        return true;
      }
    }
    return false;
  }

  static bool isMidSentenceMention(String name, String text) {
    final t = _normalizeAddressText(text);
    if (t.isEmpty) return false;
    if (isVocativeAddress(name, t)) return false;
    if (_atMentionHit(name, t) != null) return false;
    return mentionsName(name, t);
  }

  static bool mentionsName(String name, String haystack) {
    if (haystack.isEmpty) return false;
    for (final n in _nameVariants(name)) {
      if (RegExp(r'\b' + RegExp.escape(n) + r'\b', caseSensitive: false).hasMatch(haystack)) {
        return true;
      }
    }
    return false;
  }

  Future<void> runChimeIns({
    required String userText,
    required String primaryResponse,
    String? typedText,
    bool Function()? isContextValid,
    CharacterCard? exclude,
  }) async {
    if (!_isEnabled()) return;
    if (_running) return; // never re-enter (defensive; see _running docs)

    final guests = _getSceneGuestCards();
    if (guests.isEmpty) return;

    bool stillValid() => isContextValid == null || isContextValid();

    _running = true;
    try {
      var spoken = 0;
      var tail = primaryResponse;

      for (final guest in guests) {
        if (exclude != null && (exclude.dbId != null ? guest.dbId == exclude.dbId : guest.name == exclude.name)) {
          continue;
        }
        if (!stillValid()) break;
        if (spoken >= maxChimeInsPerTurn) {
          final remaining = guests.length - guests.indexOf(guest);
          log(
            '[SceneGuest] Chime-in cap ($maxChimeInsPerTurn) reached; '
            'truncating $remaining remaining guest(s).',
            name: 'SceneGuestDirector',
          );
          break;
        }

        if (await _shouldGuestSpeak(guest: guest, userText: userText, typedText: typedText ?? userText, tail: tail)) {
          if (!stillValid()) break; // re-check after the (slow) gate eval
          await _generateGuestTurn(guest);
          spoken++;
          final latest = _getLatestAssistantText();
          if (latest.trim().isNotEmpty) tail = latest;
        }
      }
    } finally {
      _running = false;
    }
  }

  Future<bool> _shouldGuestSpeak({
    required CharacterCard guest,
    required String userText,
    required String typedText,
    required String tail,
  }) async {
    if (mentionsName(guest.name, typedText) || mentionsName(guest.name, tail)) {
      return true;
    }

    final raw = await _fireGateEval(_buildGatePrompt(guest, userText, tail));
    if (raw == null) return false; // empty / cancelled / backend down
    final text = _stripThinkBlocks(raw);
    if (text.trim().isEmpty) return false;
    return _extractJsonBool(text, 'speak') ?? false;
  }

  static List<String> nameVariantsOf(String name) => _nameVariants(name);

  static List<String> _nameVariants(String name) {
    final trimmed = name.trim();
    final out = <String>[];
    if (trimmed.length >= 2) out.add(trimmed);
    final first = trimmed.split(RegExp(r'\s+')).first;
    if (first != trimmed && first.length >= 2 && !_titleOrStopword.contains(first.toLowerCase())) {
      out.add(first);
    }
    return out;
  }

  static const Set<String> _titleOrStopword = {
    'mr',
    'mrs',
    'ms',
    'miss',
    'dr',
    'doctor',
    'professor',
    'prof',
    'sir',
    'lady',
    'lord',
    'madam',
    'madame',
    'master',
    'mistress',
    'captain',
    'capt',
    'major',
    'colonel',
    'general',
    'sergeant',
    'sgt',
    'officer',
    'detective',
    'king',
    'queen',
    'prince',
    'princess',
    'duke',
    'duchess',
    'count',
    'countess',
    'baron',
    'father',
    'mother',
    'brother',
    'sister',
    'uncle',
    'aunt',
    'old',
    'young',
    'the',
    'big',
    'little',
    'saint',
    'st',
  };

  String _buildGatePrompt(CharacterCard guest, String userText, String tail) {
    final identity = guest.description.trim().isNotEmpty
        ? guest.description.trim()
        : (guest.personality.trim().isNotEmpty ? guest.personality.trim() : 'a guest in the scene');
    return 'A roleplay scene is led by ${_getHostName()}. '
        '${guest.name} is also present.\n'
        '${guest.name}: $identity\n\n'
        'User just said: "$userText"\n'
        '${_getHostName()} just responded: "$tail"\n\n'
        'Would ${guest.name} naturally speak up or react RIGHT NOW, '
        'without being forced? Only say yes if it is clearly natural; '
        'when in doubt, say no (${_getHostName()} leads the scene).\n'
        'Respond with ONLY this JSON: {"speak": true} or {"speak": false}';
  }
}
