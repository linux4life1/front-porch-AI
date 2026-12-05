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
import 'package:web_socket_channel/web_socket_channel.dart';

class StreamHub {
  StreamHub(
    Stream<String> tokenStream,
    this._isGenerating, {
    bool Function()? isScenarioProse,
  }) : _isScenarioProse = isScenarioProse {
    _tokenSub = tokenStream.listen(_onToken);
  }

  final bool Function() _isGenerating;
  final bool Function()? _isScenarioProse;
  final Set<WebSocketChannel> _clients = {};

  bool get hasClients => _clients.isNotEmpty;
  StreamSubscription<String>? _tokenSub;

  final StringBuffer _pendingTokens = StringBuffer();
  Timer? _tokenFlushTimer;
  bool _pendingScenarioProse = false;

  String? _pendingImpersonate;
  Timer? _impersonateFlush;

  Map<String, dynamic>? _activeProcessing;

  void register(WebSocketChannel channel) {
    _clients.add(channel);
    _send(channel, {'event': 'connected'});
    if (_isGenerating()) _send(channel, {'event': 'generating'});
    final processing = _activeProcessing;
    if (processing != null) _send(channel, processing);
    channel.stream.listen(
      (msg) => _onClientMessage(channel, msg),
      onDone: () => _clients.remove(channel),
      onError: (_) => _clients.remove(channel),
      cancelOnError: true,
    );
    debugPrint('[StreamHub] client connected (${_clients.length} total)');
  }

  void broadcastChatUpdate() => broadcast({'event': 'chat_updated'});

  void broadcastImpersonate(String accumulated) {
    _pendingImpersonate = accumulated;
    _impersonateFlush ??= Timer(const Duration(milliseconds: 33), _flushImpersonate);
  }

  void broadcastImpersonateDone() {
    _flushImpersonate();
    broadcast({'event': 'impersonate_done'});
  }

  void _flushImpersonate() {
    _impersonateFlush?.cancel();
    _impersonateFlush = null;
    final data = _pendingImpersonate;
    _pendingImpersonate = null;
    if (data == null) return;
    broadcast({'event': 'impersonate', 'data': data});
  }

  void broadcastProcessing(Map<String, dynamic> event) {
    _activeProcessing = event['active'] == true ? Map.of(event) : null;
    broadcast(event);
  }

  void broadcast(Map<String, dynamic> event) {
    if (_clients.isEmpty) return;
    final encoded = jsonEncode(event);
    final dead = <WebSocketChannel>[];
    for (final c in _clients) {
      try {
        c.sink.add(encoded);
      } catch (_) {
        dead.add(c);
      }
    }
    for (final d in dead) {
      _clients.remove(d);
    }
  }

  void _onToken(String token) {
    if (token == '__DONE__') {
      _flushPendingTokens();
      broadcast({'event': 'done'});
    } else if (token == '__ERROR__') {
      _flushPendingTokens();
      broadcast({'event': 'error'});
    } else {
      if (_pendingTokens.isEmpty) {
        _pendingScenarioProse = _isScenarioProse?.call() ?? false;
      }
      _pendingTokens.write(token);
      _tokenFlushTimer ??= Timer(const Duration(milliseconds: 33), _flushPendingTokens);
    }
  }

  void _flushPendingTokens() {
    _tokenFlushTimer?.cancel();
    _tokenFlushTimer = null;
    if (_pendingTokens.isEmpty) return;
    final data = _pendingTokens.toString();
    _pendingTokens.clear();
    broadcast({
      'event': 'token',
      'data': data,
      if (_pendingScenarioProse) 'scenarioProse': true,
    });
  }

  void _onClientMessage(WebSocketChannel channel, dynamic raw) {
    if (raw is! String) return;
    try {
      final data = jsonDecode(raw);
      if (data is Map && data['type'] == 'ping') {
        _send(channel, {'event': 'pong'});
      }
    } catch (_) {
      /* no-op */
    }
  }

  void _send(WebSocketChannel channel, Map<String, dynamic> event) {
    try {
      channel.sink.add(jsonEncode(event));
    } catch (_) {
      /* no-op */
    }
  }

  Future<void> dispose() async {
    await _tokenSub?.cancel();
    _tokenSub = null;
    _flushPendingTokens();
    _flushImpersonate();
    for (final c in _clients.toList()) {
      try {
        await c.sink.close();
      } catch (_) {
        /* no-op */
      }
    }
    _clients.clear();
  }
}
