// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

library;

import 'dart:async';
import 'dart:isolate';

const findRegionSender = 1;
const findRegionBody = 0;
const kFindMatchCap = 999;

final RegExp _wordChar = RegExp(r'[\p{L}\p{N}_]', unicode: true);
final RegExp _imageSpan = RegExp(r'!\[[^\]]*\]\((?:https?://[^)]+)\)');
const String _starSentinel = '\uE000';

class ChatQuerySpec {
  final bool bad;
  final String? needle;
  final RegExp? pattern;
  final bool wordBounded;
  final bool caseSensitive;
  const ChatQuerySpec._({
    this.bad = false,
    this.needle,
    this.pattern,
    this.wordBounded = false,
    this.caseSensitive = false,
  });

  bool get isEmpty => !bad && needle != null && needle!.isEmpty;
}

ChatQuerySpec compileChatQuery(String raw, {bool regexMode = false, bool caseSensitive = false}) {
  final query = raw.trim();
  if (regexMode) {
    if (query.isEmpty) return const ChatQuerySpec._(needle: '');
    try {
      return ChatQuerySpec._(
        pattern: RegExp(query, caseSensitive: caseSensitive, unicode: true),
        caseSensitive: caseSensitive,
      );
    } on FormatException {
      return const ChatQuerySpec._(bad: true);
    }
  }
  final starred = query.replaceAll(r'\*', _starSentinel);
  if (!starred.contains('*')) {
    final needle = starred.replaceAll(_starSentinel, '*');
    return ChatQuerySpec._(
      needle: needle,
      pattern: needle.isEmpty ? null : RegExp(RegExp.escape(needle), caseSensitive: caseSensitive, unicode: true),
      caseSensitive: caseSensitive,
    );
  }
  final parts = starred
      .split('*')
      .map((p) {
        final escaped = p.replaceAllMapped(RegExp(r'[.*+?^${}()|[\]\\]'), (m) => '\\${m[0]}');
        return escaped.replaceAll(_starSentinel, r'\*');
      })
      .join(r'[\p{L}\p{N}_]*');
  return ChatQuerySpec._(
    pattern: RegExp(parts, caseSensitive: caseSensitive, unicode: true),
    wordBounded: true,
    caseSensitive: caseSensitive,
  );
}

class ChatFindMatch {
  final int messageIndex;

  final int region;

  final int occurrenceInRegion;

  final int startInRegion;
  final int endInRegion;

  const ChatFindMatch({
    required this.messageIndex,
    required this.region,
    required this.occurrenceInRegion,
    required this.startInRegion,
    required this.endInRegion,
  });
}

List<({int start, int end})> chatQueryRanges(String text, ChatQuerySpec spec) {
  final out = <({int start, int end})>[];
  if (spec.isEmpty) return out;
  final images = _imageSpan.allMatches(text).map((m) => (start: m.start, end: m.end)).toList();
  bool inImage(int start, int end) => images.any((im) => start < im.end && end > im.start);

  final pattern = spec.pattern;
  if (pattern == null) return out;
  for (final m in pattern.allMatches(text)) {
    if (m.end == m.start) continue;
    if (spec.wordBounded && !_wordBounded(text, m.start, m.end)) continue;
    if (inImage(m.start, m.end)) continue;
    out.add((start: m.start, end: m.end));
  }
  return out;
}

bool _wordBounded(String text, int start, int end) {
  if (start > 0 && _wordChar.hasMatch(text[start - 1])) return false;
  if (end < text.length && _wordChar.hasMatch(text[end])) return false;
  return true;
}

List<ChatFindMatch> scanTranscript(
  Iterable<({String text, String sender})> messages,
  ChatQuerySpec spec, {
  int cap = kFindMatchCap,
}) {
  final hits = <ChatFindMatch>[];
  if (spec.bad || spec.isEmpty) return hits;
  var messageIndex = 0;
  for (final message in messages) {
    final senderHits = chatQueryRanges(message.sender, spec);
    var occurrence = 0;
    for (final r in senderHits) {
      if (hits.length >= cap) return hits;
      hits.add(
        ChatFindMatch(
          messageIndex: messageIndex,
          region: findRegionSender,
          occurrenceInRegion: occurrence++,
          startInRegion: r.start,
          endInRegion: r.end,
        ),
      );
    }
    final bodyHits = chatQueryRanges(message.text, spec);
    occurrence = 0;
    for (final r in bodyHits) {
      if (hits.length >= cap) return hits;
      hits.add(
        ChatFindMatch(
          messageIndex: messageIndex,
          region: findRegionBody,
          occurrenceInRegion: occurrence++,
          startInRegion: r.start,
          endInRegion: r.end,
        ),
      );
    }
    messageIndex++;
  }
  return hits;
}

const Duration kFindRegexTimeout = Duration(seconds: 2);

Future<List<ChatFindMatch>?> scanTranscriptBounded(
  List<({String text, String sender})> messages,
  String query, {
  required bool regexMode,
  required bool caseSensitive,
  Duration timeout = kFindRegexTimeout,
}) async {
  final port = ReceivePort();
  final isolate = await Isolate.spawn(_boundedScanEntry, (
    port.sendPort,
    messages,
    query,
    regexMode,
    caseSensitive,
  ), onError: port.sendPort);
  try {
    final reply = await port.first.timeout(timeout);
    if (reply is List<ChatFindMatch>) return reply;
    throw StateError('find scan failed: $reply');
  } on TimeoutException {
    return null;
  } finally {
    isolate.kill(priority: Isolate.immediate);
    port.close();
  }
}

void _boundedScanEntry((SendPort, List<({String text, String sender})>, String, bool, bool) args) {
  final (reply, messages, query, regexMode, caseSensitive) = args;
  final spec = compileChatQuery(query, regexMode: regexMode, caseSensitive: caseSensitive);
  reply.send(scanTranscript(messages, spec));
}

class ChatFindOutcome {
  final bool badPattern;
  final bool stale;
  final bool capped;
  final bool tooSlow;
  final List<ChatFindMatch> matches;
  final int totalMessages;
  const ChatFindOutcome({
    this.badPattern = false,
    this.stale = false,
    this.capped = false,
    this.tooSlow = false,
    this.matches = const [],
    this.totalMessages = 0,
  });
}
