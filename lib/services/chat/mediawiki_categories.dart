// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Slice 8 (design §9.1): MediaWiki page CATEGORIES, the twin of the
// Tiddly `tags` field. The generator form of allpages fetches titles and
// their categories in one round trip, so the studio catalog can show the
// scout which pages belong to which nation/faction instead of a bare
// title list. Split from mediawiki_search.dart, which is already close to
// the 500-line bar.

import 'dart:convert';

import 'mediawiki_search.dart';

Uri mediawikiPagesWithCategoriesUri(Uri wikiBase, {String? gapcontinue}) {
  return mediawikiActionApiUri(wikiBase).replace(
    queryParameters: {
      'action': 'query',
      'generator': 'allpages',
      'gapnamespace': '0',
      'gaplimit': '500',
      'gapfilterredir': 'nonredirects',
      'prop': 'categories',
      'cllimit': 'max',
      'format': 'json',
      if (gapcontinue != null && gapcontinue.isNotEmpty) 'gapcontinue': gapcontinue,
    },
  );
}

({Map<String, List<String>> categoriesByTitle, String? gapcontinue}) parseMediaWikiPagesWithCategories(String body) {
  final out = <String, List<String>>{};
  try {
    final dynamic json = jsonDecode(body);
    if (json is! Map) return (categoriesByTitle: out, gapcontinue: null);
    final query = json['query'];
    if (query is Map) {
      final raw = query['pages'];
      final pages = raw is List
          ? raw
          : raw is Map
          ? raw.values.toList()
          : const <dynamic>[];
      for (final page in pages) {
        if (page is! Map) continue;
        final title = page['title']?.toString().trim() ?? '';
        if (title.isEmpty || skipWikiStudioTitle(title)) continue;
        out.putIfAbsent(title, () => const []);
        final cats = page['categories'];
        if (cats is List && cats.isNotEmpty) {
          out[title] = [
            for (final c in cats)
              if (c is Map) stripMediaWikiCategoryNamespace(c['title']?.toString() ?? ''),
          ];
        }
      }
    }
    final cont = json['continue'];
    return (categoriesByTitle: out, gapcontinue: cont is Map ? cont['gapcontinue']?.toString() : null);
  } catch (_) {
    return (categoriesByTitle: out, gapcontinue: null);
  }
}

String stripMediaWikiCategoryNamespace(String title) {
  const ns = 'Category:';
  return title.startsWith(ns) ? title.substring(ns.length).trim() : title;
}

Uri mediawikiStatisticsUri(Uri wikiBase) {
  return mediawikiActionApiUri(
    wikiBase,
  ).replace(queryParameters: {'action': 'query', 'meta': 'siteinfo', 'siprop': 'statistics', 'format': 'json'});
}

int? parseMediaWikiArticleCount(String body) {
  try {
    final dynamic json = jsonDecode(body);
    if (json is! Map) return null;
    final query = json['query'];
    if (query is! Map) return null;
    final stats = query['statistics'];
    if (stats is! Map) return null;
    final raw = stats['articles'];
    if (raw is int) return raw;
    return int.tryParse(raw?.toString() ?? '');
  } catch (_) {
    return null;
  }
}

Uri mediawikiMostLinkedUri(Uri wikiBase) {
  return mediawikiActionApiUri(wikiBase).replace(
    queryParameters: {
      'action': 'query',
      'list': 'querypage',
      'qppage': 'Mostlinked',
      'qplimit': 'max',
      'format': 'json',
    },
  );
}

List<String> parseMediaWikiQueryPageTitles(String body) {
  final out = <String>[];
  try {
    final dynamic json = jsonDecode(body);
    if (json is! Map) return out;
    final query = json['query'];
    if (query is! Map) return out;
    final page = query['querypage'];
    if (page is! Map) return out;
    final results = page['results'];
    if (results is! List) return out;
    for (final r in results) {
      if (r is! Map) continue;
      final ns = r['ns'];
      if (ns != 0 && ns != '0') continue;
      final title = r['title']?.toString().trim() ?? '';
      if (title.isEmpty || skipWikiStudioTitle(title)) continue;
      out.add(title);
    }
  } catch (_) { /* no-op */ }
  return out;
}

Uri mediawikiCategoriesForTitlesUri(Uri wikiBase, List<String> titles) {
  return mediawikiActionApiUri(wikiBase).replace(
    queryParameters: {
      'action': 'query',
      'prop': 'categories',
      'clshow': '!hidden',
      'cllimit': 'max',
      'titles': titles.join('|'),
      'format': 'json',
    },
  );
}
