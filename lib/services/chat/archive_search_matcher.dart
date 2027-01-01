// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:front_porch_ai/models/chat_message.dart';

/// Only primitive fields cross the worker boundary. The sole database reader
/// owns row IDs, ordering and cursor state; workers cannot read or mutate DB.
typedef ArchiveMatchInput = (String swipes, int swipeIndex, String? metadata, String? swipeMetadata, String sender, bool isUser);

String? archiveMatchSnippet(ArchiveMatchInput? input, RegExp needle) {
  if (input == null) return null;
  try {
    final (rawSwipes, rawIndex, rawMeta, rawSwipeMeta, sender, isUser) = input;
    final swipes = List<String>.from(jsonDecode(rawSwipes) as List);
    if (swipes.isEmpty) return null;
    final index = rawIndex >= 0 && rawIndex < swipes.length ? rawIndex : 0;
    final metadata = rawMeta == null ? null : jsonDecode(rawMeta) as Map<String, dynamic>?;
    final perSwipe = rawSwipeMeta == null ? null : jsonDecode(rawSwipeMeta) as List?;
    final activeMetadata = (perSwipe != null && index < perSwipe.length ? perSwipe[index] : null) ?? metadata;
    if (activeMetadata is Map && activeMetadata[kStatusBannerMeta] == true) return null;
    final visible = ChatMessage(text: swipes[index], sender: sender, isUser: isUser).displayText;
    final match = needle.firstMatch(visible);
    if (match == null) return null;
    var start = math.max(0, match.start - 70);
    var end = math.min(visible.length, match.end + 90);
    // Avoid splitting surrogate pairs at snippet edges.
    if (start > 0 && visible.codeUnitAt(start) >= 0xdc00 && visible.codeUnitAt(start) <= 0xdfff) start--;
    if (end < visible.length && visible.codeUnitAt(end) >= 0xdc00 && visible.codeUnitAt(end) <= 0xdfff) end++;
    return '${start > 0 ? '…' : ''}${visible.substring(start, end).replaceAll(RegExp(r'\s+'), ' ')}${end < visible.length ? '…' : ''}';
  } on FormatException {
    // A corrupt legacy row should not block scanning the rest of the archive.
    return null;
  } on TypeError {
    return null;
  }
}

/// A conservative two-worker lease, created only for sparse scans. A second
/// concurrent request falls back to serial matching instead of multiplying
/// worker counts on a host that may already be running a model. The caller
/// always disposes it at the bounded-request boundary.
class ArchiveMatcherPool {
  ArchiveMatcherPool._(this._workers);
  final List<_ArchiveWorker> _workers;
  static bool _leased = false;
  bool _closed = false;

  static Future<ArchiveMatcherPool?> acquire(int count) async {
    if (_leased || count < 1) return null;
    _leased = true;
    final workers = <_ArchiveWorker>[];
    try {
      for (var i = 0; i < count.clamp(1, 2); i++) {
        workers.add(await _ArchiveWorker.start());
      }
      return ArchiveMatcherPool._(workers);
    } catch (_) {
      for (final worker in workers) {
        worker.close();
      }
      _leased = false;
      return null;
    }
  }

  /// Contiguous segments are joined in request order, regardless of which
  /// worker finishes first. Each input yields a nullable excerpt at its index.
  Future<List<String?>> match(String query, List<ArchiveMatchInput?> inputs) async {
    final size = (inputs.length / _workers.length).ceil();
    final jobs = [for (var i = 0; i < _workers.length; i++) _workers[i].match(query, inputs.skip(i * size).take(size).toList())];
    final chunks = await Future.wait(jobs);
    return [for (final chunk in chunks) ...chunk];
  }

  void close() {
    if (_closed) return;
    _closed = true;
    for (final worker in _workers) {
      worker.close();
    }
    _leased = false;
  }
}

class _ArchiveWorker {
  _ArchiveWorker(this._isolate, this._input);
  final Isolate _isolate;
  final SendPort _input;

  static Future<_ArchiveWorker> start() async {
    final ready = ReceivePort();
    Isolate? isolate;
    try {
      isolate = await Isolate.spawn(_workerMain, ready.sendPort);
      final input = await ready.first.timeout(const Duration(seconds: 2)) as SendPort;
      return _ArchiveWorker(isolate, input);
    } catch (_) {
      isolate?.kill(priority: Isolate.immediate);
      rethrow;
    } finally {
      ready.close();
    }
  }

  Future<List<String?>> match(String query, List<ArchiveMatchInput?> inputs) async {
    final reply = ReceivePort();
    try {
      _input.send((reply.sendPort, query, inputs));
      final result = await reply.first.timeout(const Duration(seconds: 5));
      return List<String?>.from(result as List);
    } finally {
      reply.close();
    }
  }

  void close() => _isolate.kill(priority: Isolate.immediate);
}

void _workerMain(SendPort ready) {
  final inbox = ReceivePort();
  ready.send(inbox.sendPort);
  inbox.listen((raw) {
    final (reply, query, inputs) = raw as (SendPort, String, List<ArchiveMatchInput?>);
    final needle = RegExp(RegExp.escape(query), caseSensitive: false, unicode: true);
    reply.send([for (final input in inputs) archiveMatchSnippet(input, needle)]);
  });
}
