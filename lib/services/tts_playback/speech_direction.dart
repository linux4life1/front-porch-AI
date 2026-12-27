// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../storage/settings/tts_settings.dart';
import 'speech_passages.dart';
import 'speech_literals.dart';
import 'speech_plan.dart';
import 'tts_text.dart';

export 'speech_plan.dart';

typedef EmotionReader = Future<String?> Function(String text);

/// One instance per utterance. Delivery may carry between call sentences, never
/// into another reply, swipe, replay or group member.
class SpeechDirector {
  SpeechDirector(TtsSettings settings, {this.readEmotion})
    : mode = settings.speechMode,
      intensity = settings.expressionIntensity,
      engine = settings.expressionEngine,
      _openAi = settings.ttsEngine == 'openai',
      quotesOnly = settings.ttsNarrateQuotedOnly,
      ignoreActions = settings.ttsIgnoreAsterisks,
      curly = settings.ttsReplaceCurlyQuotes;
  final SpeechMode mode;
  final int intensity;
  final String engine;
  final bool quotesOnly, ignoreActions, curly, _openAi;
  final EmotionReader? readEmotion;
  int _reads = 0;
  String? _direction;
  final _literals = SpeechLiterals();
  // Remember only the grammatical boundary, never words from an earlier
  // passage. The synthetic openings in a continued fragment are not cues.
  var _boundary = (dialogue: false, italics: false, allowsAction: true);
  static const _contextLength = 110;
  ({String style, int distance})? _precedingNarration;

  static final _quote = RegExp(r'["“]([^"”]+)["”]');
  // Split the cue at each quote boundary so Only quotes can filter prose
  // and every spoken part still has a complete, recognizable direction.
  static String _quoteOutsideCue(Match m) {
    final raw = m[0]!;
    if (!raw.contains('"') && !raw.contains('“') && !raw.contains('”')) return raw;
    final span = SpeechCues.read(m)?.span;
    if (span == null) return raw;
    // Balance inner controls first. Otherwise a quote inside both emphasis
    // and a direction would strand half a control on either side of it.
    final balanced = span.replaceAllMapped(SpeechCues.pattern, _quoteOutsideCue);
    return balanced.splitMapJoin(RegExp(r'["“”]'), onMatch: (q) => q[0]!, onNonMatch: (part) => part.trim().isEmpty ? part : raw.replaceFirst(span, part));
  }

  // Punctuation belongs to the words, including a comma or full stop
  // just inside a span. Replace markup with spaces so the action parser
  // can use the original text offsets without rescanning every prefix.
  static String _spokenWords(String text, {bool keepOffsets = true}) => text.replaceAllMapped(SpeechCues.pattern, (m) {
    final control = SpeechCues.read(m);
    if (control == null) return m[0]!;
    final span = control.span;
    if (!keepOffsets) return span == null ? '' : _spokenWords(span, keepOffsets: false);
    final size = m.end - m.start;
    if (span == null) return ' ' * size;
    // Both kinds of span end in a two-character delimiter (>> or ^^).
    return ' ' * (size - span.length - 2) + _spokenWords(span) + '  ';
  });

  // After a question or exclamation, a speech tag can look back ("Go!"
  // Mara shouted), while a separate action (Mara smiled.) looks ahead.
  static final _speechReport = RegExp(
    r'\b(whisper(?:s|ed|ing)?|murmur(?:s|ed)?|(?:shout|scream|yell)(?:s|ed|ing)?|cried|snapped|growled|said|asked|replied)\b',
    caseSensitive: false,
  );

  static final _verbs = <RegExp, String>{
    RegExp(r'\b(whisper(?:s|ed|ing)?|hushed|murmur(?:s|ed)?)\b'): 'whisper',
    RegExp(r'\b(shout|scream|yell)(s|ed|ing)?\b'): 'loud',
    RegExp(r'\b(smile[ds]?|grin(?:s|ned)?|beamed|cheered|laugh(?:s|ed)?|happily)\b'): 'happy',
    RegExp(r'\b(sob(?:s|bed)?|cried|wept|tearfully|sadly)\b'): 'sad',
    RegExp(r'\b(angrily|furious|snapped|growled)\b'): 'angry',
    RegExp(r'\b(trembling|nervously|terrified)\b'): 'scared',
  };
  // A completed call sentence may introduce dialogue in the next chunk.
  // Keep the nearest hint for the same window used by full-message replay.
  ({String style, int distance})? _narration(String text, {bool continuing = false}) {
    final lower = text.toLowerCase();
    ({String style, int distance})? nearest;
    for (final e in _verbs.entries) {
      final start = lower.lastIndexOf(e.key);
      if (start < 0) continue;
      final distance = lower.length - start;
      if (nearest == null || distance < nearest.distance) nearest = (style: e.value, distance: distance);
    }
    final previous = _precedingNarration;
    if (nearest != null || !continuing || previous == null) return nearest;
    final distance = previous.distance + 1 + text.length;
    return distance <= _contextLength ? (style: previous.style, distance: distance) : null;
  }

  // Emoji cleanup can leave standalone marks inside a sentence. They
  // must not obscure its punctuation or attach to the preceding word.
  // Keep combining marks and joiners that belong to real words.
  static final _orphanMarks = RegExp(r'(?<![^\s\p{P}])[\p{M}\p{Cf}\p{Cc}]+(?=$|[\s\p{P}])', unicode: true);
  static final _hasWords = RegExp(r'[\p{L}\p{N}]', unicode: true);
  // A leading decimal or dotted name (.5, ,5, .NET) belongs to the new
  // phrase. Moving its prefix onto the previous line changes the words.
  static final _wordPrefix = RegExp(r'^(?:\.[\p{L}\p{N}]|[,，]\p{N})', unicode: true);
  // Closing Markdown and quotes must not hide the preceding sentence end.
  static const _formatting = '"“”*_~`';
  static final _delimiters = RegExp('[$_formatting]');
  static final _punctuation = RegExp('^[$speechMarks]+');
  static final _clauseEnd = RegExp('["“\n$speechTerminals]');
  static final _openingRun = RegExp('(?:^\\s*|(?<=[$speechTerminals])[$_formatting]*\\s+)([$speechTerminals]+)\\s*\$');

  static bool _endsWith(String text, String marks) => text.isNotEmpty && marks.contains(text[text.length - 1]);

  // A split can leave a cue and opening punctuation after a complete
  // sentence. Remove the delimiters without adding spaces, so '^^Go.^^!'
  // is still a suffix. The planner decides which actions apply in context.
  static String _visibleWords(String text) => _orphanMarks.hasMatch(text) ? text.replaceAll(_orphanMarks, '').replaceAll(RegExp(r' +'), ' ').trim() : text;

  static bool _needsWords(String text) {
    if (!_endsWith(text, speechTerminals)) return false;
    final words = _spokenWords(text, keepOffsets: false);
    final visible = SpeechFormatting(words).replace((m) => SpeechCues.actionKey(m) != null ? '' : m.raw);
    // Use the same visibility rules as playback. A silent emoji before
    // '?!' must not make it look like a complete spoken sentence.
    final plain = sanitizeTtsText(visible, replaceCurlyQuotes: false, ignoreAsterisks: false, narrateQuotedOnly: false, linksResolved: true);
    return _openingRun.hasMatch(_visibleWords(plain).replaceAll(_delimiters, ''));
  }

  static const _emotions = {
    'amusement': 'happy',
    'joy': 'happy',
    'excitement': 'happy',
    'love': 'happy',
    'optimism': 'happy',
    'anger': 'angry',
    'annoyance': 'angry',
    'sadness': 'sad',
    'grief': 'sad',
    'disappointment': 'sad',
    'confusion': 'confused',
    'fear': 'scared',
    'nervousness': 'scared',
    'surprise': 'surprised',
    'relief': 'calm',
  };

  Future<String?> _infer(String words) async {
    if (_reads < 4 && readEmotion != null && intensity > 0 && engine != 'plain') {
      _reads++;
      try {
        final style = _emotions[await readEmotion!(words)];
        if (style != null) return style;
      } catch (error) {
        debugPrint('Local speech expression unavailable (${error.runtimeType})');
      }
    }
    final lower = words.toLowerCase();
    if (RegExp(r"\b(i'm scared|i am scared|i'm terrified)\b").hasMatch(lower)) return 'scared';
    if (RegExp(r"\b(i'm so happy|i love this|wonderful|hooray)\b").hasMatch(lower)) return 'happy';
    if (RegExp(r"\b(i'm furious|i hate this|how dare you)\b").hasMatch(lower)) return 'angry';
    if (RegExp(r"\b(i miss you|i'm so sorry|i'm heartbroken)\b").hasMatch(lower)) return 'sad';
    return null;
  }

  Stream<SpeechPassage> passages(Stream<String> sentences) {
    final spoken = sentences.takeWhile((sentence) => sentence != '__DONE__');
    if (mode == SpeechMode.off) return spoken.where((s) => s.trim().isNotEmpty).map((s) => SpeechPassage(s.trimRight()));
    return speechPassages(spoken, ignoreActions: ignoreActions, needsWords: _needsWords);
  }

  Future<SpeechPlan> prepare(String raw, {bool Function()? current}) => preparePassage(SpeechPassage(raw), current: current);

  Future<SpeechPlan> preparePassage(SpeechPassage part, {bool Function()? current}) async =>
      SpeechPlan(await _plan(part, current), engine, openAi: _openAi, expressive: mode != SpeechMode.off);

  Future<List<SpeechLine>> plan(String raw, {bool Function()? current}) => _plan(SpeechPassage(raw), current);

  Future<List<SpeechLine>> _plan(SpeechPassage part, bool Function()? current) async {
    final raw = part.text;
    final moreDialogue = part.moreDialogue;
    String clean(String s, {bool original = false}) {
      final plain = sanitizeTtsText(
        s,
        replaceCurlyQuotes: curly,
        ignoreAsterisks: original && ignoreActions,
        narrateQuotedOnly: original && quotesOnly,
        linksResolved: !original,
      );
      return original ? plain : _literals.restore(_visibleWords(plain));
    }

    if (mode == SpeechMode.off) {
      final text = clean(raw, original: true);
      return text.isEmpty ? [] : [SpeechLine(text, 'neutral', 0)];
    }
    final lines = <SpeechLine>[];
    var pauses = 0;
    var quoteBreak = false;
    // Events have no words. Keep them in playback order, but look past
    // them for sentence boundaries, punctuation and quote breaks.
    var spokenIndex = -1;
    SpeechLine? lastSpoken() => spokenIndex < 0 ? null : lines[spokenIndex];
    // Keep punctuation on the words it closes. A cue at the end of a clause
    // must not trigger another (potentially billable) punctuation-only job.
    void attach(String suffix) {
      final last = lastSpoken();
      if (last == null) return;
      lines[spokenIndex] = SpeechLine(last.text + suffix, last.style, last.intensity);
    }

    Future<void> passage(String text, {String? hint, bool infer = false, bool audible = true, bool sentenceStart = false}) async {
      var at = 0;
      // A leading cue moves the source offset without starting speech.
      // An audible word appends a line or replaces the last one.
      final precedingLine = lastSpoken();
      var separated = false;
      bool beginsSentence(String part) {
        final previous = lastSpoken();
        if (previous == null || sentenceStart && identical(previous, precedingLine)) return true;
        return (separated || part.trimLeft() != part) && _endsWith(previous.text, speechTerminals);
      }

      Future<void> speakWords(String part) async {
        if (!audible || current?.call() == false || part.trim().isEmpty) return;
        var words = clean(part);
        if (words.isEmpty) return;
        if (isSpeechPunctuation(words)) {
          attach(words);
          return;
        }
        final previous = lastSpoken();
        if (previous != null) {
          final startsPassage = identical(previous, precedingLine);
          final leadingPause = (startsPassage || part.trimLeft() != part) && (words.startsWith('...') || words.startsWith('…'));
          final prefix = (beginsSentence(part) || leadingPause) && _hasWords.hasMatch(words);
          final punctuation = prefix || _wordPrefix.hasMatch(words) ? null : _punctuation.firstMatch(words);
          if (punctuation != null) {
            attach(punctuation[0]!);
            words = words.substring(punctuation.end).trimLeft();
          } else if (quoteBreak && !_endsWith(previous.text, speechMarks)) {
            attach('.');
          }
        }
        quoteBreak = false;
        if (words.isEmpty) return;
        // A punctuation suffix belongs to the preceding span. Only actual
        // words can use a local classification or consume one of its reads.
        var style = _direction ?? hint;
        if (style == null && infer && mode == SpeechMode.automatic && _hasWords.hasMatch(words)) style = await _infer(words);
        if (intensity == 0 || engine == 'plain') style = 'neutral';
        style ??= 'neutral';
        // Bound native jobs and cloud requests even for tag-heavy output.
        if (lines.isNotEmpty && lines.last.text.isNotEmpty && (lines.last.style == style || lines.length >= 24)) {
          final last = lines.removeLast();
          // At the job limit, keep every remaining word but never let an
          // earlier direction spill past a reset or into another phrase.
          final combined = last.style == style ? style : 'neutral';
          lines.add(SpeechLine('${last.text} $words', combined, intensity));
        } else {
          lines.add(SpeechLine(words, style, intensity));
        }
        spokenIndex = lines.length - 1;
      }

      var opening = '';
      for (final m in SpeechCues.pattern.allMatches(text)) {
        final control = SpeechCues.read(m);
        if (control == null) continue;
        // In '?! [slow] Really?' keep the prefix for the words after the
        // control. A suffix such as '^^hello^^! [slow]' stays where it is.
        final before = text.substring(at, m.start);
        // A silent emoji before '?! [happy]' is not a word. Use the
        // same cleaned boundary as live buffering, keeping each match
        // paired with its own input offsets.
        final run = _openingRun.firstMatch(before) ?? (_endsWith(before.trimRight(), speechTerminals) ? _openingRun.firstMatch(clean(before)) : null);
        if (run != null && (run.start > 0 || beginsSentence(before))) {
          await speakWords(opening + run.input.substring(0, run.start));
          opening = ' ${run[1]} ';
        } else if (before.trim().isNotEmpty) {
          await speakWords(opening + before);
          opening = '';
        }
        if (before.isNotEmpty) separated = before.trimRight() != before;
        at = m.end;
        final (:direction, :sound, :pauseMs, :span) = control;
        if (span != null) {
          final outer = _direction;
          _direction = direction;
          // A scope can start a sentence even when the separating space
          // came before the opening delimiter. Pass it to the inner words.
          await passage(opening + span, hint: hint, audible: audible, sentenceStart: beginsSentence(span));
          separated = false;
          opening = '';
          _direction = outer;
        } else if (direction != null) {
          _direction = direction;
        } else if (audible && lines.length < 23 && intensity > 0) {
          if (sound != null && engine == 'eleven_v3') lines.add(SpeechLine('', 'neutral', intensity, sound: sound));
          if (pauseMs != null && pauses < 4 && (engine == 'zonos3' || engine == 'eleven_v3')) {
            if (pauseMs > 0) {
              lines.add(SpeechLine('', 'neutral', intensity, pauseMs: pauseMs.clamp(1, 2000)));
              pauses++;
            }
          }
        }
      }
      await speakWords(opening + text.substring(at));
    }

    String maskActions(String s) => ignoreActions ? SpeechFormatting(s).mask(keepOffsets: true) : s;
    final safe = _literals.protect(visibleSpeech(raw)).replaceAllMapped(SpeechCues.pattern, _quoteOutsideCue);
    final openingQuotes = _quote.allMatches(maskActions(safe)).map((m) => m.start).toSet();
    final spoken = _spokenWords(safe);
    final syntheticEnd = spoken.length - (moreDialogue ? 1 : 0);
    final syntheticStart = _boundary.dialogue ? 1 : 0;
    int previousNonSpace(int end) {
      var i = end - 1;
      while (i >= 0 && spoken[i] != '\n' && spoken[i].trim().isEmpty) {
        i--;
      }
      return i;
    }

    bool allowsAction(int left) {
      if (left < syntheticStart) return part.lineStart || _boundary.allowsAction;
      if (openingQuotes.contains(left)) return true;
      var last = left;
      while (last > 0 && _formatting.contains(spoken[last]) && !openingQuotes.contains(last)) {
        last = previousNonSpace(last);
      }
      return last >= 0 && (spoken[last] == '\n' || speechTerminals.contains(spoken[last]));
    }

    // Adjacent actions share the same boundary. Record the last accepted
    // action so repeated cues can be processed in a single pass.
    var lastActionEnd = -1;
    final text = SpeechFormatting(safe).replace((m) {
      // Fragments of a longer italic phrase are never standalone verbs.
      if (_boundary.italics && m.start == syntheticStart || part.moreItalics && m.end == syntheticEnd) return m.raw;
      // Asterisk directions use lower case. Keep *Happy* birthday intact.
      final key = SpeechCues.actionKey(m);
      if (key == null) return m.raw;
      // Only opening quotes indicate a cue. In "I am *happy*" the final
      // quote closes the sentence and the italicized word belongs to it.
      final left = previousNonSpace(m.start);
      var right = m.end;
      while (right < spoken.length && spoken[right] != '\n' && spoken[right].trim().isEmpty) {
        right++;
      }
      if (SpeechCues.directions.containsKey(key) && right < syntheticEnd && '"”'.contains(spoken[right]) && !openingQuotes.contains(right)) return m.raw;
      if (allowsAction(left) || left + 1 == lastActionEnd || openingQuotes.contains(right)) {
        lastActionEnd = m.end;
        // An action followed by a parenthetical must never create a
        // Markdown link, whose destination would disappear in clean().
        return safe.startsWith('(', m.end) ? '[$key] ' : '[$key]';
      }
      return m.raw;
    });
    final last = previousNonSpace(syntheticEnd);
    _boundary = (dialogue: moreDialogue, italics: part.moreItalics, allowsAction: allowsAction(last) || last + 1 == lastActionEnd);
    // Apply the mask once with both neighbors visible. A quotation
    // boundary must not reclassify a preceding action as an operator.
    final audibleText = maskActions(text);
    // Keep offsets stable while excluding cues and their scoped words from
    // the hint search. A phrase like <<whisper: Wait.>> is not an attribution.
    final narration = mode == SpeechMode.automatic
        ? text.replaceAllMapped(SpeechCues.pattern, (m) => SpeechCues.read(m) == null ? m[0]! : m[0]!.replaceAll(RegExp(r'[^"“”]'), ' '))
        : text;
    final quotes = _quote.allMatches(audibleText);
    var cursor = 0;
    var usedAttribution = 0;
    for (final match in quotes) {
      final before = audibleText.substring(cursor, match.start);
      final prior = lastSpoken();
      await passage(before, audible: !quotesOnly);
      // Hidden narration, pauses and directions don't separate spoken quotes.
      quoteBreak = cursor > 0 && identical(prior, lastSpoken());
      String? hint;
      if (mode == SpeechMode.automatic) {
        // A trailing attribution belongs to the preceding quote only. Leave
        // the rest of the narration available to guide the next speaker.
        final lead = narration.substring((match.start - _contextLength).clamp(cursor + usedAttribution, match.start), match.start);
        final after = narration
            .substring(match.end, (match.end + 90).clamp(0, narration.length))
            .replaceAllMapped(speechTitle, (m) => '${m[1]} ')
            .split(_clauseEnd)
            .first;
        final clause = after.replaceAll(_delimiters, '').trim();
        final subjectFirst = RegExp(r'^(?:he|she|they|i|we|you|(?:the|an?|my|his|her|their|our|your)\s+[\w-]+|[A-Z][\w-]*)\s+').hasMatch(clause);
        final verbFirst = _verbs.keys.any((v) => v.matchAsPrefix(clause.toLowerCase()) != null);
        // A split sentence ("Wait," she whispered, "please.") shares the
        // attribution. A new sentence ("Go." She smiled.) looks forward.
        final words = clean(_spokenWords(match[1]!, keepOffsets: false));
        final split = _endsWith(words, ',，') && _endsWith(clause, ',，');
        final capitalized = RegExp(r'^[A-Z][\w-]*\s+').hasMatch(clause);
        final newSentence = capitalized && _endsWith(words, speechTerminals) && (_endsWith(words, speechStops) || !_speechReport.hasMatch(clause));
        final trailing = !newSentence && (split || !_endsWith(clause, ':,：，')) && (subjectFirst || verbFirst);
        final attribution = trailing ? _narration(after) : null;
        usedAttribution = attribution == null || split ? 0 : after.length;
        hint = (attribution ?? _narration(lead, continuing: cursor == 0))?.style;
      }
      await passage(match[1]!, hint: hint, infer: true, sentenceStart: true);
      cursor = match.end;
      // A bounded call fragment can end with a synthetic closing quote.
      // Carry explicit delivery or its leading narration through the same
      // quote. A temporary scoped style has already been restored.
      _direction = moreDialogue && cursor == text.length ? _direction ?? hint : null;
    }
    final tail = audibleText.substring(cursor);
    await passage(tail, infer: cursor == 0, audible: !quotesOnly);
    if (current?.call() == false) return [];
    // Calls can split "She whispered." from the words it introduces.
    // Retain only a style and distance, never the narration or a consumed attribution.
    if (mode == SpeechMode.automatic) {
      final start = (tail.length - _contextLength).clamp(usedAttribution, tail.length);
      _precedingNarration = _narration(narration.substring(cursor + start), continuing: cursor == 0);
    }
    return lines;
  }
}
