// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class ComfyRunCancelled implements Exception {
  const ComfyRunCancelled();

  @override
  String toString() => 'Cancelled.';
}

class ComfyRunLedger {
  final Set<String> _running = {};
  final Set<String> _cancelled = {};
  int _submitting = 0;
  bool _stopWhenSubmitted = false;
  bool _stopNext = false;

  void submitting() {
    _submitting++;
    if (_stopNext) _stopWhenSubmitted = true;
  }

  void clearStop() => _stopNext = false;

  bool get stopIsPending => _stopNext;

  Future<void> submitted(String root, String? id) async {
    _submitting--;
    if (id == null) return;
    _running.add(id);
    if (_stopWhenSubmitted) {
      _stopWhenSubmitted = _submitting > 0;
      _cancelled.add(id);
      await _stop(root, id);
    }
  }

  bool isCancelled(String id) => _cancelled.contains(id);

  void finished(String id) {
    _running.remove(id);
    _cancelled.remove(id);
  }

  Future<void> cancel(String root, {bool beforePost = false}) async {
    if (beforePost) _stopNext = true;
    if (_submitting > 0) _stopWhenSubmitted = true;
    final ids = _running.toList();
    _cancelled.addAll(ids);
    for (final id in ids) {
      await _stop(root, id);
    }
  }

  Future<void> _stop(String root, String id) async {
    const wait = Duration(seconds: 5);
    const json = {'Content-Type': 'application/json'};
    try {
      var running = await _isRunning(root, id);
      await http
          .post(
            Uri.parse('$root/queue'),
            headers: json,
            body: jsonEncode({
              'delete': [id],
            }),
          )
          .timeout(wait);
      running = running == true || await _isRunning(root, id) == true;
      if (running) {
        await http.post(Uri.parse('$root/interrupt'), headers: json, body: jsonEncode({'prompt_id': id})).timeout(wait);
      }
    } catch (e) {
      debugPrint('ComfyUI: could not stop $id: $e');
    }
  }

  Future<bool?> _isRunning(String root, String id) async {
    try {
      final r = await http.get(Uri.parse('$root/queue')).timeout(const Duration(seconds: 5));
      if (r.statusCode != 200) return null;
      final running = (jsonDecode(r.body) as Map)['queue_running'];
      if (running is! List) return null;
      return running.any((entry) => entry is List && entry.contains(id));
    } catch (_) {
      return null;
    }
  }
}
