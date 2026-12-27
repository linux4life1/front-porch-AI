// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import '../../utils/reasoning_markers.dart';
import '../../utils/think_tags.dart';
import 'speech_links.dart';

/// Filter asides before reading directions or counting quotation marks. A
/// sentence boundary, nested [cue] or arbitrarily long aside must not reveal
/// its remaining words. Only the outer delimiter kind and depth carry over.
class _Asides {
  static final _open = RegExp(r'[\[(]OOC:', caseSensitive: false);
  int _depth = 0;
  String _left = '', _right = '';

  String filter(String text) {
    final out = StringBuffer();
    var at = 0;
    while (at < text.length) {
      if (_depth == 0) {
        final start = text.indexOf(_open, at);
        if (start < 0) {
          out.write(text.substring(at));
          break;
        }
        out.write(text.substring(at, start));
        out.write(' ');
        _left = text[start];
        _right = _left == '[' ? ']' : ')';
        _depth = 1;
        at = start + 5;
      } else {
        if (text[at] == _left) _depth++;
        if (text[at] == _right) _depth--;
        at++;
      }
    }
    return out.toString();
  }
}

/// Only an outer pair of single stars can be a shorthand action. Keep
/// nested emphasis together so a hidden direction cannot escape its aside.
typedef SpeechAction = ({int start, int end, String raw, String? verb});

/// Playback and the streaming formatter must agree on the same controls.
/// In `[neutral]*2 guards*`, the direction ends before the aside.
abstract final class SpeechCues {
  // Only actions have italic shorthand. Adjectives such as *slow* and
  // *happy* are ordinary prose. Use explicit [slow] or [happy] instead.
  static const _deliveryActions = {
    'whispered': 'whisper',
    'whispers': 'whisper',
    'whispering': 'whisper',
    'shouts': 'loud',
    'shouting': 'loud',
    'yells': 'loud',
  };
  static const _soundActions = {
    'laugh': 'laughs',
    'sigh': 'sighs',
    'chuckle': 'chuckles',
    'gasp': 'gasps',
    'cough': 'coughs',
    'breath': 'breathes',
    'giggle': 'giggles',
    'exhale': 'exhales',
    'inhale': 'inhales',
  };

  // A shorthand action must also be recognized by the bracket parser.
  static final _actions = {..._deliveryActions.keys, ..._soundActions.values};
  static final _sounds = {..._soundActions, for (final verb in _soundActions.values) verb: verb};

  static String? actionKey(SpeechAction m) => _actions.contains(m.verb) ? m.verb : null;

  // SpeechLinks has already removed destinations. A remaining parenthesis
  // after a cue is prose, including a phrase that spans call sentences.
  static final pattern = RegExp(r'<<([^<>\n]{1,320})>>|\[\[([^\[\]\n]{1,64})\]\]|\[([a-zA-Z ]{1,32})\]|\^\^([^^\n]{1,256})\^\^');
  static bool isDoubleCue(String label) {
    final cue = pattern.matchAsPrefix(label);
    return cue != null && cue.end == label.length && cue[2] != null && read(cue) != null;
  }

  static const directions = {
    ..._deliveryActions,
    'whisper': 'whisper',
    'loud': 'loud',
    'shout': 'loud',
    'slow': 'slow',
    'slowly': 'slow',
    'fast': 'fast',
    'quickly': 'fast',
    'happy': 'happy',
    'joy': 'happy',
    'excited': 'happy',
    'sad': 'sad',
    'angry': 'angry',
    'calm': 'calm',
    'warm': 'calm',
    'scared': 'scared',
    'afraid': 'scared',
    'nervous': 'scared',
    'confused': 'confused',
    'surprised': 'surprised',
    'neutral': 'neutral',
    'emphasis': 'emphasis',
  };
  // Narration and playback must agree on which tokens are real controls.
  // Unknown bracketed prose and ordinary shift operators remain text.
  static ({String? direction, String? sound, int? pauseMs, String? span})? read(Match m) {
    if (m[4] != null) return (direction: 'emphasis', sound: null, pauseMs: null, span: m[4]);
    final angle = m[1];
    final colon = angle?.indexOf(':') ?? -1;
    if (angle != null && colon >= 0) {
      final direction = directions[angle.substring(0, colon).trim().toLowerCase()];
      return direction == null ? null : (direction: direction, sound: null, pauseMs: null, span: angle.substring(colon + 1));
    }
    final key = (angle ?? m[2] ?? m[3]!).trim().toLowerCase();
    final direction = directions[key];
    final sound = _sounds[key];
    final pause = key == 'pause'
        ? 400
        : RegExp(r'^pause \d{1,5}$').hasMatch(key)
        ? int.parse(key.substring(6))
        : null;
    if (direction == null && sound == null && pause == null) return null;
    return (direction: direction, sound: sound, pauseMs: pause, span: null);
  }
}

class SpeechFormatting {
  SpeechFormatting(this.text, {int waitForCloser = 0}) {
    // Prefer an unambiguous matching star, even if a quotation or nested
    // emphasis separates it from an operator like qty*(cost). Only an
    // otherwise unmatched opening can end before a parenthetical aside.
    Set<int>? fallback;
    if (text.contains('*(')) {
      final paired = SpeechFormatting._operators(text);
      fallback = {for (final frame in paired._stack) frame.start};
    }
    _scan(text, fallback: fallback, waitForCloser: waitForCloser);
  }

  SpeechFormatting._operators(this.text) {
    _scan(text, fallback: const {});
  }

  // When an open action outgrows the normal buffer, scan only the
  // incoming sentence for closure. Sentences are separated by whitespace.
  void _scan(String text, {int offset = 0, Set<int>? fallback, int waitForCloser = 0}) {
    final trackOnly = offset != 0;
    if (!text.contains('*')) return;
    // A recognized control can immediately open or follow an action.
    // Unknown bracketed text such as array[i] can still be an operand.
    final controls = <int>{};
    // A bracket cue may itself be inside an angle or caret span.
    for (final bracket in _brackets.allMatches(text)) {
      final match = SpeechCues.pattern.matchAsPrefix(text, bracket.start);
      if (match != null && SpeechCues.read(match) != null) {
        controls
          ..add(match.start)
          ..add(match.end);
      }
    }
    for (final m in _stars.allMatches(text)) {
      var at = m.start;
      // Standalone rules, censored words and spaced operators are literal.
      final right = m.end == text.length ? '' : text[m.end];
      final (:canOpen, :canClose, :punctBefore) = _flanks(text, m);
      final open = _stack.lastOrNull;
      final extra = m.end - at - (open?.length ?? 0);
      final adjacent = _stack.isNotEmpty && canClose && canOpen && extra > 0 && extra <= 3;
      // An actual shorthand like *whispers* can touch a countdown or a
      // parenthetical. A variable such as rate*(days+1) cannot close it.
      final localStart = open == null ? -1 : open.start - offset;
      final verb =
          open != null && localStart >= 0 && open.length == 1 && at - localStart <= 32 && SpeechCues._actions.contains(text.substring(localStart + 1, at));
      final byCue = controls.contains(at) || controls.contains(m.end);
      if (!byCue && !verb && _operator.matchAsPrefix(text, at) != null) {
        // An in-word run is literal unless the next delimiter can close
        // the proposed second span, as in **bold***italic*. Do not pair
        // a censored word with a different word in the next quotation.
        final next = text.indexOf('*', m.end);
        final closer = next < 0 ? null : _stars.matchAsPrefix(text, next);
        final confirms =
            closer != null &&
            closer.end - next == extra &&
            _flanks(text, closer).canClose &&
            (controls.contains(next) || controls.contains(closer.end) || _operator.matchAsPrefix(text, next) == null);
        final shared = adjacent && confirms && _letters.matchAsPrefix(text, at) != null;
        // Resolve ordinary stage directions and *f*(x) locally. A later
        // footnote star in the dialogue cannot be their closing marker.
        // For ambiguous operands, prefer a real closer and only use an
        // unmatched opening at turn end or before its lookahead expires.
        var closes = false;
        if (right == '(' && canClose && open != null && extra == 0) {
          final quote = _asideBeforeQuote.matchAsPrefix(text, m.end);
          final single = localStart >= 0 && at - localStart == open.length + 1 && !punctBefore && _letter.matchAsPrefix(text, at - 1) != null;
          final unmatched = fallback == null || fallback.contains(open.start);
          final function = single && _function.matchAsPrefix(text, m.end) != null;
          if (function || quote == null) {
            closes = single && (function || unmatched) && _argumentCloser.matchAsPrefix(text, m.end) == null;
          } else {
            final delivery = _deliveryAside.hasMatch(quote[1]!.trim());
            closes = delivery || unmatched && text.length - localStart >= waitForCloser && (single || _mathArgument.matchAsPrefix(text, at) == null);
          }
        }
        if (!shared && !closes) continue;
      }
      // Adjacent actions can share a run of stars. Close only as many
      // markers as were opened, then use the remainder for the next one.
      while (canClose && _stack.isNotEmpty && _stack.last.length <= m.end - at) {
        final frame = _stack.removeLast();
        at += frame.length;
        if (trackOnly) {
          // A complete outer pair releases the buffer for normal parsing.
          if (_stack.isEmpty) return;
          continue;
        }
        _recordSpan(frame.start, at, frame.length);
      }
      // A shared opening can close in stages, as in ***Wait.** More.*
      // Record the inner pair now, even if the outer one never closes.
      if (canClose && _stack.isNotEmpty && at < m.end) {
        final frame = _stack.last;
        final closed = m.end - at;
        final remaining = frame.length - closed;
        if (!trackOnly) _recordSpan(frame.start + remaining, m.end, closed);
        _stack.last = (start: frame.start, length: remaining);
        continue;
      }
      if (canOpen && at < m.end && m.end - at <= 3) {
        if (!trackOnly && _stack.isEmpty) _openAt = at;
        _stack.add((start: offset + at, length: m.end - at));
        // A cue can immediately follow an opening run. Remember which
        // stars actually open an aside while both neighbors are visible.
        if (!trackOnly && (right == '^' || right == '<')) _openBeforeCue[m.end] = at;
      }
    }
  }

  // A completed outer action subsumes all its inner pairs. Until it
  // closes, the inner pairs still control what is audible on their own.
  void _recordSpan(int start, int end, int width) {
    while (_spans.isNotEmpty && _spans.last.start > start) {
      _spans.removeLast();
    }
    _spans.add((start: start, end: end, single: width == 1));
  }

  // Apply the same opening and closing rules when looking ahead as
  // when consuming a run. For instance, the stars in a quoted **word**
  // can open emphasis without closing an earlier word.
  static ({bool canOpen, bool canClose, bool punctBefore}) _flanks(String text, Match run) {
    final before = run.start;
    final after = run.end;
    final spaceBefore = before == 0 || text[before - 1].trim().isEmpty;
    final spaceAfter = after == text.length || text[after].trim().isEmpty;
    final punctBefore = _leftMark.matchAsPrefix(text, before) != null;
    final punctAfter = _rightMark.matchAsPrefix(text, after) != null;
    return (
      canOpen: !spaceAfter && (spaceBefore || punctBefore || !punctAfter),
      canClose: !spaceBefore && (spaceAfter || punctAfter || !punctBefore),
      punctBefore: punctBefore,
    );
  }

  // A quote after an operand does not turn 2**(3+4) or rate*(n)
  // into a closed action. Parentheticals such as (quietly) still
  // close ordinary prose before a quotation.
  static final _mathArgument = RegExp(r'\*+\(\s*(?:[+−.-]?\p{N}|[\p{L}\p{M}_]\s*\)|[\p{L}\p{M}\p{N}_]+\s*[-+−*/×÷^%])', unicode: true);
  static final _argumentCloser = RegExp(r'\([^()\n]{1,120}\)\*');
  static final _letter = RegExp(r'\p{L}', unicode: true);
  static final _function = RegExp(r'\(\s*[\p{L}\p{M}_]\s*\)', unicode: true);
  static final _deliveryAside = RegExp(
    r'^(?:quietly|softly|loudly|slowly|quickly|calmly|gently|happily|sadly|angrily|nervously|in a whisper)$',
    caseSensitive: false,
  );
  static final _asideBeforeQuote = RegExp(r'\(([^()\n]{1,120})\)\s+(?=["“])');
  static final _brackets = RegExp(r'\[');
  static final _stars = RegExp(r'\*+');
  static final _leftMark = RegExp(r'(?<=[\p{P}\p{S}])', unicode: true);
  static final _rightMark = RegExp(r'[\p{P}\p{S}]', unicode: true);
  static final _letters = RegExp(r'(?<=[\p{L}\p{M}])\*+(?=[\p{L}\p{M}])', unicode: true);
  // Match complete Unicode operands on either side, including censored
  // words, closing and opening brackets, signs and decimal fractions.
  static final _operator = RegExp(r'(?<=[\p{L}\p{M}\p{N}\p{Pe}])\*+(?=[+−-]?(?:[\p{L}\p{M}\p{Ps}]|[.,]?\p{N}))', unicode: true);
  final String text;
  final _spans = <({int start, int end, bool single})>[];
  int _openAt = 0;
  final _stack = <({int start, int length})>[];
  final _openBeforeCue = <int, int>{};

  // After the live lookahead expires, keep confirmed spans intact.
  // Unpaired stars in the tail have the same cleanup as underscores.
  String expireOpeners(int maxAge) {
    final out = StringBuffer();
    var cursor = 0;
    for (final frame in _stack) {
      // A new aside can start in the very sentence that exhausts an
      // older one's lookahead. Its closing mark may still be on the way.
      if (text.length - frame.start < maxAge) break;
      out
        ..write(text.substring(cursor, frame.start))
        ..write('_' * frame.length);
      cursor = frame.start + frame.length;
    }
    return (out..write(text.substring(cursor))).toString();
  }

  bool get unfinished => _stack.isNotEmpty;
  // Keep artificial delimiters distinct and attached to non-space text.
  // The usual speech cleanup removes the Markdown underscores.
  String get opening => _stack.map((frame) => "${'*' * frame.length}_ ").join();
  String get closing => _stack.reversed.map((frame) => " _${'*' * frame.length}").join();

  String replace(String Function(SpeechAction) write) {
    if (_spans.isEmpty) return text;
    final out = StringBuffer();
    var cursor = 0;
    for (final span in _spans) {
      out.write(text.substring(cursor, span.start));
      final raw = text.substring(span.start, span.end);
      final verb = span.single ? raw.substring(1, raw.length - 1).trim() : null;
      out.write(write((start: span.start, end: span.end, raw: raw, verb: verb)));
      cursor = span.end;
    }
    return (out..write(text.substring(cursor))).toString();
  }

  String mask({bool keepOffsets = false}) => replace((span) => keepOffsets ? ' ' * span.raw.length : ' ');
}

// The chat splitter can end a chunk at "Dr." in a trailing speech tag.
// Keep the title and name together in streaming and full-message playback.
final speechTitle = RegExp(r'\b(Dr|Mr|Mrs|Ms|Prof|St)\.(?=\s|$)');

// Keep complete controls and the still-open suffix of any viable control
// together. The limits match the delivery grammar, including emphasis.
final _boundary = RegExp(r'<<[^<>\n]{0,320}(?:>>|$)|\^\^[^^\n]{0,256}(?:\^\^|$)|\[\[[^\[\]\n]{0,64}\]\]|\[[a-zA-Z ]{1,32}\]|\s+');
// Skip closed spans before looking for an unfinished one on the last line.
final _emphasis = RegExp(r'\^\^[^^\n]{1,256}\^\^|(\^\^[^^\n]{0,256})$');
final _quotes = RegExp(r'["“”]');

/// The two closing marks used to balance a streaming fragment and the
/// original line ending belong to that fragment, even after buffering.
class SpeechPassage {
  const SpeechPassage(this.text, {this.moreDialogue = false, this.moreItalics = false, this.lineStart = false}) : _filtered = false;
  const SpeechPassage._visible(this.text, {this.moreDialogue = false, this.moreItalics = false, required this.lineStart}) : _filtered = true;
  final bool _filtered;
  final String text;
  final bool moreDialogue;
  final bool moreItalics;
  final bool lineStart;

  // A streamed passage has already gone through the stateful Markdown
  // scan. Running it twice would reinterpret escaped cues and split fences.
  String get visible => _filtered ? text : SpeechLinks(SpeechCues.isDoubleCue).push(_Asides().filter(stripThinkTags(text)), last: true);
}

/// Call sentences can end mid-quote or mid-direction. Rejoin the visible
/// passage. Thoughts and OOC text are discarded before buffering.
Stream<SpeechPassage> speechPassages(Stream<String> sentences, {required bool ignoreActions, required bool Function(String) needsWords}) {
  final thoughts = ReasoningMarkerRewriter(keep: false);
  final asides = _Asides();
  final links = SpeechLinks(SpeechCues.isDoubleCue);
  var pending = '';
  // A temporary closing star could hide words or suppress later cues.
  // Keep the undecided passage until the actual closing star
  // or the end of this turn, without rescanning the accumulated words.
  // A malformed reply cannot postpone speech for the rest of a call.
  // Wait at most this many UTF-16 units plus the arriving sentence.
  const maxLookahead = 8192;
  final undecided = StringBuffer();
  SpeechFormatting? tracking;
  var separator = ' ';
  var lineStart = true;
  // A quote or unfinished cue inside a hidden action cannot keep the next
  // sentence waiting. Use the same visibility rule on either side of a cut.
  String visibleMarks(SpeechFormatting markup) => ignoreActions ? markup.mask() : markup.text;

  void flush(EventSink<SpeechPassage> out) {
    if (pending.isNotEmpty) out.add(SpeechPassage._visible(pending, lineStart: lineStart));
    pending = '';
    lineStart = separator == '\n';
  }

  void releasePrefix(EventSink<SpeechPassage> out, SpeechFormatting full) {
    // Prefer a word boundary with room left for a closing quote and its
    // attribution. A very long word can instead end right before a cue.
    // A newer, unconfirmed action must remain wholly in the suffix.
    // Release earlier speech even when there are overlapping openers.
    final limit = full.unfinished ? full._openAt : pending.length;
    var cut = 0;
    for (final m in _boundary.allMatches(pending.substring(0, limit))) {
      if (m.start > limit - 128 && cut >= limit - 1536) break;
      if (m[0]!.trim().isEmpty || m[0]!.startsWith('<<') || m[0]!.startsWith('^^')) cut = m.start;
    }
    if (cut < limit - 1536) cut = limit;
    // Leave opening stars with their cue. A prefix ending on those
    // stars would see them as literal and lose the filter on the suffix.
    cut = full._openBeforeCue[cut] ?? cut;
    final prefix = pending.substring(0, cut).trimRight();
    final rest = pending.substring(cut).trimLeft();
    final markup = SpeechFormatting(prefix);
    final balanced = prefix + markup.closing;
    final visible = ignoreActions ? SpeechFormatting(balanced).mask() : balanced;
    final quote = _quotes.allMatches(visible).length.isOdd ? '"' : '';
    // Balance each independently parsed fragment without modifying chat.
    out.add(SpeechPassage._visible('$balanced$quote', moreDialogue: quote.isNotEmpty, moreItalics: markup.unfinished, lineStart: lineStart));
    lineStart = rest.isEmpty ? separator == '\n' : pending.substring(prefix.length, pending.length - rest.length).contains('\n');
    pending = quote + markup.opening + rest;
  }

  void consume(String text, EventSink<SpeechPassage> out, {bool last = false}) {
    final visible = links.push(asides.filter(text), last: last);
    final part = visible.trim();
    final newline = RegExp(r'\n\s*$').hasMatch(visible);
    if (part.isEmpty && !newline) return;
    if (tracking != null) {
      if (part.isNotEmpty) {
        undecided
          ..write(separator)
          ..write(part);
        tracking!._scan(part, offset: undecided.length - part.length, waitForCloser: maxLookahead);
      }
      if (tracking!.unfinished && undecided.length - tracking!._openAt < maxLookahead) {
        separator = newline ? '\n' : ' ';
        return;
      }
      pending = undecided.toString();
      tracking = null;
      undecided.clear();
    } else if (part.isNotEmpty) {
      pending = pending.isEmpty ? part : '$pending$separator$part';
    }
    separator = newline ? '\n' : ' ';
    // A thought or OOC fragment can leave a quotation at the end of
    // any chunk. Only the end of the stream confirms the final tail.
    SpeechFormatting scan() => SpeechFormatting(pending, waitForCloser: last ? 0 : maxLookahead);
    var markup = scan();
    if (markup.unfinished && pending.length - markup._openAt >= maxLookahead) {
      pending = markup.expireOpeners(maxLookahead);
      markup = scan();
    }
    if (markup.unfinished && markup._openAt > 2048) {
      releasePrefix(out, markup);
      markup = scan();
    }
    final marks = visibleMarks(markup);
    // A literal operator must not delay the rest of the call once the
    // opening marker can no longer form a valid single-line span.
    final openSpan = !newline && (RegExp(r'<<[^<>\n]{0,320}$').hasMatch(marks) || _emphasis.allMatches(marks).lastOrNull?.group(1) != null);
    if (openSpan ||
        !newline && marks.length <= 2048 && needsWords(marks) ||
        _quotes.allMatches(marks).length.isOdd ||
        markup.unfinished ||
        marks.endsWith('.') && speechTitle.allMatches(marks).lastOrNull?.end == marks.length) {
      if (pending.length > 2048) {
        if (markup.unfinished) {
          tracking = markup;
          undecided.write(pending);
          pending = '';
        } else {
          releasePrefix(out, markup);
        }
      }
      return;
    }
    flush(out);
  }

  return sentences.transform(
    StreamTransformer<String, SpeechPassage>.fromHandlers(
      handleData: (part, out) {
        final normal = part.replaceAllMapped(RegExp(r'</?think>', caseSensitive: false), (m) => m[0]!.toLowerCase());
        consume(thoughts.push('$normal '), out);
      },
      handleDone: (out) {
        consume(thoughts.finish(), out, last: true);
        if (tracking != null) pending = undecided.toString();
        flush(out);
        out.close();
      },
    ),
  );
}
