// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'voice_creation_worker.dart';
import 'voice_draft_pool.dart';

class VoiceOperation {
  VoiceOperation(this.draft, this.take, {required this.audition});
  final VoiceDraft draft;
  final String take;
  final bool audition;
  final done = Completer<void>();
  final interrupted = Completer<void>();
  Future<void>? drain;
  bool get cancelled => interrupted.isCompleted;

  Future<T> waitForSetup<T>(Future<T> setup) => Future.any([interrupted.future.then<T>((_) => throw const VoiceGenerationInterrupted()), setup]);

  void cancel() {
    if (!cancelled) interrupted.complete();
  }
}
