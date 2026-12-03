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

import 'package:flutter/foundation.dart';

class RealismPermissionWatch {
  RealismPermissionWatch({
    required bool Function() allowed,
    required this.turnBusy,
    required this.turn,
    required this.onChange,
    Future<void>? ready,
  }) : _read = allowed,
       _allowed = allowed() {
    if (ready != null) unawaited(ready.then((_) => _allowed = _read()));
  }

  final bool Function() _read;
  final bool Function() turnBusy;
  final Listenable turn;

  final void Function(bool allowed) onChange;

  bool _allowed;
  bool _waiting = false;

  bool get allowed => _allowed;

  void settingsChanged() {
    if (_read() == _allowed) return;
    if (turnBusy()) {
      if (!_waiting) {
        _waiting = true;
        turn.addListener(_turnChanged);
      }
      return;
    }
    _land();
  }

  void _turnChanged() {
    if (turnBusy()) return;
    _waiting = false;
    turn.removeListener(_turnChanged);
    scheduleMicrotask(() {
      if (_read() != _allowed && !turnBusy()) _land();
    });
  }

  void _land() {
    _allowed = _read();
    onChange(_allowed);
  }
}

class UserTurnHold {
  UserTurnHold(this._notify);

  final VoidCallback _notify;
  int _open = 0;

  bool get held => _open > 0;

  void open() => _open++;

  void close() {
    if (_open == 0) return;
    if (--_open == 0) _notify();
  }
}

class RealismStartQueue {
  RealismStartQueue({required this.busy, required this.turn, required this.chatId, required this.start});

  final bool Function() busy;
  final Listenable turn;
  final String? Function() chatId;
  final void Function() start;

  String? _owedFor;
  bool _waiting = false;

  bool get waiting => _waiting;

  void request() {
    if (!busy()) {
      start();
      return;
    }
    _owedFor = chatId();
    if (_waiting) return;
    _waiting = true;
    turn.addListener(_turnChanged);
  }

  void _turnChanged() {
    if (busy()) return;
    _waiting = false;
    turn.removeListener(_turnChanged);
    final owed = _owedFor;
    _owedFor = null;
    scheduleMicrotask(() {
      if (owed == chatId()) request();
    });
  }
}
