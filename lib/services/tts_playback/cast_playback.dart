// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import '../chat/scenario_speech.dart';

/// A single owner for an entire passage, including gaps between voices.
/// A superseded Future cannot stop the new owner or advance its queue.
class CastPlayback {
  int _ticket = 0;
  String? messageId;
  void cancel() {
    messageId = null;
    _ticket++;
  }

  Future<void> run(
    List<SpeechPart> parts, {
    String? id,
    void Function()? changed,
    required bool Function() current,
    required Future<void> Function() stop,
    Future<void> Function()? prepare,
    required Future<void> Function(SpeechPart part, bool Function() owned) speak,
  }) async {
    final ticket = ++_ticket;
    messageId = id;
    bool owned() => ticket == _ticket && current();
    Timer? guard;
    try {
      // Preempt an existing designer once. Requests queued during this
      // passage must remain queued when a different speaker takes over.
      await Future.wait([stop(), if (prepare != null) prepare()]);
      if (!owned()) return;
      guard = Timer.periodic(const Duration(milliseconds: 100), (timer) {
        if (ticket != _ticket) {
          timer.cancel();
          return;
        }
        if (!current()) {
          timer.cancel();
          cancel();
          unawaited(stop());
        }
      });
      for (final part in parts) {
        if (!owned()) break;
        await speak(part, owned);
      }
    } finally {
      guard?.cancel();
      if (ticket == _ticket) {
        messageId = null;
        if (!current()) await stop();
        changed?.call();
      }
    }
  }
}
