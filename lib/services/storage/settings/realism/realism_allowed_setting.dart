// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import '../settings_base.dart';

mixin RealismAllowedSetting on SettingsBase {
  static const _key = 'realism_allowed';
  static const _blockedKey = 'realism_blocked_at';
  static const _sinceKey = 'realism_allowed_since';
  static const _owedKey = 'realism_start_owed';

  bool? _allowedSet;
  DateTime? _blockedSet;
  DateTime? _sinceSet;
  Set<String>? _owedSet;

  bool get realismAllowed => _allowedSet ?? prefs?.getBool(k(_key)) ?? true;

  DateTime? get realismBlockedAt => _blockedSet ?? _readTime(_blockedKey);

  DateTime? get realismAllowedSince => _sinceSet ?? _readTime(_sinceKey);

  bool savedWhileRealismBlocked(DateTime savedAt) {
    final from = realismBlockedAt;
    final to = realismAllowedSince;
    if (from == null || to == null || to.isBefore(from)) return false;
    final at = _seconds(savedAt);
    return !at.isBefore(from) && at.isBefore(to);
  }

  Future<void> setRealismAllowed(bool value, {DateTime? now}) async {
    final was = realismAllowed;
    _allowedSet = value;
    await prefs?.setBool(k(_key), value);
    if (value != was) {
      final at = _seconds(now ?? DateTime.now());
      if (value) {
        _sinceSet = at;
      } else {
        _blockedSet = at;
      }
      await prefs?.setInt(k(value ? _sinceKey : _blockedKey), at.millisecondsSinceEpoch);
    }
    notify();
  }

  Set<String> get realismStartOwed => _owedSet ??= (prefs?.getStringList(k(_owedKey)) ?? const []).toSet();

  Future<void> oweRealismStart(Iterable<String> sessionIds) => _writeOwed({...realismStartOwed, ...sessionIds});

  Future<void> settleRealismStart(String sessionId) async {
    if (!realismStartOwed.contains(sessionId)) return;
    await _writeOwed({...realismStartOwed}..remove(sessionId));
  }

  Future<void> _writeOwed(Set<String> ids) async {
    _owedSet = ids;
    await prefs?.setStringList(k(_owedKey), ids.toList());
  }

  DateTime? _readTime(String key) {
    final ms = prefs?.getInt(k(key));
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  static DateTime _seconds(DateTime t) => DateTime.fromMillisecondsSinceEpoch(t.millisecondsSinceEpoch ~/ 1000 * 1000);
}
