// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The requests the app sends to the engine, and the one line they wait in.

part of 'kobold_service.dart';

class _RequestState {
  final KoboldRequestQueue queue = KoboldRequestQueue();

  final KoboldWire wire = KoboldWire();

  KoboldSlotKeeper? keeper;
  Future<KoboldKeeperPlan> Function()? debugPlan;

  int aborts = 0;

  final toolCrashGuard = KoboldToolCrashGuard();

  final Set<_Waiting> waiting = {};

  Completer<void>? speedTest;

  bool speedTestHasEngine = false;

  bool dropStoppedReplies() {
    var any = false;
    for (final w in waiting.toList()) {
      if (w.stillWant?.call() != false) continue;
      waiting.remove(w);
      w.left.complete();
      any = true;
    }
    return any;
  }
}

class _Waiting {
  _Waiting(this.stillWant);
  final bool Function()? stillWant;
  final Completer<void> left = Completer<void>();
}

final Expando<_RequestState> _requestStates = Expando('fpai.koboldRequests');

extension KoboldServiceRequests on KoboldService {
  _RequestState get _requests => _requestStates[this] ??= _RequestState();

  Future<LlmToolResponse?> _generateWithTools(GenerationParams params, List<Map<String, dynamic>> tools) async {
    final speedTest = _requests.speedTest;
    if (speedTest != null) await speedTest.future;
    if (!isReady) return null;
    final reasoningOff = !params.reasoningEnabled || params.reasoningMaxTokens == 0;
    if (reasoningOff && toolCrashGuard.blocks(toolConfigurationKey)) {
      return null; // The caller owns the one existing text floor.
    }
    http.Client? mine;
    return _runSerialized<LlmToolResponse?>(() async {
      if (params.stillWantTools?.call() == false) return null;
      if (params.cancel?.isCancelled ?? false) return null;
      toolCrashGuard.begin(toolConfigurationKey, reasoningOff: reasoningOff);
      return postOpenAiChatWithTools(
        _baseUrl,
        params,
        tools,
        thinkingModelKey: requestModel,
        foldSystemIntoUser: _systemRole.foldSystemIntoUser,
        toolChoice: params.toolChoice,
        registerClient: (client) {
          mine = client;
          _requests.wire.hold(client);
          _cutWhenCancelled(params, client);
        },
        onDone: () => _requests.wire.release(mine),
      );
    });
  }

  Future<void Function()> _holdForSpeedTest() async {
    _requests.speedTest ??= Completer<void>();
    liveProgress.heldBy = 'the speed test';
    notify();
    await _waitForIdle();
    if (_requests.speedTest != null) _requests.speedTestHasEngine = true;
    return _endSpeedTestHold;
  }

  void _endSpeedTestHold() {
    final held = _requests.speedTest;
    _requests.speedTest = null;
    _requests.speedTestHasEngine = false;
    liveProgress.heldBy = null;
    held?.complete();
    notify();
  }

  Future<T> _runSerialized<T>(Future<T> Function() body) => _requests.queue.run(() async {
    try {
      await _idleRequestStart();
      _keeper.helperStart();
      return await body();
    } finally {
      _idleRequestEnd();
    }
  });

  Stream<String> _generateStream(GenerationParams params) async* {
    final speedTest = _requests.speedTest;
    var ticket = speedTest == null ? _requests.queue.enter() : null;
    // Stop owns a waiting foreground turn even when it intentionally
    // bypasses the saved chat slot (a private group scene).
    final reply = params.stillWant != null || params.kvChat != null;
    final chat = reply && params.images?.isNotEmpty != true ? params.kvChat : null;
    bool wanted() => (params.stillWant?.call() ?? true) && !(params.cancel?.isCancelled ?? false);
    final waiting = reply ? _Waiting(params.stillWant) : null;
    if (waiting != null) _requests.waiting.add(waiting);
    var counted = false;
    var touched = false;
    var sent = false;
    var broken = false;
    var aborts = 0;
    http.Client? mine;
    try {
      if (speedTest != null) {
        await Future.any([speedTest.future, ?waiting?.left.future]);
        if (!wanted()) return;
      }
      final place = ticket ??= _requests.queue.enter();
      if (waiting == null) {
        await place.turn;
      } else {
        await Future.any([place.turn, waiting.left.future]);
        _requests.waiting.remove(waiting);
      }
      if (!wanted()) return;
      counted = true;
      await _idleRequestStart();
      touched = true;
      if (chat == null) {
        _keeper.helperStart();
      } else {
        await _keeper.chatStart(chat, actor: params.kvActor, actorCount: params.kvActorCount);
      }
      if (!wanted()) return;
      aborts = _requests.aborts;
      yield* streamOpenAiChat(
        _baseUrl,
        params,
        thinkingModelKey: requestModel,
        foldSystemIntoUser: _systemRole.foldSystemIntoUser,
        registerClient: (client) {
          sent = true;
          mine = client;
          _requests.wire.hold(client);
          _cutWhenCancelled(params, client);
        },
        onDone: () => _requests.wire.release(mine),
      ).handleError((Object error, StackTrace stack) {
        broken = _requests.aborts == aborts;
        Error.throwWithStackTrace(error, stack);
      });
    } finally {
      _requests.waiting.remove(waiting);
      void done() {
        if (counted) _idleRequestEnd();
        ticket?.release();
      }

      if (!touched || chat == null) {
        done();
      } else {
        unawaited(_keeper.chatEnd(chat, actor: params.kvActor, ok: sent && !broken).catchError((Object e) => debugPrint('[Kobold] saving the chat failed: $e')).whenComplete(done));
      }
    }
  }

  void _abortGeneration() {
    _requests.aborts++;
    _requests.wire.cut();
    if (_requests.speedTestHasEngine) return;
    _postAbort();
  }

  void _cutWhenCancelled(GenerationParams params, http.Client client) {
    params.cancel?.whenCancelled.then((_) {
      if (_requests.wire.holds(client)) _abortGeneration();
    });
  }

  bool _dropStoppedReplies() => _requests.dropStoppedReplies();

  Future<void> _waitForIdle() => _requests.queue.waitForIdle();

  bool get speedTestHolds => _requests.speedTest != null;
}
