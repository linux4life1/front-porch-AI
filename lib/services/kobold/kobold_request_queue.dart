// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The line to KoboldCpp. Its cache holds one conversation at a time, and any
// request can change it, so the requests that touch it go out one by one, in
// the order they were asked for.

import 'dart:async';

class KoboldQueueTicket {
  KoboldQueueTicket._(this.turn, this._behind);

  final Future<void> turn;
  final Completer<void> _behind;
  bool _released = false;

  void release() {
    if (_released) return;
    _released = true;
    unawaited(turn.whenComplete(_behind.complete));
  }
}

class KoboldRequestQueue {
  Future<void> _last = Future<void>.value();

  KoboldQueueTicket enter() {
    final behind = Completer<void>();
    final ticket = KoboldQueueTicket._(_last, behind);
    _last = behind.future;
    return ticket;
  }

  Future<T> run<T>(Future<T> Function() body) async {
    final ticket = enter();
    try {
      await ticket.turn;
      return await body();
    } finally {
      ticket.release();
    }
  }

  Future<void> waitForIdle() => _last;
}
