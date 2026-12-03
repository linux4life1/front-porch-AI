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

class DreamService {
  final Future<String?> Function(String prompt) fireEval;

  final bool Function() isEnabled;

  DreamService({required this.fireEval, required this.isEnabled});

  String? _markerSession;
  int _lastDay = 0;
  bool _pending = false;

  bool get pending => _pending;

  void checkRollover({required String? sessionId, required int dayCount}) {
    if (sessionId == null) return;
    if (sessionId != _markerSession) {
      _markerSession = sessionId;
      _lastDay = dayCount;
      _pending = false;
      return;
    }
    if (dayCount > _lastDay && isEnabled()) _pending = true;
    if (dayCount != _lastDay) _lastDay = dayCount;
  }

  void clear() => _pending = false;

  ({String sessionId, String ownerName, String ownerId, String? ownerCharacterId, Future<String?> dream})? _prefetched;

  void parkPrefetch({
    required String sessionId,
    required String ownerName,
    required String ownerId,
    String? ownerCharacterId,
    required Future<String?> dream,
  }) {
    _prefetched = (
      sessionId: sessionId,
      ownerName: ownerName,
      ownerId: ownerId,
      ownerCharacterId: ownerCharacterId,
      dream: dream,
    );
  }

  ({String ownerName, String ownerId, String? ownerCharacterId, Future<String?> dream})? takePrefetch(
    String? sessionId,
  ) {
    final p = _prefetched;
    _prefetched = null;
    if (p == null || sessionId == null || p.sessionId != sessionId) {
      return null;
    }
    return (ownerName: p.ownerName, ownerId: p.ownerId, ownerCharacterId: p.ownerCharacterId, dream: p.dream);
  }

  Future<String?> generateDream({
    required String characterName,
    required List<String> memoryFragments,
    String? fixation,
    required String emotion,
    required String recap,
    String? weatherLine,
    List<String> ambitions = const [],
  }) async {
    final fragments = memoryFragments.take(5).map((m) => '- $m').join('\n');
    final ambitionLine = ambitions.isEmpty
        ? ''
        : 'Long-held ambition (aspiration or anxiety may color the dream): '
              '${ambitions.first}\n';
    final prompt =
        'Write the dream $characterName had last night: a brief, hazy, '
        'first-person dream of two to four sentences.\n\n'
        'Weave in fragments of what actually occupies $characterName:\n'
        '${fragments.isEmpty ? '- (no strong memories yet — keep it vague and atmospheric)' : fragments}\n'
        '${fixation != null && fixation.isNotEmpty ? 'Current fixation: $fixation\n' : ''}'
        '$ambitionLine'
        '${emotion.isNotEmpty ? 'Mood carried to sleep: $emotion\n' : ''}'
        '${weatherLine != null && weatherLine.isNotEmpty ? 'Outside: $weatherLine\n' : ''}'
        '${recap.isNotEmpty ? 'Where the story stands: $recap\n' : ''}'
        '\nRules: first person as $characterName; dreamlike, associative, '
        'slightly surreal; reference ONLY the fragments above — invent no '
        'new people, facts, or events; no dialogue quotes; two to four '
        'sentences. Output ONLY the dream text, nothing else.';

    final raw = await fireEval(prompt);
    return _sanitize(raw);
  }

  static String? _sanitize(String? raw) {
    if (raw == null) return null;
    var text = raw.trim();
    text = text.replaceFirst(RegExp(r'^```[a-z]*\n?'), '').replaceFirst(RegExp(r'\n?```$'), '').trim();
    if (text.length >= 2 &&
        ((text.startsWith('"') && text.endsWith('"')) || (text.startsWith("'") && text.endsWith("'")))) {
      text = text.substring(1, text.length - 1).trim();
    }
    text = text.replaceFirst(RegExp(r'^[A-Za-z ]{1,24}:\s+(?=[A-Z"I])'), '');
    if (text.length < 30 || text.length > 700) return null;
    return text;
  }
}
