// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/models/models.dart';

/// Offsets are UTF-16 on both Flutter and the web. Never rewrite the source
/// to highlight a match. This is an English editing aid, not attribution.
class SlopFinding {
  const SlopFinding(this.start, this.end, this.label, this.advice);

  final int start;
  final int end;
  final String label;
  final String advice;

  String note(String text) => '“${text.substring(start, end)}” — $advice';

  Map<String, Object> toJson(String text) => {'start': start, 'end': end, 'label': label, 'advice': advice, 'note': note(text)};
}

String normalizeSlopPhrase(String text) => text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

class SlopCheck {
  SlopCheck({
    Iterable<String> history = const [],
    Iterable<String> names = const [],
    String genre = '',
    Iterable<String> accepted = const [],
    this.script = false,
  }) : _accepted = accepted.map(normalizeSlopPhrase).toSet(),
       _names = _words.allMatches(names.join(' ')).map((m) => m[0]!.toLowerCase()).toSet(),
       _lyrical = RegExp(r'\b(fantasy|gothic|romance|poetry|lyrical)\b', caseSensitive: false).hasMatch(genre) {
    var remaining = 8000;
    // Newest first. Mask before taking a tail so a cut inside speech
    // cannot turn half a quote into narration.
    for (final passage in history.take(8)) {
      if (remaining <= 0) break;
      final visible = _narration(passage);
      final tail = visible.length <= remaining ? visible : visible.substring(visible.length - remaining);
      _count(tail, _prior);
      for (final (pattern, label, _) in _stock) {
        final n = pattern.allMatches(tail).length;
        if (n > 0) _prior[label] = (_prior[label] ?? 0) + n;
      }
      remaining -= tail.length;
    }
  }

  factory SlopCheck.forBeat(StoryProject p, int act, int scene, int beat) {
    Iterable<String> prior() sync* {
      for (var a = act; a >= 0; a--) {
        for (var s = a == act ? scene : (p.scenes[a]?.length ?? 0) - 1; s >= 0; s--) {
          final count = a == act && s == scene ? beat : p.beats['$a-$s']?.length ?? 0;
          for (var b = count - 1; b >= 0; b--) {
            final text = p.beatText(a, s, b);
            if (text != null && text.isNotEmpty) yield text;
          }
        }
      }
    }

    return SlopCheck(
      history: prior(),
      genre: [p.style.genre, ...p.selectedGenres].join(' '),
      names: p.cast.map((c) => c.name),
      script: p.storyFormat == StoryFormat.audioDrama,
    );
  }

  static bool isReply(ChatMessage m) =>
      !m.isUser &&
      m.characterId != '__director__' &&
      !m.isStatusBanner &&
      !m.isDirectorNarration &&
      m.activeMetadata?['is_dream'] != true &&
      m.activeMetadata?['is_chance_time_narration'] != true &&
      m.activeMetadata?['is_generated_image'] != true &&
      m.displayText.isNotEmpty;

  static List<SlopFinding> forReply(List<ChatMessage> messages, int index, {Iterable<String> accepted = const []}) {
    final reply = messages[index];
    Iterable<String> history() sync* {
      for (var i = index - 1; i >= 0; i--) {
        final m = messages[i];
        if (isReply(m) && m.characterId == reply.characterId && (reply.characterId != null || reply.sender == m.sender)) yield m.displayText;
      }
    }

    return SlopCheck(history: history(), names: [reply.sender], accepted: accepted).scan(reply.displayText);
  }

  final bool script;
  final bool _lyrical;
  final Set<String> _names;
  final Set<String> _accepted;
  final _prior = <String, int>{};

  static RegExp _pattern(String source) => RegExp(source, caseSensitive: false);
  static final _speech = RegExp(
    r'''["“][^"”]*(?:["”]|$)|‘(?:[^’\n]|’(?=\w))*(?:’|$)|(?:^|[\s(])'(?:[^'\n]|'(?=\w))*(?:'(?=\s|[.,!?)]|$)|$)''',
    multiLine: true,
  );
  static final _private = _pattern(r'\[\[voice:[^\]\n]*\]\]|<think>[\s\S]*?(?:</think>|$)');
  static final _words = RegExp(r"\b[a-zA-Z]{3,36}\b");
  static const _common = {
    'another',
    'because',
    'without',
    'through',
    'against',
    'between',
    'nothing',
    'something',
    'anything',
    'everything',
    'someone',
    'everyone',
    'herself',
    'himself',
    'themselves',
    'instead',
    'several',
    'already',
    'thought',
    'looking',
    'could',
    'should',
    'would',
    'before',
    'around',
    'really',
    'although',
    'towards',
    'whatever',
    'whether',
    'together',
  };
  static final _gestures = {
    'smirking': _pattern(r'\bsmirk(?:s|ed|ing)?\b'),
    'raising an eyebrow': _pattern(r'\b(?:rais(?:e[sd]?|ing)|arch(?:es|ed|ing)?|lift(?:s|ed|ing)?) (?:an?|one|his|her|their|both) eyebrows?\b'),
    'nodding': _pattern(r'\bnod(?:s|ded|ding)?\b'),
    'chuckling': _pattern(r'\bchuckl(?:e[sd]?|ing)\b'),
    'biting a lip': _pattern(r'\b(?:bit(?:es?|ing)?|chew(?:s|ed|ing)?) (?:on )?(?:her|his|their) (?:lower |bottom )?lip\b'),
    'a clenched jaw': _pattern(r'\bjaw (?:clench|tighten)(?:es|s|ed|ing)?\b'),
  };
  static final _stock = [
    (
      _pattern(r'\b(?:a )?(?:shiver|chill|shudder) (?:ran|runs|went|raced|crept) (?:up|down) (?:her|his|their|my|your) spine\b'),
      'Stock reaction',
      'Show what the character does in response to what just happened.',
    ),
    (
      _pattern(
        r"\b(?:let(?:s|ting)? out|releas(?:e[ds]?|ing)|exhal(?:e[ds]?|ing)) (?:a|the) breath (?:she|he|they|I|you) (?:didn['’]t know|hadn['’]t (?:known|reali[sz]ed)) (?:she|he|they|I|you)(?:['’]d| had been| was| were) (?:been )?holding\b",
      ),
      'Stock relief',
      'Show the first thing that changes once the tension lifts.',
    ),
    (
      _pattern(r"\bit (?:wasn['’]t|was not|isn['’]t|is not) [\w ’'\-]{1,50}[.?!—,] +it (?:was|is) (?:something|more|much)\b(?: else)?(?: entirely)?"),
      'Familiar reversal',
      'Name the feeling directly or give it a physical consequence.',
    ),
    (
      _pattern(
        r"\b(?:and )?for the first time in (?:years|months|weeks|ages|a long time|forever),? (?:she|he|they|I) felt (?:truly |really )?(?:alive|free|whole|at peace|safe)\b",
      ),
      'Familiar ending',
      'Try ending on a concrete choice that shows what has changed.',
    ),
    (
      _pattern(r'\b(?:little did (?:she|he|they|I) know|nothing would ever be the same(?: again)?|only time would tell|the rest (?:is|was) history)\b'),
      'Stock transition',
      'Let a detail or an unanswered question carry the transition.',
    ),
    (
      _pattern(r'\b(?:a palpable silence|the air was thick with|a testament to|a stark reminder of|hung (?:heavy )?in the air|eyes darkened with)\b'),
      'Familiar phrasing',
      'Replace the abstraction with something the viewpoint character notices.',
    ),
  ];
  static final _image = _pattern(r'\b(?:a |the )?(?:tapestry|symphony|kaleidoscope|cacophony|maelstrom|orchestra|mosaic|labyrinth) of\b');
  static final _sentence = RegExp(r'[^.!?\n]+');
  static final _simile = _pattern(r'\blike (?:a|an|the)\b');

  String _narration(String text) {
    String blank(Match m) => ' ' * (m.end - m.start);
    var result = text.replaceAllMapped(_private, blank);
    if (script) {
      result = result.replaceAllMapped(StoryDialogue.scriptLines, (m) => m[1]!.trim() == 'NARRATOR' ? ' ' * (m[0]!.length - m[2]!.length) + m[2]! : blank(m));
    }
    return result.replaceAllMapped(_speech, blank);
  }

  void _count(String prose, Map<String, int> counts, [void Function(Match, String, int, bool)? visit]) {
    void hit(Match m, String key, bool gesture) {
      final n = counts[key] = (counts[key] ?? 0) + 1;
      visit?.call(m, key, n, gesture);
    }

    for (final entry in _gestures.entries) {
      for (final match in entry.value.allMatches(prose)) {
        hit(match, entry.key, true);
      }
    }
    for (final match in _words.allMatches(prose)) {
      final word = match[0]!.toLowerCase();
      if (word.length < 7 || _common.contains(word) || _names.contains(word) || _gestures.values.any((g) => g.hasMatch(word))) continue;
      hit(match, word, false);
    }
  }

  /// Only controlled pattern labels and single dictionary-shaped tokens
  /// enter a new draft prompt. No sentences from prior chapters are copied.
  String get guidance {
    final habits = _prior.entries.where((e) {
      final pattern = _gestures.containsKey(e.key) || _stock.any((s) => s.$2 == e.key);
      return e.value >= (pattern ? 2 : 4);
    }).toList()..sort((a, b) => b.value.compareTo(a.value));
    if (habits.isEmpty) return '';
    return 'Recent narration repeats ${habits.take(4).map((e) => '“${e.key}”').join(', ')}. Vary these where natural. Preserve intentional motifs and dialogue.';
  }

  String notes(String text) {
    final suggestions = scan(text).take(3);
    if (suggestions.isEmpty) return '';
    return [
      'Optional narration edits. Keep dialogue and deliberate motifs intact.',
      for (final f in suggestions) '- “${text.substring(f.start, f.end)}” — ${f.advice}',
    ].join('\n');
  }

  /// A suggested edit must land on one marked passage, unambiguously.
  /// Never apply fuzzy substitutions or re-align speech by guessing.
  String? preview(String source, List<ProseEdit> edits) {
    final targets = _scan(source);
    final narration = _narration(source);
    final accepted = <({int start, int end, String replacement})>[];
    for (final edit in edits.take(8)) {
      final find = edit.find;
      final at = source.indexOf(find);
      if (at < 0 || find.isEmpty || at != source.lastIndexOf(find) || find.length > 500) continue;
      final end = at + find.length;
      if (narration.substring(at, end) != find || !targets.any((f) => at <= f.start && f.end <= end)) continue;
      final replacement = edit.replace;
      if (replacement.trim().isEmpty ||
          replacement.length > 500 ||
          replacement == find ||
          replacement.contains(RegExp(r'[\r\n"“”<>]|\[\[|[‘]')) ||
          find.contains('\n')) {
        continue;
      }
      if (accepted.any((e) => e.start < end && at < e.end)) continue;
      accepted.add((start: at, end: end, replacement: replacement));
    }
    if (accepted.isEmpty) return null;
    var result = source;
    accepted.sort((a, b) => b.start.compareTo(a.start));
    for (final edit in accepted) {
      result = result.replaceRange(edit.start, edit.end, edit.replacement);
    }
    Iterable<String> protected(String text) sync* {
      for (final m in _speech.allMatches(text)) {
        yield m[0]!.trim();
      }
      if (script) {
        for (final m in StoryDialogue.scriptLines.allMatches(text)) {
          yield m[1]!.trim() == 'NARRATOR' ? m[1]! : m[0]!;
        }
      }
    }

    if (protected(source).join('\u0000') != protected(result).join('\u0000')) return null;
    final remaining = _scan(result);
    if (remaining.length >= targets.length || remaining.any((f) => !targets.any((t) => t.label == f.label))) return null;
    return result;
  }

  List<SlopFinding> scan(String text) => _scan(text).take(8).toList();

  List<SlopFinding> _scan(String text) {
    final prose = _narration(text);
    final found = <SlopFinding>[];
    void add(Match m, String label, String advice) {
      if (found.length >= 32 || found.any((f) => f.start < m.end && m.start < f.end)) return;
      // A blanked quote or direction must never become part of an excerpt.
      if (text.substring(m.start, m.end) != m[0] || (_accepted.isNotEmpty && _accepted.contains(normalizeSlopPhrase(m[0]!)))) return;
      found.add(SlopFinding(m.start, m.end, label, advice));
    }

    for (final (pattern, label, advice) in _stock) {
      for (final m in pattern.allMatches(prose)) {
        add(m, label, advice);
      }
    }
    for (final sentence in _sentence.allMatches(prose)) {
      final line = sentence[0]!;
      final images = [..._image.allMatches(line), ..._simile.allMatches(line)]..sort((a, b) => a.start.compareTo(b.start));
      if (images.length < (_lyrical ? 3 : 2)) continue;
      final last = images.last;
      final m = _image.matchAsPrefix(prose, sentence.start + last.start) ?? _simile.matchAsPrefix(prose, sentence.start + last.start);
      if (m != null) add(m, 'Layered imagery', 'Several comparisons compete here. Keep the image that best fits the scene.');
    }

    final counts = {..._prior};
    final flagged = <String>{};
    _count(prose, counts, (m, key, n, gesture) {
      final local = n - (_prior[key] ?? 0);
      if ((local < 3 && n < (gesture ? 3 : 5)) || (_accepted.isNotEmpty && _accepted.contains(normalizeSlopPhrase(m[0]!))) || !flagged.add(key)) return;
      if (gesture) {
        add(m, 'Repeated gesture', 'This gesture appears at least $n times in recent narration. Try a different action or let the dialogue stand.');
      } else {
        add(m, 'Repeated word', 'This word appears at least $n times in recent narration. Keep it if the repetition is deliberate.');
      }
    });
    found.sort((a, b) => a.start.compareTo(b.start));
    return found;
  }
}
