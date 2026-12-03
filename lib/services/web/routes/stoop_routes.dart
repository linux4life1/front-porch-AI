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
import 'dart:typed_data';

import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf_router/shelf_router.dart';
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'package:front_porch_ai/services/backporch/backporch.dart';
import 'package:front_porch_ai/services/web/facade/facades.dart';
import 'package:front_porch_ai/services/web/util/util.dart';

class WebStoopRoutes {
  WebStoopRoutes(this._facade, Router router) {
    _wsHandler = webSocketHandler(_relayMessageSocket);

    router.get('/api/stoop/aup', _aup);
    router.post('/api/stoop/auth/signup', _authCall('/auth/signup'));
    router.post('/api/stoop/auth/login', _authCall('/auth/login'));
    router.post('/api/stoop/auth/refresh', _authCall('/auth/refresh'));
    router.post('/api/stoop/auth/logout', _stoopLogout);
    router.post('/api/stoop/auth/forgot', _authCall('/auth/forgot'));

    router.get('/api/stoop/me', _tokenCall('GET', '/auth/me'));
    router.delete('/api/stoop/me', _tokenCall('DELETE', '/auth/me'));
    router.post('/api/stoop/me/accept-policy', _tokenCall('POST', '/auth/accept-policy'));
    router.post('/api/stoop/me/display-name', _tokenCall('POST', '/auth/display-name'));
    router.post('/api/stoop/me/nsfw', _tokenCall('POST', '/auth/nsfw'));
    router.post('/api/stoop/me/profile', _tokenCall('POST', '/me/profile'));
    router.post('/api/stoop/me/email', _tokenCall('POST', '/auth/change-email'));
    router.delete('/api/stoop/me/email', _tokenCall('DELETE', '/auth/change-email'));
    router.post('/api/stoop/me/resend-verification', _tokenCall('POST', '/auth/resend-verification'));
    router.post('/api/stoop/me/avatar', _avatarUpload);
    router.delete('/api/stoop/me/avatar', _tokenCall('DELETE', '/me/avatar'));
    router.post('/api/stoop/2fa/setup', _tokenCall('POST', '/2fa/setup'));
    router.post('/api/stoop/2fa/enable', _tokenCall('POST', '/2fa/enable'));
    router.post('/api/stoop/2fa/disable', _tokenCall('POST', '/2fa/disable'));

    router.get('/api/stoop/browse', _browse);
    router.get('/api/stoop/cards/<id>', _cardCall('GET', ''));
    router.delete('/api/stoop/cards/<id>', _cardCall('DELETE', ''));
    router.post('/api/stoop/cards/<id>/vote', _cardCall('POST', '/vote'));
    router.post('/api/stoop/cards/<id>/download', _download);
    router.post('/api/stoop/cards/<id>/report', _report);
    router.get('/api/stoop/cards/<id>/comments', _cardCall('GET', '/comments'));
    router.post('/api/stoop/cards/<id>/comments', _cardCall('POST', '/comments'));
    router.post('/api/stoop/cards/<id>/comment-flags', _commentFlags);
    router.delete('/api/stoop/cards/<id>/comments/<cid>', _commentCall('DELETE', ''));
    router.post('/api/stoop/cards/<id>/comments/<cid>/report', _commentCall('POST', '/report'));
    router.post('/api/stoop/cards/<id>/comments/<cid>/reply', _commentCall('POST', '/reply'));
    router.delete('/api/stoop/cards/<id>/comments/<cid>/reply', _commentCall('DELETE', '/reply'));
    router.post('/api/stoop/cards/<id>/comments/<cid>/reply/report', _commentCall('POST', '/reply/report'));
    router.get('/api/stoop/creators/<id>', _creatorCall('GET', ''));
    router.post('/api/stoop/creators/<id>/follow', _follow);

    router.get('/api/stoop/me/following', _tokenCall('GET', '/me/following'));
    router.get('/api/stoop/me/characters', _tokenCall('GET', '/me/characters'));
    router.get('/api/stoop/me/downloads', _tokenCall('GET', '/me/downloads'));
    router.get('/api/stoop/me/messages', _tokenCall('GET', '/me/messages'));
    router.get('/api/stoop/me/messages/unread', _tokenCall('GET', '/me/messages/unread'));
    router.post('/api/stoop/me/messages/read', _tokenCall('POST', '/me/messages/read'));
    router.post('/api/stoop/me/messages', _tokenCall('POST', '/me/messages'));

    router.get('/api/stoop/assets/<id>', _asset);
    router.get('/api/stoop/ws', _ws);
  }

  final StoopFacade _facade;
  late final shelf.Handler _wsHandler;

  static String? _token(shelf.Request request) => request.headers['x-stoop-token'];

  static Future<Map<String, dynamic>?> _jsonBody(shelf.Request request) async {
    final raw = await RequestBody.readString(request);
    if (raw.trim().isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  Future<shelf.Response> _relay(
    shelf.Request request,
    String method,
    String upstreamPath, {
    bool tokenRequired = true,
    String? query,
    Map<String, dynamic>? bodyOverride,
  }) async {
    final token = _token(request);
    if (tokenRequired && (token == null || token.isEmpty)) {
      return JsonResponse.error(401, 'stoop_not_signed_in');
    }
    Map<String, dynamic>? body = bodyOverride;
    if (body == null && method != 'GET') {
      body = await _jsonBody(request);
      if (body == null) return JsonResponse.badRequest('Invalid JSON body');
    }
    try {
      final res = await _facade.forward(
        method: method,
        upstreamPath: upstreamPath,
        query: query,
        token: token,
        webSession: Cookies.sessionToken(request),
        jsonBody: body,
      );
      return shelf.Response(res.status, body: res.body, headers: {'Content-Type': 'application/json; charset=utf-8'});
    } catch (_) {
      return JsonResponse.error(502, 'stoop_unreachable');
    }
  }

  shelf.Handler _authCall(String upstreamPath) =>
      (shelf.Request request) => _relay(request, 'POST', upstreamPath, tokenRequired: false);

  Future<shelf.Response> _stoopLogout(shelf.Request request) {
    _facade.clearAssetToken(Cookies.sessionToken(request));
    return _relay(request, 'POST', '/auth/logout', tokenRequired: false);
  }

  shelf.Handler _tokenCall(String method, String upstreamPath) =>
      (shelf.Request request) =>
          _relay(request, method, upstreamPath, query: method == 'GET' ? request.url.query : null);

  Future<shelf.Response> Function(shelf.Request, String) _cardCall(String method, String suffix) =>
      (shelf.Request request, String id) => _relay(
        request,
        method,
        '/characters/${Uri.encodeComponent(id)}$suffix',
        query: method == 'GET' ? request.url.query : null,
      );

  Future<shelf.Response> Function(shelf.Request, String, String) _commentCall(String method, String suffix) =>
      (request, id, cid) =>
          _relay(request, method, '/characters/${Uri.encodeComponent(id)}/comments/${Uri.encodeComponent(cid)}$suffix');

  Future<shelf.Response> _commentFlags(shelf.Request request, String id) =>
      _relay(request, 'PATCH', '/characters/${Uri.encodeComponent(id)}');

  Future<shelf.Response> Function(shelf.Request, String) _creatorCall(String method, String suffix) =>
      (shelf.Request request, String id) => _relay(
        request,
        method,
        '/creators/${Uri.encodeComponent(id)}$suffix',
        query: method == 'GET' ? request.url.query : null,
      );

  shelf.Response _aup(shelf.Request request) => JsonResponse.ok({
    'id': kStoopAupId,
    'intro': kStoopAupIntro,
    'sections': [
      for (final s in kStoopAupSections) {'title': s.title, 'body': s.body},
    ],
  });

  Future<shelf.Response> _browse(shelf.Request request) =>
      _relay(request, 'GET', '/characters', query: request.url.query);

  Future<shelf.Response> _download(shelf.Request request, String id) async {
    final token = _token(request);
    if (token == null || token.isEmpty) {
      return JsonResponse.error(401, 'stoop_not_signed_in');
    }
    if (!_facade.canImport) {
      return JsonResponse.error(503, 'library_unavailable');
    }
    try {
      final body = await _jsonBody(request);
      final clientType = body?['type']?.toString();
      final result = await _facade.downloadAndImport(
        token,
        id,
        clientType: clientType,
        listingName: body?['name']?.toString(), // additive; older PWAs omit it
        webSession: Cookies.sessionToken(request),
      );
      final ok = result['ok'] == true;
      if (!ok) return JsonResponse.error(422, '${result['error']}');
      return JsonResponse.ok(result);
    } on BackporchApiException catch (e) {
      return JsonResponse.error(e.statusCode, e.code);
    } catch (_) {
      return JsonResponse.error(502, 'stoop_unreachable');
    }
  }

  Future<shelf.Response> _report(shelf.Request request, String id) async {
    final body = await _jsonBody(request);
    if (body == null) return JsonResponse.badRequest('Invalid JSON body');
    final reason = '${body['reason'] ?? ''}';
    if (!stoopReportReasonOk(reason)) {
      return JsonResponse.error(400, 'reason_required');
    }
    return _relay(
      request,
      'POST',
      '/reports',
      bodyOverride: {'characterId': id, 'category': '${body['category'] ?? 'OTHER'}', 'reason': reason},
    );
  }

  Future<shelf.Response> _avatarUpload(shelf.Request request) async {
    final token = _token(request);
    if (token == null || token.isEmpty) {
      return JsonResponse.error(401, 'stoop_not_signed_in');
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in request.read()) {
      builder.add(chunk);
      if (builder.length > 12 * 1024 * 1024) {
        return JsonResponse.error(413, 'payload_too_large');
      }
    }
    if (builder.isEmpty) return JsonResponse.badRequest('Empty body');
    try {
      final res = await _facade.forwardAvatarUpload(
        token: token,
        bytes: builder.takeBytes(),
        contentType: request.headers['content-type'] ?? 'application/octet-stream',
        webSession: Cookies.sessionToken(request),
      );
      return shelf.Response(res.status, body: res.body, headers: {'Content-Type': 'application/json; charset=utf-8'});
    } catch (_) {
      return JsonResponse.error(502, 'stoop_unreachable');
    }
  }

  Future<shelf.Response> _follow(shelf.Request request, String id) async {
    final body = await _jsonBody(request);
    if (body == null) return JsonResponse.badRequest('Invalid JSON body');
    final want = body['follow'] == true;
    return _relay(
      request,
      want ? 'POST' : 'DELETE',
      '/creators/${Uri.encodeComponent(id)}/follow',
      bodyOverride: const {},
    );
  }

  Future<shelf.Response> _asset(shelf.Request request, String id) async {
    try {
      final asset = await _facade.assetBytes(
        id,
        token: _token(request),
        webSession: Cookies.sessionToken(request),
        thumb: request.url.queryParameters['v'] == 'thumb',
      );
      if (asset == null) return JsonResponse.error(401, 'stoop_not_signed_in');
      final (status, bytes, contentType) = asset;
      if (status < 200 || status >= 300) {
        return JsonResponse.error(status, 'asset_$status');
      }
      return shelf.Response.ok(bytes, headers: {'Content-Type': contentType, 'Cache-Control': 'private, max-age=3600'});
    } catch (_) {
      return JsonResponse.error(502, 'stoop_unreachable');
    }
  }

  Future<shelf.Response> _ws(shelf.Request request) async {
    final origin = request.headers['origin'];
    if (origin != null && !wsOriginAllowed(request, origin)) {
      return JsonResponse.forbidden('Cross-origin WebSocket rejected');
    }
    return await _wsHandler(request);
  }

  void _relayMessageSocket(WebSocketChannel browser, _) {
    WebSocketChannel? upstream;
    var closed = false;
    Timer? authTimeout;

    void shutDown() {
      if (closed) return;
      closed = true;
      authTimeout?.cancel();
      upstream?.sink.close();
      browser.sink.close();
    }

    authTimeout = Timer(const Duration(seconds: 10), shutDown);

    browser.stream.listen(
      (frame) {
        if (upstream != null) {
          upstream!.sink.add(frame);
          return;
        }
        authTimeout?.cancel();
        String token = '';
        String thread = '';
        try {
          final decoded = jsonDecode(frame as String);
          if (decoded is Map) {
            token = '${decoded['token'] ?? ''}';
            thread = '${decoded['thread'] ?? ''}'.trim();
          }
        } catch (_) { /* no-op */ }
        if (token.isEmpty) {
          shutDown();
          return;
        }
        final up = WebSocketChannel.connect(Uri.parse(_facade.messageSocketUrl));
        up.sink.add(jsonEncode({'type': 'auth', 'token': token, if (thread.isNotEmpty) 'thread': thread}));
        upstream = up;
        up.ready.then((_) {
          if (closed) return;
          up.stream.listen(browser.sink.add, onDone: shutDown, onError: (_) => shutDown());
        }, onError: (_) => shutDown());
      },
      onDone: shutDown,
      onError: (_) => shutDown(),
    );
  }
}
