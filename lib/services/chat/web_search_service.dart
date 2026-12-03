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

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'package:front_porch_ai/services/chat/mediawiki_search.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/prompt_injection.dart';
import 'package:front_porch_ai/services/chat/web_search_tools.dart';

const Duration kWebSearchTimeout = Duration(seconds: 8);

const String kTavilySearchEndpoint = 'https://api.tavily.com/search';

const String kWikipediaSearchEndpoint = 'https://en.wikipedia.org/w/rest.php/v1/search/page';

class WebSearchResult {
  const WebSearchResult({
    required this.query,
    required this.snippet,
    required this.fromCache,
    required this.httpAttempted,
  });

  final String query;
  final String snippet;
  final bool fromCache;
  final bool httpAttempted;

  bool get ok => snippet.trim().isNotEmpty;
}

bool shouldAdvertiseWebSearch({
  required bool globalDefault,
  required bool directUserSend,
  required bool continueMode,
  required bool toolsUnsupported,
  bool autonomousMode = false,
}) {
  return globalDefault && directUserSend && !continueMode && !autonomousMode && !toolsUnsupported;
}

class WebSearchService {
  WebSearchService({required this.getApiKey, this.getGlobalDefault, this.fetch, this.sendRequest});

  final String Function() getApiKey;

  final bool Function()? getGlobalDefault;

  Future<String> Function(Uri uri, String apiKey)? fetch;

  Future<http.Response> Function(http.BaseRequest request)? sendRequest;

  bool get isActive => getGlobalDefault?.call() ?? false;

  int httpCalls = 0;
  final Map<String, String> _cache = {};
  int _httpThisSend = 0;

  bool get hasKey => getApiKey().trim().isNotEmpty;
  bool get hasApiKey => hasKey;

  static String prepareQuery(String query) {
    final collapsed = query.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (collapsed.runes.length <= kWebSearchQueryMaxChars) return collapsed;
    return String.fromCharCodes(collapsed.runes.take(kWebSearchQueryMaxChars)).trim();
  }

  static String normalizeQuery(String query) => prepareQuery(query).toLowerCase();

  void beginUserSend() {
    _httpThisSend = 0;
  }

  void resetCache() {
    _cache.clear();
    _httpThisSend = 0;
  }

  void clearCache() => resetCache();

  void resetForFreshChat() {
    resetCache();
  }

  Future<WebSearchResult> lookup(String query) async {
    final raw = prepareQuery(query);
    if (raw.isEmpty) {
      return const WebSearchResult(query: '', snippet: '', fromCache: false, httpAttempted: false);
    }
    final key = normalizeQuery(raw);
    final cached = _cache[key];
    if (cached != null) {
      debugPrint('[WebSearch] cache hit query="$raw"');
      return WebSearchResult(query: raw, snippet: cached, fromCache: true, httpAttempted: false);
    }
    if (_httpThisSend >= 1) {
      debugPrint('[WebSearch] HTTP cap (already 1 this send) — skip query="$raw"');
      return WebSearchResult(query: raw, snippet: '', fromCache: false, httpAttempted: false);
    }
    _httpThisSend++;
    final snippet = await _httpLookup(raw);
    if (snippet.trim().isEmpty) {
      debugPrint('[WebSearch] empty result not cached query="$raw"');
      return WebSearchResult(query: raw, snippet: '', fromCache: false, httpAttempted: true);
    }
    _cache[key] = snippet;
    return WebSearchResult(query: raw, snippet: snippet, fromCache: false, httpAttempted: true);
  }

  Future<String> _httpLookup(String query) async {
    final key = getApiKey().trim();
    if (key.isEmpty) {
      debugPrint('[WebSearch] HTTP Wikipedia (no Tavily key) query="$query"');
      return _wikipediaLookup(query);
    }
    httpCalls++;
    try {
      final custom = fetch;
      if (custom != null) {
        debugPrint('[WebSearch] HTTP Tavily (test fetch) query="$query"');
        final body = await custom(
          Uri.parse(kTavilySearchEndpoint).replace(queryParameters: {'q': query}),
          key,
        ).timeout(kWebSearchTimeout);
        return _parseSnippets(body);
      }
      debugPrint('[WebSearch] HTTP Tavily query="$query"');
      final request = http.Request('POST', Uri.parse(kTavilySearchEndpoint))
        ..headers.addAll({'Content-Type': 'application/json', 'Authorization': 'Bearer $key'})
        ..body = jsonEncode({'query': query, 'max_results': 3, 'search_depth': 'basic'});
      final response = await _sendWithoutRedirects(request);
      debugPrint(
        '[WebSearch] Tavily status=${response.statusCode} '
        'bodyChars=${response.body.length}',
      );
      if (response.statusCode != 200) return '';
      return _parseSnippets(response.body);
    } catch (e) {
      debugPrint('[WebSearch] Tavily THREW: $e');
      return '';
    }
  }

  Future<String> _wikipediaLookup(String query) async {
    httpCalls++;
    final uri = mediawikiSearchUri(Uri.parse('https://en.wikipedia.org'), query);
    try {
      final request = http.Request('GET', uri)..headers['Accept'] = 'application/json';
      final response = await _sendWithoutRedirects(request);
      debugPrint(
        '[WebSearch] Wikipedia status=${response.statusCode} '
        'bodyChars=${response.body.length}',
      );
      if (response.statusCode != 200) return '';
      return parseMediaWikiBody(response.body);
    } catch (e) {
      debugPrint('[WebSearch] Wikipedia THREW: $e');
      return '';
    }
  }

  Future<http.Response> _sendWithoutRedirects(http.Request request) async {
    request
      ..followRedirects = false
      ..maxRedirects = 0;
    final custom = sendRequest;
    if (custom != null) {
      return custom(request).timeout(kWebSearchTimeout);
    }
    final client = http.Client();
    try {
      return await (() async {
        final streamed = await client.send(request);
        return http.Response.fromStream(streamed);
      })().timeout(kWebSearchTimeout);
    } finally {
      client.close();
    }
  }

  static String _parseSnippets(String body) {
    final dynamic json;
    try {
      json = jsonDecode(body);
    } catch (_) {
      return '';
    }
    if (json is! Map) return '';
    final results = json['results'];
    if (results is! List || results.isEmpty) return '';
    final buf = StringBuffer();
    for (final raw in results) {
      if (raw is! Map) continue;
      final title = raw['title']?.toString() ?? '';
      final desc = raw['content']?.toString() ?? '';
      final pieces = <String>[if (title.trim().isNotEmpty) title, if (desc.trim().isNotEmpty) desc];
      for (final piece in pieces) {
        final cleaned = SearchInjection.clipSnippet(piece);
        if (cleaned.isEmpty) continue;
        if (buf.isNotEmpty) buf.write(' ');
        buf.write(cleaned);
        if (buf.length >= kSearchSnippetCharCap) break;
      }
      if (buf.length >= kSearchSnippetCharCap) break;
    }
    return SearchInjection.clipSnippet(buf.toString());
  }
}
