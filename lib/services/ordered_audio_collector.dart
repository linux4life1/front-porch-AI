// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// OrderedAudioCollector — the "tape drive" for Kokoro TTS.
//
// This class ensures that audio chunks generated in parallel (across multiple
// workers) are always played back in the correct original order, while still
// allowing parallel generation for speed.
//
// It also provides built-in deduplication so that retries or re-dispatched
// chunks cannot cause repetition.

import 'dart:io';

import 'package:flutter/foundation.dart';

class OrderedAudioCollector {
  int _nextExpectedIndex = 0;
  final Map<int, File> _buffer = {};
  final Set<int> _seen = {};
  final int maxLookahead;

  OrderedAudioCollector({this.maxLookahead = 6});

  List<File> submit(int originalIndex, File audioFile) {
    if (_seen.contains(originalIndex)) {
      debugPrint('[OrderedCollector] Duplicate chunk #$originalIndex received and discarded.');
      return const [];
    }
    _seen.add(originalIndex);

    if (originalIndex == _nextExpectedIndex) {
      final ready = <File>[audioFile];
      _nextExpectedIndex++;
      ready.addAll(_drainBuffer());
      return ready;
    } else if (originalIndex > _nextExpectedIndex) {
      if (_buffer.length >= maxLookahead) {
        final oldestIndex = _buffer.keys.reduce((a, b) => a < b ? a : b);
        _buffer.remove(oldestIndex);
        debugPrint('[OrderedCollector] Buffer full. Dropped oldest buffered chunk #$oldestIndex.');
      }
      _buffer[originalIndex] = audioFile;
      debugPrint('[OrderedCollector] Buffered future chunk #$originalIndex (next expected: $_nextExpectedIndex)');
      return const [];
    } else {
      debugPrint('[OrderedCollector] Late chunk #$originalIndex received (already played past it).');
      return const [];
    }
  }

  List<File> _drainBuffer() {
    final ready = <File>[];
    while (_buffer.containsKey(_nextExpectedIndex)) {
      final file = _buffer.remove(_nextExpectedIndex)!;
      ready.add(file);
      _nextExpectedIndex++;
    }
    return ready;
  }

  void reset() {
    _nextExpectedIndex = 0;
    _buffer.clear();
    _seen.clear();
  }
}
