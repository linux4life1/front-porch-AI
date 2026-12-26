// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/services/services.dart';

import 'waifu_opencode_seat.dart';
import 'waifu_session.dart';
import 'waifu_store.dart';
import 'waifu_stage.dart';
import 'waifu_review.dart';
import 'waifu_opencode.dart';
import 'waifu_turn_receipt.dart';

class WaifuHistory {
  WaifuHistory(this.seat, this.store, this.changed, this.cancelled);
  final WaifuOpenCodeSeat seat;
  WaifuSession get session => seat.session;
  final WaifuStore? store;
  final VoidCallback changed;
  final bool Function() cancelled;
  WaifuStage get _stage => WaifuStage.of(session);
  String? lastAssistantMessageId;

  String? turnFirstId;
  // Keep the preview for exactly as long as OpenCode can restore this turn.
  ({int owner, List<WaifuPatch> patches, List<WaifuWriteRecord> writes, WaifuWriteRecord? last, List<String> verified})? _redoReceipt;
  bool get _canRedo => _redoReceipt != null;
  bool get canUndo => !session.running && seat.sessionId != null && lastAssistantMessageId != null && !_canRedo;
  bool get canRedo => !session.running && seat.sessionId != null && _canRedo;

  Future<void> undo() async {
    final client = seat.client;
    final sid = seat.sessionId;
    var mid = turnFirstId ?? lastAssistantMessageId;
    if (client == null || sid == null || session.running || _canRedo) return;
    mid ??= waifuTurnStartAssistantId(await client.listMessages(sid));
    if (mid == null || mid.isEmpty) {
      session.transcript.add(_stage.nothingToUndo());
      changed();
      return;
    }
    try {
      await client.revert(sessionId: sid, messageId: mid);
      lastAssistantMessageId = mid;
      _redoReceipt = (
        owner: session.receiptOwner,
        patches: session.latestPatches,
        writes: session.turnWrites.toList(),
        last: session.lastWrite,
        verified: session.turnVerifyPaths.toList(),
      );
      clearReceipt();
      session.transcript.add(_stage.reverted());
    } catch (e) {
      session.transcript.add(_stage.snag(e));
    }
    changed();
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
    changed();
    await store?.saveLast(session);
  }

  Future<void> captureDiff(OpenCodeClient client, String sid) async {
    try {
      final info = await client.latestAssistant(sid);
      if (info?['id'] != lastAssistantMessageId) return;
      final parent = info?['parentID'];
      if (parent is! String || parent.isEmpty) return;
      var patches = WaifuPatch.fromSnapshots(await client.fetchMessageDiff(sid, parent));
      // Snapshot summaries finish asynchronously inside OpenCode.
      if (patches.isEmpty && session.turnWrites.isNotEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        if (cancelled()) return;
        patches = WaifuPatch.fromSnapshots(await client.fetchMessageDiff(sid, parent));
      }
      if (!cancelled() && patches.isNotEmpty) {
        session.latestPatches = waifuBoundPatches(patches);
      }
    } catch (e) {
      debugPrint('[Waifu] Turn diff unavailable (${e.runtimeType})');
    }
  }

  void clearReceipt() {
    session.latestPatches = const [];
    session.turnWrites.clear();
    session.lastWrite = null;
    session.turnVerifyPaths.clear();
  }

  void onCompletedTool(OpenCodeToolEvent event) {
    if (event.callId.isNotEmpty && !completedCalls.add(event.callId)) return;
    final toolPatches = waifuToolPatches(event, session.folderRoot).toList();
    if (toolPatches.isNotEmpty) {
      session.latestPatches = waifuBoundPatches([...session.latestPatches, ...toolPatches]);
    }
    for (final change in waifuToolChanges(event, session.folderRoot)) {
      session.receiptOwner = session.activeMember;
      session.turnWrites.add(change);
      session.lastWrite = change;
    }
  }

  final completedCalls = <String>{};
  void reset() {
    completedCalls.clear();
    turnFirstId = null;
    lastAssistantMessageId = null;
    _redoReceipt = null;
  }
}
