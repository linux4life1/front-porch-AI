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
import 'dart:io';

import 'waifu_lessons.dart';
import 'waifu_review.dart';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/waifu/waifu_coworker_prompt.dart';
import 'package:front_porch_ai/services/waifu/waifu_jail.dart';
import 'package:front_porch_ai/services/waifu/waifu_opencode.dart';
import 'package:front_porch_ai/services/waifu/waifu_opencode_seat.dart';
import 'package:front_porch_ai/services/waifu/waifu_permissions.dart';
import 'package:front_porch_ai/services/waifu/waifu_question.dart';
import 'package:front_porch_ai/services/waifu/waifu_session.dart';
import 'package:front_porch_ai/services/waifu/waifu_sit_down.dart';
import 'package:front_porch_ai/services/waifu/waifu_speech.dart';
import 'package:front_porch_ai/services/waifu/waifu_stage.dart';
import 'package:front_porch_ai/services/waifu/waifu_store.dart';
import 'package:front_porch_ai/services/waifu/waifu_todos.dart';
import 'package:front_porch_ai/services/waifu/waifu_tokens.dart';
import 'package:front_porch_ai/services/waifu/waifu_tool_rows.dart';
import 'package:front_porch_ai/services/waifu/waifu_turn_receipt.dart';

class WaifuHarness
    implements
        OpenCodeEventSink,
        OpenCodeToolInputSink,
        OpenCodeToolMessageSink,
        OpenCodeInteractionSink {
  WaifuHarness({
    required this.session,
    OpenCodeManager? manager,
    OpenCodeClient? client,
    String? sessionId,
    OpenCodePorchBackend? backend,
    OpenCodePorchBackend? Function()? backendOf,
    this.keepLoaded,
    this.onChanged,
    this.onAsk,
    this.onQuestion,
    this.store,
    FutureOr<Map<String, dynamic>> Function()? mcpConfigOf,
    Directory? Function()? skillsDirOf,
    String Function(String url)? remoteKeyFor,
  }) : seat = WaifuOpenCodeSeat(
         session: session,
         manager: manager,
         client: client,
         sessionId: sessionId,
         backend: backend,
         backendOf: backendOf,
         mcpConfigOf: mcpConfigOf,
         skillsDirOf: skillsDirOf,
         remoteKeyFor: remoteKeyFor,
       );

  final WaifuSession session;
  final WaifuOpenCodeSeat seat;

  final Future<void> Function(Future<void> Function() turn)? keepLoaded;
  final WaifuStore? store;
  void Function()? onChanged;
  WaifuAskFn? onAsk;
  WaifuQuestionFn? onQuestion;

  bool _aborted = false;
  int? _liveIndex;
  String? _lastAssistantMessageId;

  String? _turnFirstId;
  String? _speechId;
  // Keep the preview for exactly as long as OpenCode can restore this turn.
  ({
    int owner,
    List<WaifuPatch> patches,
    List<WaifuWriteRecord> writes,
    WaifuWriteRecord? last,
    List<String> verified,
  })?
  _redoReceipt;
  bool get _canRedo => _redoReceipt != null;
  final _asides = <String, String>{};
  bool _awaitingResult = false;
  final _completedCalls = <String>{};
  final _questions = <String>{};
  final _permissionReplies = <String>{};
  final _think = WaifuThinkGate();

  WaifuTodos get todos => session.todos;
  bool get isRunning => session.running;
  bool get canUndo =>
      !session.running &&
      seat.sessionId != null &&
      _lastAssistantMessageId != null &&
      !_canRedo;
  bool get canRedo => !session.running && seat.sessionId != null && _canRedo;

  void applyPathMode(WaifuPathMode next) {
    session.pathMode = next;
    _emit();
  }

  void applyMode(WaifuMode next) {
    session.mode = next;
    _emit();
  }

  void applyToolsOptIn(bool optIn) {
    session.mcpOptIn = optIn;
    _emit();
  }

  void refreshMeter() => _emit();

  Future<void> undo() async {
    final client = seat.client;
    final sid = seat.sessionId;
    var mid = _turnFirstId ?? _lastAssistantMessageId;
    if (client == null || sid == null || session.running || _canRedo) return;
    mid ??= waifuTurnStartAssistantId(await client.listMessages(sid));
    if (mid == null || mid.isEmpty) {
      session.transcript.add(_stage.nothingToUndo());
      _emit();
      return;
    }
    try {
      await client.revert(sessionId: sid, messageId: mid);
      _lastAssistantMessageId = mid;
      _redoReceipt = (
        owner: session.receiptOwner,
        patches: session.latestPatches,
        writes: session.turnWrites.toList(),
        last: session.lastWrite,
        verified: session.turnVerifyPaths.toList(),
      );
      _clearReceipt();
      session.transcript.add(_stage.reverted());
    } catch (e) {
      session.transcript.add(_stage.snag(e));
    }
    _emit();
    await store?.saveLast(session);
  }

  Future<void> redo() async {
    final client = seat.client;
    final sid = seat.sessionId;
    final saved = _redoReceipt;
    if (client == null || sid == null || saved == null || session.running) {
      return;
    }
    try {
      await client.unrevert(sid);
      if (!identical(_redoReceipt?.writes, saved.writes)) return;
      session.receiptOwner = saved.owner;
      session.latestPatches = saved.patches;
      session.lastWrite = saved.last;
      session.turnWrites
        ..clear()
        ..addAll(saved.writes);
      session.turnVerifyPaths
        ..clear()
        ..addAll(saved.verified);
      _redoReceipt = null;
      session.transcript.add(_stage.restored());
    } catch (e) {
      session.transcript.add(_stage.snag(e));
    }
    _emit();
    await store?.saveLast(session);
  }

  Future<void> compact() async {
    if (session.running) return;
    _aborted = false;
    session.running = true;
    _emit();
    try {
      final previous = session.openCodeSessionId ?? seat.sessionId;
      if (previous == null) {
        throw StateError('Send a task before folding older turns.');
      }
      late final OpenCodeClient client;
      Future<void> fold() async {
        if (_aborted) return;
        final ready = await seat.ensure();
        if (_aborted) return;
        if (ready == null || seat.sessionId != previous) {
          throw StateError('The original OpenCode session is unavailable.');
        }
        client = ready;
        await client.summarize(
          previous,
          providerId: kOpenCodePorchProvider,
          modelId: seat.modelSlot,
        );
      }

      final hold = keepLoaded;
      await (hold == null ? fold() : hold(fold));
      if (_aborted) return;
      final summary = await client.latestAssistant(previous);
      if (summary == null ||
          summary['summary'] != true ||
          summary['error'] != null) {
        throw StateError('OpenCode did not return a completed summary.');
      }
      // The summary request still includes the old context. The next regular
      // model request will give us the real post-compaction usage.
      session.compactPasses++;
      session.tokensFromApi = false;
      session.tokensUsed = 0;
      _lastAssistantMessageId = null;
      _turnFirstId = null;
      _redoReceipt = null;
      session.transcript.add(
        const WaifuMessage.stage(
          'Older turns folded. The full transcript stays here.',
        ),
      );
    } catch (e) {
      if (!_aborted) session.transcript.add(_stage.snag(e));
    } finally {
      session.running = false;
      _emit();
    }
    await store?.saveLast(session);
    await _drainQueue();
  }

  Future<void> send(
    String task, {
    Uint8List? imagePng,
    String? imagePath,
  }) async {
    var text = task.trim();
    if (text.isEmpty && imagePng == null) return;
    if (session.running) {
      session.queued.add(
        WaifuQueuedFollowUp(
          text: text.isEmpty ? '(photo)' : text,
          imagePng: imagePng,
          imagePath: imagePath,
        ),
      );
      _emit();
      return;
    }
    if (text.isEmpty) text = '(photo)';
    if (!session.toolsSupported) {
      session.transcript
        ..add(WaifuMessage.user(text, imagePath: imagePath))
        ..add(_stage.noTools());
      _emit();
      await store?.saveLast(session);
      return;
    }
    _aborted = false;
    _liveIndex = null;
    _redoReceipt = null;
    _lastAssistantMessageId = null;
    _asides.clear();
    _awaitingResult = false;
    _completedCalls.clear();
    _questions.clear();
    _permissionReplies.clear();
    _clearReceipt();
    _turnFirstId = null;
    _speechId = null;
    session.running = true;
    session.transcript.add(WaifuMessage.user(text, imagePath: imagePath));
    // Until this turn reports usage, grow the last reading by new text
    // only. Recounting the transcript would resurrect compacted history.
    session.tokensFromApi = false;
    session.tokensUsed += waifuEstimateTokens(
      text + lessonContext(session.lessons, text),
    );
    final responseStart = session.transcript.length;
    final boardTask = session.taskFor(text);
    final review = imagePng == null ? session.reviewTaskFor(text) : null;
    final owner = review?.owner;
    final reviewer = session.activeMember;
    if (session.title.isEmpty) session.title = waifuTitleFrom(text);
    _emit();
    try {
      final hold = keepLoaded;
      Future<void> turn() async {
        if (!_aborted) await _forward(text, imagePng: imagePng);
      }

      try {
        await (hold == null ? turn() : hold(turn));
      } on LlmToolTransportException catch (e) {
        session.transcript.add(_stage.cannotReachModel(e.message));
      } catch (e) {
        session.transcript.add(_stage.snag(e));
      }
      if (!_aborted && review != null && owner != null) {
        session.recordReview(
          review,
          owner: owner,
          reviewer: reviewer,
          replies: session.transcript.skip(responseStart),
        );
      }
      if (!session.tokensFromApi) {
        for (final message in session.transcript.skip(responseStart)) {
          if (message.kind != WaifuMsgKind.stage) {
            session.tokensUsed += waifuEstimateTokens(message.text);
            if (message.reasoning.trim() != message.text.trim()) {
              session.tokensUsed += waifuEstimateTokens(message.reasoning);
            }
          }
        }
      }
      boardTask?.turns.add(
        WaifuTaskTurn(
          start: responseStart - 1,
          end: session.transcript.length,
          speaker: reviewer,
          review: review != null,
          patches: session.latestPatches,
        ),
      );
      await store?.saveLast(session);
    } finally {
      session.running = false;
      _liveIndex = null;
      _emit();
    }
    await _drainQueue();
  }

  Future<void> _drainQueue() async {
    if (_aborted || session.queued.isEmpty) return;
    final next = session.queued.removeAt(0);
    await send(next.text, imagePng: next.imagePng, imagePath: next.imagePath);
  }

  void abort() {
    _aborted = true;
    session.queued.clear();
    final id = seat.sessionId;
    final client = seat.client;
    if (id != null && client != null) {
      unawaited(
        client.abort(id).catchError((Object e) {
          debugPrint('[waifu] OpenCode abort failed: $e');
        }),
      );
    }
    if (session.running) {
      session.transcript.add(_stage.stopped());
    }
    _emit();
  }

  Future<void> _forward(String text, {Uint8List? imagePng}) async {
    final client = await seat.ensure();
    final sid = seat.sessionId;
    _emit();
    if (_aborted) return;
    if (client == null || sid == null) {
      session.transcript.add(_stage.noModel());
      return;
    }
    Future<void> pump(Uint8List? png) {
      final turn = seat.turnModel;
      return client.promptAndPump(
        sessionId: sid,
        parts: openCodePromptParts(
          text: text + lessonContext(session.lessons, text),
          imagePng: png,
        ),
        system: waifuTurnVoice(session),
        agent: openCodeAgentForMode(session.mode),
        providerID: turn.providerId,
        modelID: turn.modelId,
        sink: this,
      );
    }

    final start = session.transcript.length;
    try {
      try {
        await pump(imagePng);
      } on OpenCodeStreamClosed {
        rethrow;
      } catch (e) {
        if (imagePng == null) rethrow;
        debugPrint('[waifu] photo turn failed, retrying as text: $e');
        session.transcript.add(_stage.noPhotos());
        await pump(null);
      }
      if (!_aborted && _turnFirstId != null && session.mode != WaifuMode.plan) {
        await _captureDiff(client, sid);
      }
      // A spoken intention before a tool is not a result. Keep the one-shot
      // report for a silent finish, but never talk over errors or cancellation.
      bool needsResult() =>
          !_aborted &&
          !session.transcript
              .skip(start)
              .any((m) => m.kind == WaifuMsgKind.stage) &&
          (_awaitingResult || !waifuTurnSpoke(session.transcript));
      if (needsResult()) {
        if (session.transcript
            .skip(start)
            .any((m) => m.kind == WaifuMsgKind.tool)) {
          final reportTurn = seat.turnModel;
          await client.promptAndPump(
            sessionId: sid,
            parts: openCodePromptParts(
              text: 'In one sentence, tell me what just happened in your own voice. Use only the observed tool results. Do not take any further actions.',
            ),
            system: waifuTurnVoice(session),
            agent: 'waifu-report',
            providerID: reportTurn.providerId,
            modelID: reportTurn.modelId,
            sink: this,
          );
        }
        if (needsResult()) session.transcript.add(_stage.quietFinish());
      }
    } on OpenCodeStreamClosed catch (e) {
      seat.drop();
      session.transcript.add(_stage.lostLine(e));
    } catch (e) {
      session.transcript.add(_stage.snag(e));
    }
  }

  @override
  void onTextDelta(
    String delta, {
    String messageId = '',
    bool thinking = false,
  }) {
    if (messageId.isNotEmpty) onToolMessage(messageId);
    if (delta.isEmpty) return;
    if (thinking && waifuThinkingNoise(delta)) return;
    if (!thinking && delta.trim().isNotEmpty) _awaitingResult = false;
    final idx = _ensureLiveAssistant(thinking: thinking);
    if (!thinking && messageId.isNotEmpty) {
      if (_speechId != null &&
          _speechId != messageId &&
          session.transcript[idx].text.isNotEmpty) {
        delta = '\n\n$delta';
      }
      _speechId = messageId;
    }
    session.transcript[idx] = _think.applyDelta(
      session.transcript[idx],
      delta,
      thinking: thinking,
    );
    _emit();
  }

  @override
  void onToolInput(OpenCodeToolEvent event) {
    if (_aborted ||
        session.interaction != WaifuInteraction.chatty ||
        event.callId.isEmpty ||
        _asides.length >= 3 ||
        !const {'read', 'edit', 'write'}.contains(event.name) ||
        _asides.containsKey(event.callId)) {
      return;
    }
    final raw = event.input['coworkerLine'];
    if (raw is! String || raw.length > 180 || raw.contains('\n')) return;
    final line = raw.trim();
    if (line.isEmpty || _asides.containsValue(line)) return;
    final card = session.coworker;
    final samples = '${card.firstMessage}\n${card.mesExample}'.toLowerCase();
    final sentences = line.toLowerCase().split(RegExp(r'[.!?。！？]+'));
    if (sentences.any(
      (sentence) =>
          sentence.trim().length >= 16 && samples.contains(sentence.trim()),
    )) {
      return;
    }
    _asides[event.callId] = line;
    final index = _ensureLiveAssistant(thinking: false);
    final message = session.transcript[index];
    if (message.text.trimRight().endsWith(line)) return;
    session.transcript[index] = message.copyWith(
      text: message.text.isEmpty ? line : '${message.text}\n\n$line',
    );
    _speechId = event.messageId;
    _emit();
  }

  @override
  void onToolMessage(String messageId) {
    _lastAssistantMessageId = messageId;
    _turnFirstId ??= messageId;
  }

  @override
  void onTool({
    required String name,
    required String detail,
    required bool ok,
    bool pending = false,
    String callId = '',
  }) {
    if (_asides.isNotEmpty) _awaitingResult = true;
    waifuUpsertToolRow(
      session.transcript,
      name: name,
      detail: detail,
      ok: ok,
      pending: pending,
      callId: callId,
    );
    final idx = _ensureLiveAssistant(thinking: false);
    session.transcript[idx] = waifuWithToolChip(
      session.transcript[idx],
      WaifuToolChip(
        name: name,
        detail: detail,
        ok: ok,
        pending: pending,
        callId: callId,
      ),
    );
    _emit();
  }

  @override
  void onPermissionAsk(OpenCodePermissionAsked ask) {
    unawaited(_guardInteraction(_replyPermission(ask)));
  }

  @override
  void onTodo(List<OpenCodeTodoItem> todos) {
    session.todos.write([
      for (var i = 0; i < todos.length; i++)
        {
          'id': '${i + 1}',
          'content': todos[i].content,
          'status': todos[i].status,
        },
    ]);
    unawaited(
      waifuSaveTodos(session.folderRoot, session.todos).catchError((Object e) {
        onError('Could not save project tasks: $e');
      }),
    );
    _emit();
  }

  @override
  void onIdle() {
    final idx = _liveIndex;
    if (idx != null && idx < session.transcript.length) {
      final cur = session.transcript[idx];
      final start = cur.thinkingStartMs;
      var next = cur;
      if (start != null && cur.thinkingMs == 0) {
        next = next.copyWith(
          thinkingMs: DateTime.now().millisecondsSinceEpoch - start,
        );
      }
      session.transcript[idx] = next;
    }
    _liveIndex = null;
    _emit();
  }

  int _ensureLiveAssistant({required bool thinking}) {
    if (_liveIndex != null &&
        _liveIndex! >= 0 &&
        _liveIndex! < session.transcript.length &&
        session.transcript[_liveIndex!].kind == WaifuMsgKind.assistant) {
      return _liveIndex!;
    }
    for (var i = session.transcript.length - 1; i >= 0; i--) {
      final k = session.transcript[i].kind;
      if (k == WaifuMsgKind.user) break;
      if (k == WaifuMsgKind.assistant) {
        _liveIndex = i;
        return i;
      }
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    session.transcript.add(
      WaifuMessage.assistant(
        '',
        speaker: session.activeMember,
        thinkingStartMs: thinking ? now : null,
      ),
    );
    _liveIndex = session.transcript.length - 1;
    return _liveIndex!;
  }

  @override
  void onError(String message) {
    session.transcript.add(_stage.snag(message));
    _emit();
  }

  @override
  void onTokens({required int promptTokens, required int outputTokens}) {
    final used = promptTokens + outputTokens;
    if (used <= 0) return;
    session.tokensUsed = used;
    session.tokensFromApi = true;
    _emit();
  }

  Future<void> _captureDiff(OpenCodeClient client, String sid) async {
    try {
      final info = await client.latestAssistant(sid);
      if (info?['id'] != _lastAssistantMessageId) return;
      final parent = info?['parentID'];
      if (parent is! String || parent.isEmpty) return;
      var patches = WaifuPatch.fromSnapshots(
        await client.fetchMessageDiff(sid, parent),
      );
      // Snapshot summaries finish asynchronously inside OpenCode.
      if (patches.isEmpty && session.turnWrites.isNotEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        if (_aborted) return;
        patches = WaifuPatch.fromSnapshots(
          await client.fetchMessageDiff(sid, parent),
        );
      }
      if (!_aborted && patches.isNotEmpty) {
        session.latestPatches = waifuBoundPatches(patches);
      }
    } catch (e) {
      debugPrint('[Waifu] Turn diff unavailable (${e.runtimeType})');
    }
  }

  void _clearReceipt() {
    session.latestPatches = const [];
    session.turnWrites.clear();
    session.lastWrite = null;
    session.turnVerifyPaths.clear();
  }

  @override
  void onCompletedTool(OpenCodeToolEvent event) {
    if (event.callId.isNotEmpty && !_completedCalls.add(event.callId)) return;
    final toolPatches = waifuToolPatches(event, session.folderRoot).toList();
    if (toolPatches.isNotEmpty) {
      session.latestPatches = waifuBoundPatches([
        ...session.latestPatches,
        ...toolPatches,
      ]);
    }
    for (final change in waifuToolChanges(event, session.folderRoot)) {
      session.receiptOwner = session.activeMember;
      session.turnWrites.add(change);
      session.lastWrite = change;
    }
  }

  @override
  void onQuestionAsked(OpenCodeQuestionAsked event) {
    if (!_questions.add(event.id)) return;
    unawaited(_guardInteraction(_answer(event)));
  }

  Future<void> _guardInteraction(Future<void> action) async {
    try {
      await action;
    } catch (e) {
      if (!_aborted) {
        onError('Could not deliver your decision to OpenCode: $e');
        abort();
      }
    }
  }

  Future<void> _answer(OpenCodeQuestionAsked event) async {
    final client = seat.client;
    if (client == null || event.sessionId != seat.sessionId) return;
    final answers = <List<String>>[];
    for (final question in event.questions) {
      final request = WaifuQuestionRequest.fromOpenCode(question);
      final answer = await onQuestion?.call(request) ?? const <String>[];
      if (_aborted || event.sessionId != seat.sessionId) return;
      if (answer.isEmpty) break;
      answers.add(answer);
    }
    final complete =
        answers.isNotEmpty && answers.length == event.questions.length;
    await _deliverStaleTolerant(
      client.answerQuestion(event.id, complete ? answers : null),
    );
  }

  /// A decision delivery can race the server that issued the ask: a re-sit,
  /// a duplicate event or an already-answered request makes OpenCode reply 404.
  /// That is not a safety failure and must not abort the turn — the stream
  /// close surfaces a genuinely dead seat on its own.
  Future<void> _deliverStaleTolerant(Future<void> delivery) async {
    try {
      await delivery;
    } on StateError catch (e) {
      if (!e.message.contains('404')) rethrow;
      debugPrint('[waifu] decision already resolved server-side: $e');
    }
  }

  Future<void> _replyPermission(OpenCodePermissionAsked ask) async {
    final client = seat.client;
    final id = seat.sessionId;
    if (client == null || id == null) return;
    if (ask.sessionId != id) return;
    if (!_permissionReplies.add(ask.permissionId)) return;
    String response;
    if (session.mode == WaifuMode.yolo) {
      response = 'once';
    } else {
      final verdict = classifyWaifuPermission(
        permission: ask.permission,
        patterns: ask.patterns,
        folderJail: session.pathMode == WaifuPathMode.folderJail,
      );
      if (verdict == WaifuPermissionVerdict.allow) {
        response = 'once';
      } else if (verdict == WaifuPermissionVerdict.deny) {
        response = 'reject';
      } else {
        final decision =
            await onAsk?.call(
              WaifuAskRequest(
                toolName: ask.permission,
                summary: ask.patterns.join('\n'),
              ),
            ) ??
            WaifuAskDecision.deny;
        response = switch (decision) {
          WaifuAskDecision.allowOnce => 'once',
          WaifuAskDecision.allowAlways => 'always',
          WaifuAskDecision.deny => 'reject',
        };
      }
    }
    if (_aborted || id != seat.sessionId) return;
    await _deliverStaleTolerant(
      client.respondPermission(
        sessionId: id,
        permissionId: ask.permissionId,
        response: response,
      ),
    );
  }

  WaifuStage get _stage => WaifuStage.of(session);

  void _emit() => onChanged?.call();
}
