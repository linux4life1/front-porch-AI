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

import 'package:flutter/foundation.dart';
import '../mediawiki_categories.dart';

import 'package:front_porch_ai/services/chat/mediawiki_search.dart';
import 'package:front_porch_ai/services/chat/tiddly_wiki.dart';
import 'package:front_porch_ai/services/chat/wiki_search_service/wiki_backend.dart';
import 'package:front_porch_ai/services/chat/wiki_search_service/wiki_http_client.dart';

class WikiStudioCatalog {
  const WikiStudioCatalog({
    required this.backend,
    required this.titles,
    this.skipped = 0,
    this.parsed = 0,
    this.tagsByTitle = const {},
    this.articleCount,
    this.ranked = false,
  });

  final WikiBackend backend;
  final List<String> titles;
  final int skipped;
  final int parsed;

  final int? articleCount;

  final bool ranked;

  final Map<String, List<String>> tagsByTitle;
}

class WikiStudioLister {
  WikiStudioLister({required this.http, required this.onHttpCall});

  final WikiHttpClient http;
  final void Function() onHttpCall;

  Future<WikiStudioCatalog> listStudioTitles(
    Uri base,
    WikiBackend kind, {
    TiddlyIndex? tiddlyIndex,
    String? seedQuery,
  }) async {
    if (kind == WikiBackend.tiddly) {
      final index = tiddlyIndex;
      if (index == null) {
        return const WikiStudioCatalog(backend: WikiBackend.tiddly, titles: []);
      }
      final titles = <String>[];
      final tagsByTitle = <String, List<String>>{};
      var skipped = index.skippedSystem;
      for (final t in index.tiddlers) {
        if (skipWikiStudioTitle(t.title)) {
          skipped++;
          continue;
        }
        titles.add(t.title);
        if (t.tags.isNotEmpty) tagsByTitle[t.title] = t.tags;
        if (titles.length >= kWorldWikiCatalogCap) break;
      }
      return WikiStudioCatalog(
        backend: WikiBackend.tiddly,
        titles: titles,
        skipped: skipped,
        parsed: index.parsedCount,
        tagsByTitle: tagsByTitle,
      );
    }
    if (kind != WikiBackend.mediawiki) {
      return WikiStudioCatalog(backend: kind, titles: const []);
    }
    final articles = await _mediawikiArticleCount(base);
    if (articles != null && articles > kWorldWikiCatalogCap) {
      final ranked = await _mediawikiRanked(base, seedQuery);
      if (ranked.titles.isNotEmpty) {
        return WikiStudioCatalog(
          backend: WikiBackend.mediawiki,
          titles: ranked.titles,
          parsed: ranked.titles.length,
          tagsByTitle: ranked.tags,
          articleCount: articles,
          ranked: true,
        );
      }
    }
    final tagged = await _mediawikiAllPagesTagged(base);
    if (tagged.titles.isNotEmpty) {
      return WikiStudioCatalog(
        backend: WikiBackend.mediawiki,
        titles: tagged.titles,
        parsed: tagged.titles.length,
        tagsByTitle: tagged.tags,
        articleCount: articles,
      );
    }
    final fromPages = await _mediawikiAllPages(base);
    if (fromPages.isNotEmpty) {
      return WikiStudioCatalog(
        backend: WikiBackend.mediawiki,
        titles: fromPages,
        parsed: fromPages.length,
        articleCount: articles,
      );
    }
    final seed = (seedQuery ?? '').trim();
    if (seed.isEmpty) {
      return const WikiStudioCatalog(backend: WikiBackend.mediawiki, titles: []);
    }
    final searched = await _mediawikiStudioSearch(base, seed);
    return WikiStudioCatalog(backend: WikiBackend.mediawiki, titles: searched, parsed: searched.length);
  }

  Future<int?> _mediawikiArticleCount(Uri wikiBase) async {
    onHttpCall();
    try {
      final resp = await http.get(mediawikiStatisticsUri(wikiBase), kind: 'search', cap: kMediaWikiMaxBodyBytes);
      if (resp.statusCode != 200) return null;
      return parseMediaWikiArticleCount(resp.body);
    } catch (e) {
      debugPrint('[World] statistics miss/fail reason=$e');
      return null;
    }
  }

  Future<({List<String> titles, Map<String, List<String>> tags})> _mediawikiRanked(
    Uri wikiBase,
    String? seedQuery,
  ) async {
    final titles = <String>[];
    final seen = <String>{};
    void add(String t) {
      if (titles.length >= kWorldWikiCatalogCap) return;
      if (seen.add(t.toLowerCase())) titles.add(t);
    }

    final seed = (seedQuery ?? '').trim();
    if (seed.isNotEmpty) {
      for (final t in await _mediawikiStudioSearch(wikiBase, seed)) {
        add(t);
      }
    }
    onHttpCall();
    try {
      final resp = await http.get(mediawikiMostLinkedUri(wikiBase), kind: 'search', cap: kMediaWikiMaxBodyBytes);
      if (resp.statusCode == 200 && resp.bodyBytes.length <= kMediaWikiMaxBodyBytes) {
        for (final t in parseMediaWikiQueryPageTitles(resp.body)) {
          add(t);
        }
      }
    } catch (e) {
      debugPrint('[World] mostlinked miss/fail reason=$e');
    }
    final tags = <String, List<String>>{};
    for (var i = 0; i < titles.length; i += kCategoryBatch) {
      final batch = titles.sublist(i, (i + kCategoryBatch).clamp(0, titles.length));
      onHttpCall();
      try {
        final resp = await http.get(
          mediawikiCategoriesForTitlesUri(wikiBase, batch),
          kind: 'search',
          cap: kMediaWikiMaxBodyBytes,
        );
        if (resp.statusCode != 200) continue;
        final parsed = parseMediaWikiPagesWithCategories(resp.body);
        for (final entry in parsed.categoriesByTitle.entries) {
          if (entry.value.isNotEmpty) tags[entry.key] = entry.value;
        }
      } catch (e) {
        debugPrint('[World] categories miss/fail reason=$e');
      }
    }
    return (titles: titles, tags: tags);
  }

  static const int kCategoryBatch = 25;

  Future<({List<String> titles, Map<String, List<String>> tags})> _mediawikiAllPagesTagged(Uri wikiBase) async {
    final titles = <String>[];
    final seen = <String>{};
    final tags = <String, List<String>>{};
    String? cont;
    for (var page = 0; page < 4; page++) {
      onHttpCall();
      final uri = mediawikiPagesWithCategoriesUri(wikiBase, gapcontinue: cont);
      try {
        final resp = await http.get(uri, kind: 'search', cap: kMediaWikiMaxBodyBytes);
        if (resp.statusCode != 200) break;
        if (resp.bodyBytes.length > kMediaWikiMaxBodyBytes) break;
        final parsed = parseMediaWikiPagesWithCategories(resp.body);
        for (final entry in parsed.categoriesByTitle.entries) {
          if (!seen.add(entry.key.toLowerCase())) continue;
          titles.add(entry.key);
          if (entry.value.isNotEmpty) tags[entry.key] = entry.value;
          if (titles.length >= kWorldWikiCatalogCap) {
            return (titles: titles, tags: tags);
          }
        }
        cont = parsed.gapcontinue;
        if (cont == null || cont.isEmpty) break;
      } catch (e) {
        debugPrint('[World] allpages+categories miss/fail reason=$e');
        break;
      }
    }
    return (titles: titles, tags: tags);
  }

  Future<List<String>> _mediawikiAllPages(Uri wikiBase) async {
    final out = <String>[];
    final seen = <String>{};
    String? cont;
    for (var page = 0; page < 4; page++) {
      onHttpCall();
      final uri = mediawikiAllPagesUri(wikiBase, apcontinue: cont);
      try {
        final resp = await http.get(uri, kind: 'search', cap: kMediaWikiMaxBodyBytes);
        if (resp.statusCode != 200) break;
        if (resp.bodyBytes.length > kMediaWikiMaxBodyBytes) break;
        final parsed = parseMediaWikiAllPages(resp.body);
        for (final t in parsed.titles) {
          if (!seen.add(t.toLowerCase())) continue;
          out.add(t);
          if (out.length >= kWorldWikiCatalogCap) return out;
        }
        cont = parsed.apcontinue;
        if (cont == null || cont.isEmpty) break;
      } catch (e) {
        debugPrint('[World] allpages miss/fail reason=$e');
        break;
      }
    }
    return out;
  }

  Future<List<String>> _mediawikiStudioSearch(Uri wikiBase, String query) async {
    onHttpCall();
    final uri = mediawikiStudioSearchUri(wikiBase, query);
    try {
      final resp = await http.get(uri, kind: 'search', cap: kMediaWikiMaxBodyBytes);
      if (resp.statusCode != 200) return const [];
      if (resp.bodyBytes.length > kMediaWikiMaxBodyBytes) return const [];
      return [
        for (final t in parseMediaWikiSearchTitles(resp.body, maxTitles: 50))
          if (!skipWikiStudioTitle(t)) t,
      ];
    } catch (e) {
      debugPrint('[World] studio search miss/fail reason=$e');
      return const [];
    }
  }
}
