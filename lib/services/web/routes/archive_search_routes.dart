// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf_router/shelf_router.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/chat/archive_search.dart';
import 'package:front_porch_ai/services/web/util/util.dart';

/// Runs behind the same authentication middleware as the existing chat APIs.
/// Search terms are sent in a JSON body and neither the results nor the terms
/// are stored in browser caches or added to the active model context.
class WebArchiveSearchRoutes {
  WebArchiveSearchRoutes(Router router, {Future<AppDatabase> Function()? database}) : _database = database ?? AppDatabase.instance {
    router.get('/api/chat/archive-search/owners', _owners);
    router.post('/api/chat/archive-search', _search);
    router.post('/api/chat/archive-search/index', _index);
  }

  final Future<AppDatabase> Function() _database;

  static const _noStore = {'Cache-Control': 'no-store'};

  Future<shelf.Response> _owners(shelf.Request request) async {
    final search = ArchiveSearch(await _database());
    return JsonResponse.ok({'owners': (await search.owners()).map((o) => o.toJson()).toList()}, extraHeaders: _noStore);
  }

  Future<shelf.Response> _search(shelf.Request request) async {
    try {
      final body = await RequestBody.readJsonMap(request, maxBytes: 4096);
      final query = body['query'];
      final kind = body['ownerKind'];
      final id = body['ownerId'];
      final cursor = body['before'];
      final limit = body['limit'];
      if (query is! String ||
          (kind != null && kind is! String) ||
          (id != null && id is! String) ||
          (cursor != null && cursor is! int) ||
          (limit != null && limit is! int)) {
        return JsonResponse.badRequest('Invalid archive search.');
      }
      final search = ArchiveSearch(await _database());
      final page = await search.search(
        query,
        ownerKind: kind as String?,
        ownerId: id as String?,
        before: cursor as int?,
        limit: (limit as int?) ?? archivePageSize,
      );
      return JsonResponse.ok(page.toJson(), extraHeaders: _noStore);
    } on BodyTooLarge {
      return JsonResponse.error(413, 'Search request is too large.');
    } on FormatException {
      return JsonResponse.badRequest('Invalid archive search.');
    } on ArgumentError {
      return JsonResponse.badRequest('Invalid archive search text, filter or cursor.');
    }
  }

  Future<shelf.Response> _index(shelf.Request request) async {
    try {
      final body = await RequestBody.readJsonMap(request, maxBytes: 4096);
      final sessionId = body['sessionId'];
      final messageId = body['messageId'];
      if (sessionId is! String || messageId is! String) {
        return JsonResponse.badRequest('Invalid archive result.');
      }
      final index = await ArchiveSearch(await _database()).indexFor(sessionId, messageId);
      if (index == null) {
        return JsonResponse.error(404, 'This saved message no longer exists.');
      }
      return JsonResponse.ok({'index': index}, extraHeaders: _noStore);
    } on BodyTooLarge {
      return JsonResponse.error(413, 'Search request is too large.');
    } on FormatException {
      return JsonResponse.badRequest('Invalid archive result.');
    }
  }
}
