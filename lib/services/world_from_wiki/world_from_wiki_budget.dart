// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The wizard's own context window and everything sized from it: how much
// reply room a prompt leaves, how the title index splits into parts that
// each leave the scout room to answer, and how signed cards pack into
// write batches the window can hold. Plain Dart; no Flutter.

import 'dart:math';

import 'world_craft_mechanics.dart';
import 'world_from_wiki_tools.dart';

const int kWorldWikiContextFloor = 16384;

const List<int> kWorldWikiContextChoices = [16384, 32768, 65536, 131072, 262144];

const int kWorldWikiPromptOverheadTokens = 1536;

const int kWorldScoutReplyWant = 8192;

const int kWorldScoutMinPart = 24;

const int kWorldScoutReplyFloor = 2048;

const int kWorldWriteReplyWant = 4096;

const int kWorldClimateReplyWant = 2048;

const int kWorldWriteArticleChars = 6000;

int worldWikiEstimateTokens(String text) => text.isEmpty ? 0 : (text.length / 4).ceil();

int worldWikiContextTokens({required int setting, required int chatContext}) {
  final chosen = setting > 0 ? setting : chatContext;
  return max(kWorldWikiContextFloor, chosen);
}

String worldWikiContextLabel(int tokens) => tokens > 0 && tokens % 1024 == 0 ? '${tokens ~/ 1024}K' : '$tokens';

bool worldWikiContextSettingValid(int value) => value == 0 || value >= kWorldWikiContextFloor;

class WorldWikiBudget {
  const WorldWikiBudget(this.contextTokens);

  final int contextTokens;

  int roomAfter(String prompt) => contextTokens - worldWikiEstimateTokens(prompt) - kWorldWikiPromptOverheadTokens;

  int replyFor(String prompt, {int floor = 1024}) => max(floor, roomAfter(prompt));

  bool leaves(String prompt, int want) => roomAfter(prompt) >= want;

  String clipForReply(String text, {required int want, int fixedTokens = 0}) {
    final chars = (contextTokens - kWorldWikiPromptOverheadTokens - want - fixedTokens) * 4;
    if (chars <= 0) return '';
    return text.length <= chars ? text : text.substring(0, chars);
  }
}

List<List<String>> splitWorldScoutIndex(
  List<String> lines, {
  required WorldWikiBudget budget,
  required String Function(List<String> part) promptFor,
  int want = kWorldScoutReplyWant,
  int minPart = kWorldScoutMinPart,
  int minParts = 1,
}) {
  if (lines.isEmpty) return const [];
  final header = worldWikiEstimateTokens(promptFor(const []));
  final capacity = budget.contextTokens - kWorldWikiPromptOverheadTokens - want - header;
  final parts = <List<String>>[];
  var part = <String>[];
  var used = 0;
  for (final line in lines) {
    final cost = worldWikiEstimateTokens('$line\n');
    if (part.length >= minPart && used + cost > capacity) {
      parts.add(part);
      part = [];
      used = 0;
    }
    part.add(line);
    used += cost;
  }
  if (part.isNotEmpty) parts.add(part);
  final byCards = min(minParts, lines.length ~/ minPart);
  if (byCards > parts.length) {
    final spread = List.generate(byCards, (_) => <String>[]);
    for (var i = 0; i < lines.length; i++) {
      spread[i % byCards].add(lines[i]);
    }
    return spread;
  }
  return parts;
}

int worldWriteArticleCharsFor(int contextTokens) => kWorldWriteArticleChars;

(List<String>, List<String>) halveWorldScoutPart(List<String> part) {
  final mid = (part.length + 1) ~/ 2;
  return (part.sublist(0, mid), part.sublist(mid));
}

class WorldWriteBatch {
  const WorldWriteBatch({required this.cards, required this.articles});

  final List<WorldProposedCard> cards;
  final List<String> articles;
}

const int kWorldWriteCardOverheadTokens = 80;

Stream<WorldWriteBatch> planWorldWriteBatches(
  List<WorldProposedCard> cards, {
  required WorldWikiBudget budget,
  required int headerTokens,
  required Future<String> Function(WorldProposedCard card) articleFor,
  void Function(WorldProposedCard card)? onMiss,
  bool Function()? stop,
  int maxCards = kWorldWriteBatchSize,
  int want = kWorldWriteReplyWant,
}) async* {
  final capacity = budget.contextTokens - kWorldWikiPromptOverheadTokens - want - headerTokens;
  final articleCharCap = min(
    worldWriteArticleCharsFor(budget.contextTokens),
    max(800, (capacity - kWorldWriteCardOverheadTokens) * 4),
  );
  var batchCards = <WorldProposedCard>[];
  var batchArticles = <String>[];
  var used = 0;
  for (final card in cards) {
    if (stop?.call() ?? false) return;
    var article = await articleFor(card);
    if (article.isEmpty) {
      onMiss?.call(card);
      continue;
    }
    if (article.length > articleCharCap) {
      article = article.substring(0, articleCharCap);
    }
    final cost = kWorldWriteCardOverheadTokens + worldWikiEstimateTokens(article);
    if (batchCards.isNotEmpty && (batchCards.length >= maxCards || used + cost > capacity)) {
      yield WorldWriteBatch(cards: batchCards, articles: batchArticles);
      batchCards = [];
      batchArticles = [];
      used = 0;
    }
    batchCards.add(card);
    batchArticles.add(article);
    used += cost;
  }
  if (batchCards.isNotEmpty) {
    yield WorldWriteBatch(cards: batchCards, articles: batchArticles);
  }
}

const int kWorldWriteConcurrencyRemote = 3;

Future<List<T>> forEachLimited<S, T>(List<S> items, int limit, Future<T> Function(int index, S item) work) async {
  final results = List<T?>.filled(items.length, null);
  var next = 0;
  Future<void> worker() async {
    while (next < items.length) {
      final i = next++;
      results[i] = await work(i, items[i]);
    }
  }

  final lanes = limit < 1 ? 1 : limit;
  await Future.wait([for (var i = 0; i < lanes; i++) worker()]);
  return [for (final r in results) r as T];
}
