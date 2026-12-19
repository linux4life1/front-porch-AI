// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:front_porch_ai/models/models.dart';

import '../storage/settings/tts_settings.dart';
import '../tts_playback/tts_text.dart' show sanitizeTtsText, ttsProtectedSpans;

/// Role id, not a name, survives spelling changes. Keys bind each choice to
/// its quote and offset. Continuing a message preserves an unchanged prefix.
typedef SpeechPart = ({String text, String? voice});
typedef Dialogue = ({String key, String text, String? name, String role, String? automatic});

class ScenarioSpeech {
  const ScenarioSpeech(this.parts, this.dialogue, this.suggestions, this.cast);
  final List<SpeechPart> parts;
  final List<Dialogue> dialogue;
  final List<String> suggestions;
  final ScenarioCast cast;

  Map<String, dynamic> toJson() => {
    'dialogue': [
      for (final d in dialogue) {'key': d.key, 'text': d.text, 'role': d.role, 'name': d.name, 'automatic': d.automatic},
    ],
    'suggestions': suggestions,
    'cast': cast.toJson(),
    'parts': [
      for (final p in parts) {'text': p.text, 'voiceKey': p.voice},
    ],
  };
}

const _verbs =
    r'(?:said|says|asked|asks|replied|replies|called|calls|whispered|whispers|cried|cries|shouted|shouts|answered|answers|muttered|mutters|added|adds|yelled|yells)';
const _words = r"[\p{L}\p{M}][\p{L}\p{M}'’.-]*(?:[ \t]+[\p{L}\p{M}][\p{L}\p{M}'’.-]*){0,4}";
final _tagged = RegExp(r'^(' + _words + r'):[ \t]+(.+)$', unicode: true);
final _quotes = RegExp(r'“[^”\n]+”|"[^"\n]+"');
final _sentenceEnd = RegExp(r'(?:[\p{L}\p{M}]*\.|[!?;”"])(?=\s+)', unicode: true);
final _before = RegExp(r'^(' + _words + r')\s+' + _verbs + r'[, :]*$', unicode: true, caseSensitive: false);
final _after = RegExp(r'^\s*[,—-]?\s*(' + _words + r')\s+' + _verbs + r'\b', unicode: true, caseSensitive: false);
final _inverted = RegExp(r'^\s*[,—-]?\s*' + _verbs + r'\s+(' + _words + r')', unicode: true, caseSensitive: false);
const _abbreviation = r'(?:\p{Lu}|Dr|Mr|Mrs|Ms|Prof|Capt|Rev|Lt|Sgt|Gen|Col|St)\.';
final _trailingPronoun = RegExp(r'\b(?:am|was|have|had|did|do|can|could|would|will|should) I\.$');
final _title = RegExp(r'^' + _abbreviation + r'$', unicode: true, caseSensitive: false);
final _proper = RegExp(r"^(?:" + _abbreviation + r" ){0,2}\p{Lu}[\p{L}\p{M}'’-]*(?: \p{Lu}[\p{L}\p{M}'’-]*){0,3}$", unicode: true);
final _competing = RegExp(r'\b(?:and|or|versus|vs)\b|[&/]', caseSensitive: false);
final _endMark = RegExp(r'\.$');
final _pronouns = RegExp(
  r'^(?:he|she|it|they|i|we|you|someone|somebody|narrator|user|system|scene|note|unknown|voice|a|an|the)$',
  caseSensitive: false,
);

// Never start inside a name such as Dr. Owen or scan past the start of
// another sentence. The same boundary rule applies on both sides of a quote.
Iterable<int> _sentenceEnds(String context) sync* {
  for (final boundary in _sentenceEnd.allMatches(context)) {
    final token = boundary[0]!;
    // Distinguish “So did I.” from a name like “I. Owen”.
    if (!_title.hasMatch(token) || (token == 'I.' && _trailingPronoun.hasMatch(context.substring(0, boundary.end)))) yield boundary.end;
  }
}

String? _attribution(String left, String right, Set<String> known, {required bool clipped}) {
  final start = _sentenceEnds(left).lastOrNull ?? (clipped ? null : 0);
  final before = start == null ? null : _before.firstMatch(left.substring(start).trimLeft())?.group(1);
  right = right.substring(0, _sentenceEnds(right).firstOrNull ?? right.length);

  final cue = _after.firstMatch(right);
  // A cue introducing the next quote cannot also identify this one.
  final after = cue == null || RegExp(r'^[, :]*[“"]').hasMatch(right.substring(cue.end)) ? null : cue.group(1);
  final cueAfter = _inverted.firstMatch(right);
  final inverted = cueAfter?.group(1);
  String? named = after;
  if (inverted != null) {
    // "Wait," said Captain Vale from the bridge.
    final tokens = inverted.split(RegExp(r'[ \t]+'));
    // A partial match can be the first name in a list ("said Cap, Owen
    // and Mara"). Require a complete cue before considering any prefix.
    final tail = right.substring(cueAfter!.end);
    if (!RegExp(r'^\s*(?:$|[.!?;“"]|,\s*[“"])').hasMatch(tail) || _title.hasMatch(tokens.last)) return null;
    final phrase = tokens.join(' ').replaceFirst(_endMark, '');
    if (_competing.hasMatch(phrase) && !known.contains(phrase.toLowerCase())) return null;
    final words = phrase.split(' ');
    while (words.isNotEmpty && !known.contains(words.join(' ').toLowerCase()) && !_proper.hasMatch(words.join(' '))) {
      words.removeLast();
    }
    if (words.isNotEmpty) named = words.join(' ');
  }
  if (named != null && before != null && named.toLowerCase() != before.toLowerCase()) return null;
  final speaker = named ?? before;
  if (speaker != null && _competing.hasMatch(speaker) && !known.contains(speaker.toLowerCase())) return null;
  return speaker;
}

const castBreaksKey = 'scenario_voice_breaks';

String _boundary(String text, int from, int end) => '$end:' + sha256.convert(utf8.encode(text.substring(from, end))).toString();

/// Continue joins the visible prose with a space. Retain the actual boundaries
/// separately, so an appended passage cannot extend a label or change a cue.
/// Each digest covers only the newly completed passage, keeping validation linear.
List<int>? _verifiedBreaks(String text, Object? saved) {
  if (saved == null) return const [];
  if (saved is! List || saved.length > 128 || text.length > 65536) return null;
  final result = <int>[];
  var from = 0;
  for (final item in saved) {
    if (item is! String || item.length > 80) return null;
    final end = int.tryParse(item.split(':').first);
    if (end == null || end <= from || end >= text.length || item != _boundary(text, from, end)) return null;
    result.add(end);
    from = end;
  }
  return result;
}

void rememberCastPrefix(ChatMessage message, String? prefix) {
  final text = message.displayText;
  if (prefix == null || prefix.isEmpty || text.length > 65536 || text.length <= prefix.length || !text.startsWith(prefix)) return;
  final prior = message.activeMetadata?[castBreaksKey];
  final ends = _verifiedBreaks(prefix, prior);
  if (ends == null || ends.length >= 128) return;
  message.activeMetadata = {
    ...?message.activeMetadata,
    castBreaksKey: [if (prior is List) ...prior, _boundary(prefix, ends.lastOrNull ?? 0, prefix.length)],
  };
}

Iterable<({int offset, String text})> _passageLines(String text, List<int> breaks) sync* {
  var start = 0;
  for (final end in [...breaks, text.length]) {
    final passage = text.substring(start, end).trimLeft();
    var offset = end - passage.length;
    for (final line in passage.split('\n')) {
      yield (offset: offset, text: line);
      offset += line.length + 1;
    }
    start = end;
  }
}

/// This is the only attribution pass, shared by the editor, autoplay and web.
/// Only explicit labels or speech verbs can select a role. Ambiguous prose
/// remains with the narrator, including mentions of a speaker by name.
ScenarioSpeech planScenarioSpeech(
  String text,
  ScenarioCast cast, {
  required Iterable<String> available,
  String? narrator,
  String? effectiveNarrator,
  Object? breaks,
  TtsSettings? filters,
  Map<String, String> picks = const {},
  bool editing = false,
  Iterable<CharacterCard> present = const [],
}) {
  ScenarioSpeech fallback() => ScenarioSpeech([(text: text, voice: narrator)], [], [], cast);
  if (text.length > 65536 || cast.mode == 'narrator') return fallback();
  final boundaries = _verifiedBreaks(text, breaks);
  if (boundaries == null) return fallback();
  final voices = available.where((v) => v.isNotEmpty).toSet();
  final roles = [...cast.roles];
  final byName = {
    for (final role in roles)
      for (final n in role.names) n: role,
  };
  final byId = {for (final role in roles) role.id: role};
  if (!editing && picks.values.any((id) => id.isNotEmpty && !byId.containsKey(id))) return fallback();
  final guests = <String, String?>{};
  for (final member in present) {
    final key = member.name.trim().toLowerCase();
    guests[key] = guests.containsKey(key) ? null : member.ttsVoice;
  }
  final known = {...byName.keys, ...guests.keys};
  final reserved = {narrator, effectiveNarrator, ...roles.map((r) => r.voice), ...guests.values};
  // Personal recordings require an explicit choice. Discovery runs outside
  // the recording library's assignment lock, including during replay.
  final pool = voices.where((v) => !v.startsWith('zonos-ref-') && !reserved.contains(v)).take(maxCastRoles).toList();
  var nextVoice = 0;
  final parts = <SpeechPart>[];
  final dialogue = <Dialogue>[];
  final suggestions = <String, String>{};
  void add(String body, String? voice) {
    if (body.isEmpty) return;
    if (parts.isNotEmpty && parts.last.voice == voice) {
      body = parts.removeLast().text + body;
    }
    parts.add((text: body, voice: voice));
  }

  // A split inside a bracketed note, action or link would defeat filtering.
  // Keep the original text and offsets available for replay and corrections.
  final ignoreAsterisks = filters?.ttsIgnoreAsterisks ?? false;
  final protected = List<bool>.filled(text.length + 1, false);
  for (final range in ttsProtectedSpans(text, ignoreAsterisks: ignoreAsterisks)) {
    protected.fillRange(range.start + 1, range.end, true);
  }
  var cursor = 0;
  void quote(int start, int end, String? name) {
    final body = text.substring(start, end);
    final key = '$start:' + sha256.convert(utf8.encode(body)).toString();
    var lower = name?.toLowerCase();
    if (name != null &&
        (name.length > 64 || _pronouns.hasMatch(name) || (!known.contains(lower) && (_competing.hasMatch(name) || !_proper.hasMatch(name))))) {
      lower = null;
      name = null;
    }
    // A complete label can itself be a silent action or OOC note. Only
    // speech that reaches the engine may consume a voice or suggest a name.
    final muted =
        protected[start] ||
        protected[end] ||
        sanitizeTtsText(
          body,
          replaceCurlyQuotes: filters?.ttsReplaceCurlyQuotes ?? false,
          ignoreAsterisks: ignoreAsterisks,
          narrateQuotedOnly: filters?.ttsNarrateQuotedOnly ?? false,
        ).isEmpty;
    final pick = picks[key];
    final matched = byName[lower];
    final canAssign =
        !muted &&
        cast.mode == 'auto' &&
        lower != null &&
        matched == null &&
        !guests.containsKey(lower) &&
        roles.length < maxCastRoles &&
        nextVoice < pool.length;
    // Clearing a correction should do exactly what the picker advertises.
    // Predict the assignment without reserving a voice for an overridden line.
    final automaticVoice = matched == null ? guests[lower] : matched.voice;
    final automatic = !muted && !cast.empty && (canAssign || voices.contains(automaticVoice)) ? matched?.name ?? name : null;
    var role = pick == null ? matched : byId[pick];
    String? voice = role?.voice;
    if (!muted && pick == null && role == null && lower != null && name != null && !cast.empty) {
      if (guests.containsKey(lower)) {
        voice = guests[lower];
      } else if (canAssign) {
        var id = 'auto_' + sha256.convert(utf8.encode(lower)).toString().substring(0, 16);
        while (byId.containsKey(id)) {
          id += 'a';
        }
        role = VoiceRole(id, name, '', pool[nextVoice++]);
        byName[lower] = role;
        byId[id] = role;
        roles.add(role);
        voice = role.voice;
      } else if (cast.mode != 'fixed') {
        suggestions[lower] = name;
      }
    }
    add(text.substring(cursor, start), narrator);
    add(body, !muted && voices.contains(voice) ? voice : narrator);
    dialogue.add((key: key, text: body, name: name, role: role?.id ?? '', automatic: automatic));
    cursor = end;
  }

  // The metadata is a sparse ordered span index. Reconstruct all gaps
  // from the visible text. Never play payload text supplied by a card.
  for (final (offset: offset, text: line) in _passageLines(text, boundaries)) {
    final label = _tagged.firstMatch(line);
    if (label != null) {
      quote(offset + line.length - label.group(2)!.length, offset + line.length, label.group(1));
    } else {
      for (final match in _quotes.allMatches(line)) {
        if (dialogue.length >= 128) return fallback();
        final left = line.substring(match.start > 100 ? match.start - 100 : 0, match.start);
        final right = line.substring(match.end, match.end + 100 < line.length ? match.end + 100 : line.length);
        quote(offset + match.start, offset + match.end, _attribution(left, right, known, clipped: match.start > 100));
      }
    }
    if (dialogue.length > 128) return fallback();
  }
  add(text.substring(cursor), narrator);
  if (parts.map((p) => p.text).join() != text) return fallback();
  if (!editing && picks.isNotEmpty) {
    final live = dialogue.map((d) => d.key).toSet();
    if (picks.keys.any((key) => !live.contains(key))) return fallback();
  }
  return ScenarioSpeech(
    parts,
    dialogue,
    suggestions.values.toList(),
    roles.length == cast.roles.length ? cast : ScenarioCast(mode: cast.mode, roles: roles, opening: cast.opening),
  );
}
