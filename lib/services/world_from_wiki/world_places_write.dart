// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Slice 8 (design §9.4/§9.5): the tree-shaped write. The flat
// `WorldFromWikiEngine.write` is untouched and still pinned; this pass
// runs the SAME batch machinery per place, asks each place (and the
// root) for a short profile — description plus, only where the sources
// show one, that place's own biome — and returns a WorldWriteTree the
// save turns into a root World with children. Lives beside the engine,
// not inside it: the engine file is close to the 500-line bar and one
// responsibility per file is the house law.

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/llm_service.dart';

import 'world_craft_mechanics.dart';
import 'world_entry_polish.dart';
import 'world_entry_review.dart';
import 'world_from_wiki_budget.dart';
import 'world_from_wiki_engine.dart';
import 'world_from_wiki_ops.dart';
import 'world_from_wiki_places_tools.dart';
import 'world_places.dart';
import 'world_progress_copy.dart';

extension WorldFromWikiPlacesWrite on WorldFromWikiEngine {
  Future<WorldWriteTree> writeTree(
    List<WorldProposedCard> signed, {
    required List<WorldProposedPlace> places,
    required String worldName,
    required String premise,
    String extraLore = '',
    bool climateEnabled = false,
    Set<String> climatePlaces = const {},
  }) async {
    bindSource();
    rememberShelf(signed);
    if (places.isEmpty) {
      final flat = await write(
        signed,
        worldName: worldName,
        premise: premise,
        extraLore: extraLore,
        climateEnabled: climateEnabled,
      );
      return WorldWriteTree(
        root: WorldPlaceWrite(name: worldName.trim(), parentName: '', description: '', entries: flat, biome: biome),
        places: const [],
      );
    }

    final kept = _dedupeByName(signed);
    final groups = groupCardsByPlace(liftPlaceHubCards(kept, places), places);
    final named = {for (final c in kept) c.name.trim().toLowerCase()};
    final written = <WorldPlaceWrite>[];
    final all = <LorebookEntry>[];

    final buckets = <(String, WorldProposedPlace?)>[('', null), for (final p in places) (p.key, p)];
    final results = await forEachLimited(buckets, writeConcurrency, (i, entry) async {
      if (aborted) return null;
      final bucketKey = entry.$1;
      final place = entry.$2;
      final cards = groups[bucketKey] ?? const <WorldProposedCard>[];
      final label = place?.name ?? worldName.trim();
      if (place != null && cards.isEmpty && !named.contains(bucketKey)) {
        return null;
      }
      final drafts = await _writeCardsForPlace(
        cards,
        worldName: worldName,
        premise: premise,
        extraLore: extraLore,
        label: label,
      );
      if (aborted) return null;
      final ownClimate =
          climateEnabled && place != null && (place.climateHint.isNotEmpty || climatePlaces.contains(bucketKey));
      final profile = await _profileFor(
        place: place,
        cards: cards,
        worldName: worldName,
        premise: premise,
        wantBiome: ownClimate || place == null && climateEnabled,
      );
      final entries = applyWorldCraftMechanics(polishWorldDrafts(drafts, allNames: kept.map((c) => c.name)));
      final book = WorldPlaceWrite(
        name: label,
        parentName: place?.parentName ?? '',
        description: profile?.description ?? '',
        entries: entries,
        biome: profile?.biome,
      );
      onProgress?.call(worldProgressBookDone(label, entries.length));
      onPlaceWritten?.call(book);
      return book;
    });
    for (final book in results) {
      if (book == null) continue;
      all.addAll(book.entries);
      written.add(book);
    }

    if (aborted) {
      entries.clear();
      return WorldWriteTree(
        root: WorldPlaceWrite(name: worldName.trim(), parentName: '', description: '', entries: const []),
        places: const [],
      );
    }
    entries
      ..clear()
      ..addAll(all);
    final rootWrite = written.first;
    biome = rootWrite.biome;
    return WorldWriteTree(root: rootWrite, places: [for (final w in written.skip(1)) w]);
  }

  List<WorldProposedCard> _dedupeByName(List<WorldProposedCard> cards) {
    final seen = <String>{};
    return [
      for (final c in cards)
        if (c.name.trim().isNotEmpty && seen.add(c.name.trim().toLowerCase())) c,
    ];
  }

  Future<List<WorldCraftDraft>> _writeCardsForPlace(
    List<WorldProposedCard> cards, {
    required String worldName,
    required String premise,
    required String extraLore,
    required String label,
  }) async {
    final drafts = <WorldCraftDraft>[];
    final k = cards.length;
    var done = 0;
    final batches = planWorldWriteBatches(
      cards,
      budget: budget,
      headerTokens: worldWikiEstimateTokens(writeHeader(worldName: worldName, premise: premise, extraLore: extraLore)),
      articleFor: articleForCard,
      onMiss: noteMiss,
      stop: () => aborted,
    );
    final planned = await batches.toList();
    final written = await forEachLimited(planned, writeConcurrency, (i, batch) async {
      if (aborted) return const <WorldCraftDraft>[];
      done += batch.cards.length;
      onProgress?.call(worldProgressWriting(done - batch.cards.length + 1, done, k, book: label));
      final generated = await writeBatch(
        cards: batch.cards,
        articles: batch.articles,
        worldName: worldName,
        premise: premise,
        extraLore: extraLore,
      );
      return reviewBatch(
        cards: batch.cards,
        articles: batch.articles,
        drafts: matchWorldWriteBatch(batch.cards, generated),
        worldName: worldName,
        premise: premise,
        extraLore: extraLore,
      );
    });
    for (final r in written) {
      drafts.addAll(r);
    }
    return drafts;
  }

  Future<({String description, Map<String, dynamic>? biome})?> _profileFor({
    required WorldProposedPlace? place,
    required List<WorldProposedCard> cards,
    required String worldName,
    required String premise,
    required bool wantBiome,
  }) async {
    if (aborted) return null;
    final name = place?.name ?? worldName.trim();
    onProgress?.call(worldProgressProfile(name));
    final titles = <String>[...?place?.sourceTitles, for (final c in cards.take(4)) ...c.sourceTitles].take(3).toList();
    var sources = await joinSources(titles);
    const cap = kWorldPlaceProfileSourceChars * 3;
    if (sources.length > cap) sources = sources.substring(0, cap);
    final prompt =
        'World: ${worldName.trim()}\n'
        'Premise: ${premise.trim()}\n'
        'PLACE: $name'
        '${place != null && place.parentName.isNotEmpty ? ' (inside ${place.parentName})' : ''}\n'
        '${place != null && place.climateHint.isNotEmpty ? 'CLIMATE EVIDENCE (the wiki\'s own words): ${place.climateHint}\n' : ''}'
        'MEMBERS ON SHELF: ${cards.map((c) => c.name).take(12).join(', ')}\n'
        'SOURCES:\n$sources\n\n'
        'Call $kWorldPlaceProfileToolName once. Write 2–4 sentences '
        'a scene set here must know. '
        '${wantBiome ? 'The evidence above speaks to THIS place\'s weather: author the biome from it.' : 'Omit the biome — this place takes the weather of the world around it.'}';
    try {
      final resp = await askToolsTwice(
        llm,
        params: GenerationParams(
          prompt: prompt,
          maxLength: budget.replyFor(prompt, floor: 1024),
          minLength: 16,
          temperature: 0.3,
          reasoningEnabled: true,
          toolChoice: kWorldPlaceProfileToolName,
        ),
        tools: worldPlaceProfileToolSchema(),
        label: 'profile $name',
        note: onProgress,
        toolName: kWorldPlaceProfileToolName,
        floorKey: 'description',
        pause: retryPause,
        timeout: callTimeout,
      );
      if (resp == null) return null;
      final parsed = parseWorldPlaceProfileCall(resp.calls, expectTool: kWorldPlaceProfileToolName);
      if (parsed == null) return null;
      return (description: parsed.description, biome: wantBiome ? parsed.biome : null);
    } catch (e) {
      debugPrint('[World] place profile miss ($e)');
      return null;
    }
  }
}
