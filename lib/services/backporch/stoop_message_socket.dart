// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'backporch_api.dart';
import 'stoop_card.dart';
import 'stoop_message.dart';

class StoopMessageSocket {
  final String Function() _token;
  final BackporchApi _api = BackporchApi();

  WebSocket? _ws;
  bool _disposed = false;
  bool _inboxOpen = false;
  Timer? _reconnect;

  final _messages = StreamController<StoopMessage>.broadcast();
  final _modTyping = StreamController<bool>.broadcast();

  static final _cardStats = StreamController<StoopCardStats>.broadcast();

  final ValueNotifier<int> unread = ValueNotifier<int>(0);

  Stream<StoopMessage> get onMessage => _messages.stream;

  Stream<bool> get onModTyping => _modTyping.stream;

  static Stream<StoopCardStats> get onCardStats => _cardStats.stream;

  @visibleForTesting
  Duration? get pingInterval => _ws?.pingInterval;

  StoopMessageSocket(this._token) {
    _initUnread();
    _connect();
  }

  Future<void> _initUnread() async {
    final t = _token();
    if (t.isEmpty) return;
    try {
      unread.value = await _api.unreadMessageCount(t);
    } catch (_) {
      /* no-op */
    }
  }

  Future<void> _connect() async {
    if (_disposed) return;
    final t = _token();
    if (t.isEmpty) {
      _scheduleReconnect();
      return;
    }
    final wsBase = _api.baseUrl.replaceFirst('http', 'ws');
    try {
      final ws = await WebSocket.connect('$wsBase/ws');
      if (_disposed) {
        await ws.close();
        return;
      }
      ws.add(jsonEncode({'type': 'auth', 'token': t}));
      _ws = ws;
      ws.pingInterval = const Duration(seconds: 30);
      ws.listen(_onData, onDone: _scheduleReconnect, onError: (_) => _scheduleReconnect(), cancelOnError: true);
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    _ws = null;
    if (_disposed) return;
    _reconnect?.cancel();
    _reconnect = Timer(const Duration(seconds: 3), _connect);
  }

  void _onData(dynamic data) {
    Map<String, dynamic> j;
    try {
      j = jsonDecode(data as String) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    switch (j['type']) {
      case 'message':
        final m = StoopMessage.fromJson(j['message'] as Map<String, dynamic>);
        _messages.add(m);
        if (m.fromMod && !_inboxOpen) unread.value = unread.value + 1;
        break;
      case 'typing':
        if (j['fromMod'] == true) _modTyping.add(j['isTyping'] == true);
        break;
      case 'cardStats':
        _cardStats.add(StoopCardStats.fromJson(j));
        break;
    }
  }

  void sendTyping(bool isTyping) {
    try {
      _ws?.add(jsonEncode({'type': 'typing', 'isTyping': isTyping}));
    } catch (_) {
      /* no-op */
    }
  }

  void setInboxOpen(bool open) {
    _inboxOpen = open;
    if (open) unread.value = 0;
  }

  void dispose() {
    _disposed = true;
    _reconnect?.cancel();
    _ws?.close();
    _messages.close();
    _modTyping.close();
    unread.dispose();
  }
}
