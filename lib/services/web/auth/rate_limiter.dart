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

import 'dart:io' show InternetAddress;

class RateLimiter {
  RateLimiter({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;

  static const int _freeAttempts = 5;
  static const Duration _baseLockout = Duration(seconds: 15);
  static const Duration _maxLockout = Duration(minutes: 15);

  static const int _ipWindowMax = 50;
  static const Duration _ipWindow = Duration(minutes: 5);

  static const int setupWindowMax = 10;
  static const Duration setupWindow = Duration(minutes: 15);

  static const int _maxKeys = 2048;

  static const int _keepKeys = _maxKeys * 3 ~/ 4;

  static const Duration _userIdleTtl = Duration(minutes: 30);

  final Map<String, _Attempts> _byUser = {};
  final Map<String, List<DateTime>> _byIp = {};
  final Map<String, List<DateTime>> _setupByIp = {};

  Duration? lockoutFor(String username) {
    final a = _byUser[username];
    if (a == null || a.failures < _freeAttempts) return null;
    final lockUntil = a.lastFailure.add(_lockoutDuration(a.failures));
    final remaining = lockUntil.difference(_now());
    return remaining.isNegative ? null : remaining;
  }

  bool ipAllowed(String? ip) {
    final key = _ipKey(ip);
    final hits = _byIp[key];
    if (hits == null) return true;
    final cutoff = _now().subtract(_ipWindow);
    hits.removeWhere((t) => t.isBefore(cutoff));
    if (hits.isEmpty) _byIp.remove(key);
    return hits.length < _ipWindowMax;
  }

  void recordFailure(String username, String? ip) {
    if (_byUser.length >= _maxKeys) _sweep();
    final a = _byUser.putIfAbsent(username, _Attempts.new);
    a.failures++;
    a.lastFailure = _now();
    _touchIp(ip);
  }

  void recordSuccess(String username) => _byUser.remove(username);

  bool setupIpAllowed(String? ip) {
    final key = _ipKey(ip);
    final hits = _setupByIp[key];
    if (hits == null) return true;
    final cutoff = _now().subtract(setupWindow);
    hits.removeWhere((t) => t.isBefore(cutoff));
    if (hits.isEmpty) _setupByIp.remove(key);
    return hits.length < setupWindowMax;
  }

  void recordSetupAttempt(String? ip) {
    final key = _ipKey(ip);
    if (_setupByIp.length >= _maxKeys) _sweep();
    (_setupByIp[key] ??= []).add(_now());
  }

  int get trackedKeys => _byUser.length + _byIp.length + _setupByIp.length;

  void _touchIp(String? ip) {
    final key = _ipKey(ip);
    if (_byIp.length >= _maxKeys) _sweep();
    (_byIp[key] ??= []).add(_now());
  }

  String _ipKey(String? ip) {
    final trimmed = ip?.trim() ?? '';
    if (trimmed.isEmpty) return '_unknown';
    final parsed = InternetAddress.tryParse(trimmed);
    if (parsed == null || parsed.isLoopback) return '_unknown';
    return trimmed;
  }

  void _sweep() {
    final now = _now();

    void prune(Map<String, List<DateTime>> map, Duration window) {
      final cutoff = now.subtract(window);
      map.removeWhere((_, hits) {
        hits.removeWhere((t) => t.isBefore(cutoff));
        return hits.isEmpty;
      });
      if (map.length <= _keepKeys) return;
      final byRecency = map.keys.toList()..sort((a, b) => map[b]!.last.compareTo(map[a]!.last));
      for (final k in byRecency.skip(_keepKeys)) {
        map.remove(k);
      }
    }

    prune(_byIp, _ipWindow);
    prune(_setupByIp, setupWindow);

    _byUser.removeWhere((_, a) {
      if (now.difference(a.lastFailure) <= _userIdleTtl) return false;
      if (a.failures < _freeAttempts) return true;
      return a.lastFailure.add(_lockoutDuration(a.failures)).isBefore(now);
    });
    if (_byUser.length > _keepKeys) {
      final byRecency = _byUser.keys.toList()
        ..sort((a, b) => _byUser[b]!.lastFailure.compareTo(_byUser[a]!.lastFailure));
      for (final k in byRecency.skip(_keepKeys)) {
        _byUser.remove(k);
      }
    }
  }

  Duration _lockoutDuration(int failures) {
    final over = failures - _freeAttempts; // 0 at the first locked attempt
    final ms = _baseLockout.inMilliseconds * (1 << over.clamp(0, 16));
    return ms >= _maxLockout.inMilliseconds ? _maxLockout : Duration(milliseconds: ms);
  }
}

class _Attempts {
  int failures = 0;
  DateTime lastFailure = DateTime.fromMillisecondsSinceEpoch(0);
}
