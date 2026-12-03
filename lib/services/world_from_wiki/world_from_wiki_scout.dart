// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The scout inside the wizard's context: the index is asked in parts that
// each leave the reply room, a part the model cannot finish is asked again
// in halves, and the answers merge into one shelf. Size never fails the
// wizard while a smaller part is left to try.

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/llm_service.dart';

import 'world_craft_mechanics.dart';
import 'world_from_wiki_budget.dart';
import 'world_build_mode.dart';
import 'world_from_wiki_depth.dart';
import 'world_from_wiki_ops.dart';
import 'world_from_wiki_places_tools.dart';
import 'world_from_wiki_tools.dart';
import 'world_places.dart';
import 'world_scout_fill.dart';
import 'world_scout_review.dart';
import 'world_progress_copy.dart';

class WorldScoutRun {
  const WorldScoutRun({
    this.cards = const [],
    this.places = const [],
    this.failure,
    this.parts = 0,
    this.partsCut = 0,
    this.revised = false,
    this.auditNotes = const [],
    this.notes = const [],
  });

  final List<WorldProposedCard> cards;
  final List<WorldProposedPlace> places;

  final List<String> notes;

  final bool revised;

  final List<String> auditNotes;

  final String? failure;

  final int parts;

  final int partsCut;

  WorldScoutRun copyWith({
    List<WorldProposedCard>? cards,
    List<WorldProposedPlace>? places,
    bool? revised,
    List<String>? auditNotes,
    List<String>? notes,
  }) => WorldScoutRun(
    cards: cards ?? this.cards,
    places: places ?? this.places,
    failure: failure,
    parts: parts,
    partsCut: partsCut,
    revised: revised ?? this.revised,
    auditNotes: auditNotes ?? this.auditNotes,
    notes: notes ?? this.notes,
  );
}

class WorldScoutRunner {
  WorldScoutRunner({
    required this.llm,
    required this.budget,
    this.depth = kWorldWikiDepthDefault,
    this.moment = '',
    this.onProgress,
    this.isAborted,
  });

  final LLMService llm;
  final WorldWikiBudget budget;
  final WorldWikiDepth depth;
  final String moment;
  final void Function(String message)? onProgress;
  final bool Function()? isAborted;

  Duration callTimeout = kWorldToolCallTimeout;

  Duration retryPause = const Duration(seconds: 2);

  int concurrency = 1;

  WorldBuildMode? mode;

  int? cardTargetOverride;
  (int, int)? scoutRangeOverride;

  int get cardTarget => cardTargetOverride ?? depth.cardTarget;
  (int, int) get scoutRange => scoutRangeOverride ?? depth.scoutRange;

  bool get keepUnsourced => mode?.allowsUnsourced ?? false;

  Future<WorldScoutRun> run({
    required List<String> titles,
    required Map<String, List<String>> tags,
    required String worldName,
    required String premise,
  }) async {
    if (titles.isEmpty) return const WorldScoutRun();
    final lines = worldScoutIndexLines(titles, tags);
    final queue = splitWorldScoutIndex(
      lines,
      budget: budget,
      promptFor: (part) => scoutPrompt(part, worldName: worldName, premise: premise, total: 1),
      minParts: depth.scoutParts,
    );
    var total = queue.length;
    var asked = 0;
    var cut = 0;
    var lengthCuts = 0;
    String? firstFailure;
    final cards = <WorldProposedCard>[];
    final seenCards = <String>{};
    final places = <WorldProposedPlace>[];
    final seenPlaces = <String>{};

    final preAsked = <List<String>, ({LlmToolResponse? resp, Object? error})>{};
    if (concurrency > 1 && queue.length > 1) {
      final first = List<List<String>>.from(queue);
      onProgress?.call(
        worldProgressScoutPartsOut(first.length, (first.fold<int>(0, (n, p) => n + p.length) / first.length).round()),
      );
      final answers = await forEachLimited(first, concurrency, (i, part) async {
        final prompt = scoutPrompt(part, worldName: worldName, premise: premise, index: i + 1, total: first.length);
        try {
          final resp = await _askPart(prompt);
          if (resp != null) {
            onProgress?.call(
              worldProgressScoutPartDone(
                i + 1,
                first.length,
                parseWorldScoutToolCalls(
                  resp.calls,
                  catalog: titles,
                  max: cardTarget,
                  keepUnsourced: keepUnsourced,
                ).length,
                parseWorldScoutPlaces(resp.calls).length,
              ),
            );
          }
          return (resp: resp, error: null);
        } catch (e) {
          return (resp: null, error: e);
        }
      });
      for (var i = 0; i < first.length; i++) {
        preAsked[first[i]] = answers[i];
      }
    }

    while (queue.isNotEmpty) {
      if (isAborted?.call() ?? false) break;
      final part = queue.removeAt(0);
      asked++;
      final pre = preAsked.remove(part);
      if (total > 1 && pre == null) {
        onProgress?.call(worldProgressScoutPart(asked, total, part.length));
      }
      final prompt = scoutPrompt(part, worldName: worldName, premise: premise, index: asked, total: total);
      final reply = budget.replyFor(prompt, floor: kWorldScoutReplyFloor);
      LlmToolResponse? resp;
      try {
        if (pre != null && pre.error != null) throw pre.error!;
        resp = pre != null ? pre.resp : await _askPart(prompt);
      } catch (e) {
        debugPrint('[World] scout tools miss ($e)');
        return WorldScoutRun(
          cards: cards,
          places: places,
          failure: cards.isEmpty ? worldScoutTransportCopy(e) : null,
          parts: asked,
          partsCut: cut,
        );
      }
      final got = resp == null
          ? const <WorldProposedCard>[]
          : parseWorldScoutToolCalls(resp.calls, catalog: titles, max: cardTarget, keepUnsourced: keepUnsourced);
      if (got.isEmpty && resp != null && resp.calls.isNotEmpty) {
        final raw = resp.calls.first.arguments['cards'];
        final first = raw is List && raw.isNotEmpty ? raw.first : null;
        final shown = first == null ? 'none' : jsonEncode(first);
        final count = raw is List ? raw.length : 0;
        debugPrint(
          '[World] scout answered $count raw cards, none usable; '
          'first=${shown.length > 400 ? '${shown.substring(0, 400)}…' : shown}',
        );
        if (count > 0) {
          firstFailure ??=
              'The model answered with $count cards, but none of them named '
              'a page from the index, so there was nothing to read. Press '
              'Scout again, or pick a different model.';
        }
      }
      if (got.isEmpty && worldScoutReplyWasCut(resp)) {
        if (part.length > kWorldScoutMinPart) {
          final (a, b) = halveWorldScoutPart(part);
          queue.insertAll(0, [a, b]);
          total += 1;
          onProgress?.call(worldProgressHalving(a.length, b.length));
          debugPrint(
            '[World] scout part of ${part.length} titles cut at $reply '
            'tokens — asking again as ${a.length} + ${b.length}',
          );
          continue;
        }
        cut++;
        if (resp?.finishReason == 'length') {
          lengthCuts++;
        } else {
          firstFailure ??= worldScoutEmptyReason(resp, budget: reply, contextTokens: budget.contextTokens);
        }
        debugPrint(
          '[World] scout part of ${part.length} titles cut at $reply tokens '
          '— smallest part, its titles are skipped',
        );
        continue;
      }
      if (got.isEmpty) {
        firstFailure ??= worldScoutEmptyReason(resp, budget: reply, contextTokens: budget.contextTokens);
        if (firstFailure != null) {
          debugPrint(
            '[World] scout part empty finish=${resp?.finishReason} '
            'calls=${resp?.calls.length ?? 0}: $firstFailure',
          );
        }
        continue;
      }
      for (final c in got) {
        if (cards.length >= cardTarget) break;
        if (seenCards.add(c.name.toLowerCase())) cards.add(c);
      }
      final partPlaces = parseWorldScoutPlaces(resp!.calls);
      for (final p in partPlaces) {
        if (places.length >= kWorldScoutPlaceMax) break;
        if (seenPlaces.add(p.key)) places.add(p);
      }
      if (total > 1 && pre == null) {
        onProgress?.call(worldProgressScoutPartDone(asked, total, got.length, partPlaces.length));
      }
    }
    String? failure;
    if (cards.isEmpty) {
      failure = lengthCuts > 0 ? worldScoutCutCopy(contextTokens: budget.contextTokens, parts: asked) : firstFailure;
    }
    final first = WorldScoutRun(
      cards: liftPlaceHubCards(cards, places),
      places: places,
      failure: failure,
      parts: asked,
      partsCut: cut,
    );
    if (cards.isEmpty || (isAborted?.call() ?? false)) return first;
    final tagged = tags.values.any((t) => t.isNotEmpty);
    var run = first;
    if (depth.reviews) {
      run = await reviewLoop(run, lines: lines, titles: titles, tagged: tagged, worldName: worldName, premise: premise);
    }
    if (depth.fillRounds > 0 && (mode?.fills ?? true)) {
      run = await fillLoop(run, titles: titles, tags: tags, worldName: worldName, premise: premise);
    }
    return run;
  }

  Future<LlmToolResponse?> _askPart(String prompt) async {
    LlmToolResponse? resp;
    for (var attempt = 1; attempt <= 2; attempt++) {
      final nudge = attempt == 1
          ? ''
          : '\nAnswer ONLY with the $kWorldScoutToolName tool call — no prose, '
                'no preamble, no markdown.';
      final sent = '$prompt$nudge';
      final want = budget.replyFor(sent, floor: kWorldScoutReplyFloor);
      final deadline = worldToolTimeoutFor(callTimeout, want);
      try {
        resp = await llm
            .generateWithTools(
              GenerationParams(
                prompt: sent,
                maxLength: want,
                minLength: 16,
                temperature: 0.3,
                reasoningEnabled: attempt == 1,
                reasoningMaxTokens: attempt == 1 ? kWorldThinkTokens : 0,
                toolChoice: kWorldScoutToolName,
              ),
              worldScoutToolSchema(),
            )
            .timeout(deadline);
      } on TimeoutException {
        debugPrint('[World] scout part try $attempt: no answer in $deadline');
        llm.abortGeneration();
        if (attempt == 2) rethrow;
        onProgress?.call(worldProgressTimeout(deadline));
        continue;
      }
      final prose = resp != null && resp.calls.isEmpty && resp.finishReason != 'length';
      if (!prose) return resp;
      final head = resp.text.replaceAll('\n', ' ');
      debugPrint(
        '[World] scout part answered in prose on try $attempt '
        '(${resp.text.length} chars): '
        '${head.length > 300 ? '${head.substring(0, 300)}…' : head}',
      );
      final floor = worldScoutArgsFromText(resp.text);
      if (floor != null) {
        debugPrint('[World] scout read the shelf from the prose (text floor)');
        onProgress?.call(worldProgressProseRead());
        return LlmToolResponse(
          calls: [LlmToolCall(name: kWorldScoutToolName, arguments: floor)],
          text: '',
          finishReason: resp.finishReason,
        );
      }
      if (attempt == 1) onProgress?.call(worldProgressAskingAgain());
    }
    return resp;
  }

  String scoutPrompt(
    List<String> part, {
    required String worldName,
    required String premise,
    int index = 1,
    required int total,
  }) {
    final partNote = total > 1
        ? ' (part $index of $total — the parts are merged after; propose '
              'the cards these titles support)'
        : '';
    final (lo0, hi0) = scoutRange;
    final lo = total > 1 ? max(kWorldScoutPartCardsMin, (lo0 / total).ceil()) : lo0;
    final hi = total > 1 ? max(lo + 5, (hi0 / total).ceil()) : hi0;
    return 'World: ${worldName.trim().isEmpty ? 'Untitled' : worldName.trim()}\n'
        'Premise: ${premise.trim()}\n'
        '${worldMomentLine(moment)}'
        'INDEX TITLES$partNote:\n${part.join('\n')}\n\n'
        '$lo–$hi cards. $kWorldScoutPrompt\n'
        '${worldMomentRule(moment)}\n'
        'Call $kWorldScoutToolName once.';
  }
}
