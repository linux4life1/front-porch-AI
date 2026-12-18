// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

part of 'voice_creation.dart';

class _Operation {
  _Operation(this.draft, this.take, {required this.audition});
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
