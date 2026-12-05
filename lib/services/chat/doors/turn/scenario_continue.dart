// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/services/chat/continue_glue.dart';

final _dialogue = RegExp(
  r'''("[^"\n]*(?:"|$)|“[^”\n]*(?:”|$)|‘[^’\n]*(?:’|$)|(?<!\w)'(?:[^'\n]|'(?=\w))*'(?!\w))([\s*_~]*)''',
);
final _sentenceEnd = RegExp(r'[.!?]+[*_~]*(?=\s|$)|\n|$');
final _trailingModifier = RegExp(
  r',\s+(?:[a-z]+ly\s+){0,2}[a-z]+ing\b|\s+(?:as|while)\s+you\b',
  caseSensitive: false,
);
final _lastUnfinishedClause = RegExp(r'(?:^|[.!?]\s+|\n)([^.!?\n]+)$');
final _closedSentence = RegExp(r'''(?<!\.)[.!?]["'”’)\]*_]*$''');
final _danglingSubject = RegExp(
  r"^(?:I|you|he|she|it|we|they|a|an|the)(?:['’](?:m|re|s|ve|d|ll))?$",
  caseSensitive: false,
);
final _danglingAuxiliary = RegExp(
  r"\b(?:is|are|was|were|am|will|would|should|can|could|may|might|must|"
  r"has|have|had|do|does|did|(?:is|are|was|were|wo|would|should|ca|could|"
  r"has|have|had|do|does|did)n['’]t)(?:\s+not)?$",
  caseSensitive: false,
);
final _trailingArticle = RegExp(r'\b(?:a|an|the)$', caseSensitive: false);
final _subjectArticle = RegExp(
  r'^(?:(?:in|after|before|from|at|beside|beyond|on|for|without|with|under|'
  r'over)\b[^,]+,\s*)?(?:a|an|the)$',
  caseSensitive: false,
);
final _likelyPredicate = RegExp(
  r'\b(?:is|are|was|were|has|have|had|can|could|may|might|must|will|would|'
  r'do|does|did|break|fall|flicker|flow|groan|move|rise|shift|swirl|turn|'
  r'[a-z]{2,}(?:ed|(?<!s)s))\b(?!\s+of\b)',
  caseSensitive: false,
);

final _subjectFirstWord = RegExp(r'^\S+\s*');
final _environmentalAntecedent = RegExp(
  r'\b(silence|quiet|darkness|stillness|cold|heat|fog)\s+so\s+'
  r'[^,.;!?]{1,40}\s+(?:that\s+)?it$',
  caseSensitive: false,
);
final _effectPhrase = RegExp(r'^\S+\s+\S+');
final _animateMovement = RegExp(
  r'^(?:(?:then|[a-z]+ly)\s+){0,2}(?:turns,\s+)?'
  r'(?:steps|walks|kneels|bows|crouches|reaches\s+out|sits\s+down|grips)\b',
  caseSensitive: false,
);

final _badNounPhraseStart = RegExp(
  r'^(?:[,.!?;:]|(?:a|an|the|and|or|but)\b)',
  caseSensitive: false,
);
final _newSubject = RegExp(r'^[A-Z][a-z]*\b');
final _freshSentence = RegExp(
  r'^(?:[A-Z][a-z]+,\s|'
  r'(?:A|An|The|He|She|It|We|They|Their|Someone)\s+[a-z]|'
  r'(?:[A-Z][a-z]+\s+){1,4}(?:is|are|was|were|has|have|can|could|'
  r'begins|breaks|calls|creaks|falls|flickers|groans|hisses|knocks|moves|opens|'
  r'pours|rises|shifts|stirs|strikes|turns|walks|waves|whispers)\b)',
);
final _leadingEmphasis = RegExp(r'^[*_~]+\s*');
final _completeWithoutTerminal = RegExp(
  r'^(?:no one|nobody|someone|everyone|nothing|he|she|it|they)\s+'
  r'(?:answers|responds|speaks|moves|appears|stays still|pauses|'
  r'goes quiet|turns away|falls silent|exhales|waits)$',
  caseSensitive: false,
);

final _leadingContinuationMark = RegExp(r'^\s*(?:\.{3,}|…+)\s*');
final _endOfQuote = RegExp(r'''([.!?])["'”’]$''');
const _voiceNoun =
    r'(?:voice|words|question|shout|whisper|reply|call|answer)\b';
final _yourVoice = RegExp(r'^your\s+' + _voiceNoun, caseSensitive: false);

const _speechVerbs =
    r'says?|said|asks?|asked|replies|replied|whispers?|whispered|calls?|called|mutters?|muttered';
final _followingSpeechTag = RegExp(
  r'^[A-Z][\w’ -]{0,30}\s+(?:' + _speechVerbs + r')\b',
);
final _echoBoundary = RegExp(r'^[\s,.!?:;—…-]|^$');
final _wrappedEcho = RegExp(r'^(?:"([\s\S]*)"|“([\s\S]*)”)$');
final _playerReference = RegExp(
  r'\b(?:you|your|yours|yourself|the player)\b',
  caseSensitive: false,
);
final _playerTurnStart = RegExp(r"^[\s*_]*(?:I(?:['’](?:m|d|ll|ve))?|[mM]y)\s");
final _questionStart = RegExp(
  r'^[\s*_(\[]*(?:what|which|who|when|where|why|how|'
  r'do|does|did|can|could|will|would|should|is|are|was|were)\b',
  caseSensitive: false,
);
final _presupposesPlayerAction = RegExp(
  r'^\s*[*_(\[]*(?:why|where|when|how)\s+(?:did|have|had|were)\s+you\b|'
  r'\b(?:after|once|because|now\s+that)\s+you\s+'
  r'(?:had|were|did|went|came|saw|took|heard|felt|said|left|found|'
  r'(?!need\b|feed\b|bleed\b|speed\b|shed\b)[a-z]{2,}ed)\b',
  caseSensitive: false,
);

String? lastUnfinishedScenarioClause(String text) =>
    _lastUnfinishedClause.firstMatch(text.trimRight())?.group(1)?.trim();

bool scenarioClauseIsComplete(String clause) =>
    _completeWithoutTerminal.hasMatch(clause);

bool scenarioNeedsSentenceBreak(String prefix, String addition) {
  final clause = lastUnfinishedScenarioClause(prefix);
  return clause != null &&
      scenarioClauseIsComplete(clause) &&
      _freshSentence.hasMatch(
        addition.trimLeft().replaceFirst(_leadingEmphasis, ''),
      );
}

bool scenarioClauseEndsWithArticle(String clause) =>
    _trailingArticle.hasMatch(clause);

bool scenarioClauseStartsSubject(String clause) =>
    _subjectArticle.hasMatch(clause);

String? scenarioEnvironmentalAntecedent(String clause) =>
    _environmentalAntecedent.firstMatch(clause)?.group(1)?.toLowerCase();

bool restartsAfterDanglingClause(String prefix, String addition) {
  final clause = lastUnfinishedScenarioClause(prefix);
  if (clause == null) return false;
  final next = addition.trimLeft().replaceFirst(_leadingEmphasis, '');
  return _freshSentence.hasMatch(next) ||
      (scenarioEnvironmentalAntecedent(clause) != null &&
          (_animateMovement.hasMatch(next) || !_effectPhrase.hasMatch(next))) ||
      (scenarioClauseEndsWithArticle(clause) &&
          _badNounPhraseStart.hasMatch(next)) ||
      (scenarioClauseStartsSubject(clause) &&
          !_likelyPredicate.hasMatch(
            next.replaceFirst(_subjectFirstWord, ''),
          )) ||
      ((_danglingSubject.hasMatch(clause) ||
              _danglingAuxiliary.hasMatch(clause)) &&
          _newSubject.hasMatch(next));
}

String stripContinuationMark(String prefix, String addition) =>
    lastUnfinishedScenarioClause(prefix) == null
    ? addition
    : addition.replaceFirst(_leadingContinuationMark, '');

// These substitutions preserve offsets into the original model text.
String _echoKey(String text) =>
    text.replaceAll(RegExp('[‘’]'), "'").replaceAll(RegExp('[“”]'), '"');

/// Drop an echoed reply or final clause before joining the new text.
String stripScenarioContinueEcho(String visiblePrefix, String addition) {
  final text = addition.trimLeft();
  final wrapper = _wrappedEcho.firstMatch(text.trimRight());
  final unwrapped = wrapper?.group(1) ?? wrapper?.group(2);
  final echoes = [
    visiblePrefix.trim(),
    lastUnfinishedScenarioClause(visiblePrefix),
  ].whereType<String>().where((echo) => echo.contains(' '));
  for (final candidate in [text, ?unwrapped]) {
    final key = _echoKey(candidate);
    for (final echo in echoes) {
      if (!key.startsWith(_echoKey(echo))) continue;
      final remainder = candidate.substring(echo.length);
      if (_echoBoundary.hasMatch(remainder)) return remainder;
    }
  }
  return addition;
}

/// Keep the narrator's text up to the first beat that takes the player's turn.
/// Check across the join when the previous reply ended mid-sentence.
/// Dialogue and open questions can address the player without advancing
/// their turn. This is a surface check, not a semantic attribution model.
String preserveScenarioContinueAgency(
  String visiblePrefix,
  String addition, {
  required String playerName,
}) {
  final appended = addition.trim();
  if (appended.isEmpty) return addition;
  // A closing quotation can end the saved sentence even though the quote
  // and its punctuation are masked during the agency check.
  final text = _closedSentence.hasMatch(visiblePrefix.trimRight())
      ? appended
      : glueContinueText(
          visiblePrefix,
          appended,
          attachLeadingPunctuation: true,
        );
  final additionStart = text.length - appended.length;
  final name = RegExp.escape(playerName.trim());
  final namedVoice = name.isEmpty
      ? null
      : RegExp('^' + name + r"['’]s\s+" + _voiceNoun, caseSensitive: false);
  final narration = text.replaceAllMapped(_dialogue, (match) {
    final quote = match[1]!;
    final gap = match[2]!;
    final punctuation = _endOfQuote.firstMatch(quote)?.group(1);
    final following = text.substring(match.end);
    // Screen the attribution together with the quote if the following words
    // identify the speaker. Otherwise this quote can end the sentence.
    final attribution =
        _followingSpeechTag.hasMatch(following) ||
        _yourVoice.hasMatch(following) ||
        (namedVoice?.hasMatch(following) ?? false);
    if (punctuation != null &&
        (following.isEmpty ||
            (_newSubject.hasMatch(following) && !attribution))) {
      return '${' ' * (quote.length - 1)}$punctuation$gap';
    }
    return attribution ? ' ' * match[0]!.length : '${' ' * quote.length}$gap';
  });
  final playerLabel = name.isEmpty
      ? null
      : RegExp(r'^[\s*_~]*' + name + r'[\s*_~]*:', caseSensitive: false);
  // Treat a named player as present only through their authored turns.
  // Keep name matching case-sensitive so "Will" can still be a modal verb.
  final namedPlayer = name.isEmpty
      ? null
      : RegExp(
          r'(?<![\p{L}\p{N}])' + name + r'(?![\p{L}\p{N}])',
          unicode: true,
        );

  bool takesPlayerTurn(String sentence) {
    final openQuestion =
        sentence.trimRight().endsWith('?') &&
        _questionStart.hasMatch(sentence) &&
        !_presupposesPlayerAction.hasMatch(sentence);
    return (playerLabel?.hasMatch(sentence) ?? false) ||
        (!openQuestion &&
            (_playerTurnStart.hasMatch(sentence) ||
                (namedPlayer?.hasMatch(sentence) ?? false) ||
                _playerReference.hasMatch(sentence)));
  }

  var start = 0;
  for (final end in _sentenceEnd.allMatches(narration)) {
    if (end.end > additionStart) {
      final sentence = narration.substring(start, end.end);
      if (takesPlayerTurn(sentence)) {
        // Keep a world beat before a trailing clause involving the player.
        for (final modifier in _trailingModifier.allMatches(sentence)) {
          final stop = start + modifier.start;
          if (stop > additionStart &&
              !takesPlayerTurn(sentence.substring(0, modifier.start))) {
            return '${text.substring(additionStart, stop).trimRight()}.';
          }
        }
        return text.substring(
          additionStart,
          start < additionStart ? additionStart : start,
        );
      }
    }
    start = end.end;
  }
  return addition;
}
