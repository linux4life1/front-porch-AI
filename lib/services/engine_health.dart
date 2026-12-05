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

import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/app_version.dart';

class EngineHealth extends ChangeNotifier {
  EngineHealth._();

  static final EngineHealth instance = EngineHealth._();

  static const String expressions = 'Expressions';
  static const String kokoro = 'Kokoro voice';
  static const String piper = 'Piper voice';
  static const String whisper = 'Voice input';
  static const String drawThings = 'Draw Things';
  static const String embeddings = 'Memory embeddings';

  static const List<String> _order = [expressions, kokoro, piper, whisper, drawThings, embeddings];

  final Map<String, EngineHealthEntry> _entries = {for (final name in _order) name: EngineHealthEntry(name)};

  void Function(String engine, String reason)? onFirstFailure;

  List<EngineHealthEntry> get entries => [for (final name in _order) _entries[name]!];

  void reportNative(String engine) {
    final entry = _entries[engine];
    if (entry == null) return;
    entry.nativeCount++;
    notifyListeners();
  }

  void reportFailure(String engine, String reason, {bool expected = false}) {
    final entry = _entries[engine];
    if (entry == null) return;
    entry.failureCount++;
    entry.lastFailureReason = reason;
    if (!expected && !entry.noticeFired) {
      entry.noticeFired = true;
      onFirstFailure?.call(engine, reason);
    }
    notifyListeners();
  }

  String buildReport() {
    final b = StringBuffer()
      ..writeln('Front Porch AI $appVersion (${Platform.operatingSystem})')
      ..writeln('Engine status this session:');
    for (final e in entries) {
      b.write('- ${e.name}: ');
      if (e.nativeCount == 0 && e.failureCount == 0) {
        b.writeln('not used');
        continue;
      }
      b.writeln('ok ×${e.nativeCount}, failed ×${e.failureCount}');
      if (e.lastFailureReason != null) {
        b.writeln('  last failure: ${e.lastFailureReason}');
      }
    }
    return b.toString();
  }

  @visibleForTesting
  void resetForTest() {
    for (final e in _entries.values) {
      e.nativeCount = 0;
      e.failureCount = 0;
      e.lastFailureReason = null;
      e.noticeFired = false;
    }
    onFirstFailure = null;
  }
}

class EngineHealthEntry {
  final String name;
  int nativeCount = 0;
  int failureCount = 0;
  String? lastFailureReason;
  bool noticeFired = false;

  EngineHealthEntry(this.name);
}
