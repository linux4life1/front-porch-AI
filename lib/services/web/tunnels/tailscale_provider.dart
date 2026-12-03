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
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

class TailscaleStatus {
  const TailscaleStatus({required this.running, this.backendState = 'NoState', this.magicDnsName, this.ip});

  final bool running;

  final String backendState;

  final String? magicDnsName;

  final String? ip;

  bool get needsLogin => backendState == 'NeedsLogin';

  static const unavailable = TailscaleStatus(running: false);
}

enum TailscaleServeOutcome { ok, httpsDisabled, notReady, failed }

class TailscaleServeResult {
  const TailscaleServeResult(this.outcome, [this.url]);

  final TailscaleServeOutcome outcome;

  final String? url;
}

class TailscaleProvider {
  TailscaleProvider({String? executable}) : _exe = executable ?? _findExe();

  String _exe;

  bool get isInstalled => _exe.isNotEmpty;

  Future<TailscaleStatus> status() async {
    if (_exe.isEmpty) {
      try {
        final r = await Process.run('tailscale', ['version']);
        if (r.exitCode == 0) {
          _exe = _cachedExe = 'tailscale';
        }
      } catch (_) { /* no-op */ }
    }
    if (!isInstalled) return TailscaleStatus.unavailable;
    try {
      final result = await Process.run(_exe, ['status', '--json']).timeout(const Duration(seconds: 5));
      final out = result.stdout.toString();
      if (out.trim().isEmpty) return TailscaleStatus.unavailable;
      return parseStatus(out);
    } catch (e) {
      debugPrint('[Tailscale] status failed: $e');
      return TailscaleStatus.unavailable;
    }
  }

  Future<TailscaleServeResult> serve(int port) async {
    final st = await status();
    if (!st.running || st.magicDnsName == null) {
      return const TailscaleServeResult(TailscaleServeOutcome.notReady);
    }
    try {
      final result = await Process.run(_exe, [
        'serve',
        '--bg',
        '--https=443',
        'http://127.0.0.1:$port',
      ]).timeout(const Duration(seconds: 10));
      if (result.exitCode != 0) {
        final outcome = classifyServeFailure('${result.stderr}${result.stdout}');
        if (outcome == TailscaleServeOutcome.failed) {
          debugPrint('[Tailscale] serve failed: ${result.stderr}');
        }
        return TailscaleServeResult(outcome);
      }
      return TailscaleServeResult(TailscaleServeOutcome.ok, 'https://${st.magicDnsName}');
    } catch (e) {
      debugPrint('[Tailscale] serve error: $e');
      return const TailscaleServeResult(TailscaleServeOutcome.failed);
    }
  }

  Future<void> serveOff() async {
    if (!isInstalled) return;
    try {
      await Process.run(_exe, ['serve', '--https=443', 'off']).timeout(const Duration(seconds: 5));
    } catch (_) { /* no-op */ }
  }

  static TailscaleServeOutcome classifyServeFailure(String output) {
    final err = output.toLowerCase();
    if (err.contains('https') &&
        (err.contains('enable') ||
            err.contains('disabled') ||
            err.contains('not available') ||
            err.contains('feature'))) {
      return TailscaleServeOutcome.httpsDisabled;
    }
    return TailscaleServeOutcome.failed;
  }

  static TailscaleStatus parseStatus(String jsonStr) {
    try {
      final data = jsonDecode(jsonStr);
      if (data is! Map) return TailscaleStatus.unavailable;
      final self = data['Self'];
      final state = data['BackendState']?.toString() ?? 'NoState';
      String? dns;
      String? ip;
      if (self is Map) {
        final raw = self['DNSName']?.toString();
        if (raw != null && raw.isNotEmpty) {
          dns = raw.endsWith('.') ? raw.substring(0, raw.length - 1) : raw;
        }
        final ips = self['TailscaleIPs'];
        if (ips is List && ips.isNotEmpty) ip = ips.first.toString();
      }
      return TailscaleStatus(running: state == 'Running', backendState: state, magicDnsName: dns, ip: ip);
    } catch (_) {
      return TailscaleStatus.unavailable;
    }
  }

  static const String installUrl = 'https://tailscale.com/download';

  static const String enableHttpsUrl = 'https://login.tailscale.com/admin/dns';

  static const String iosAppUrl = 'https://apps.apple.com/app/tailscale/id1470499037';
  static const String androidAppUrl = 'https://play.google.com/store/apps/details?id=com.tailscale.ipn';

  Future<String?> login() async {
    if (!isInstalled) return null;
    try {
      final proc = await Process.start(_exe, ['up']);
      final completer = Completer<String?>();
      final urlRe = RegExp(r'https://login\.tailscale\.com/\S+');
      void scan(String line) {
        final m = urlRe.firstMatch(line);
        if (m != null && !completer.isCompleted) {
          completer.complete(m.group(0));
        }
      }

      proc.stdout.transform(const SystemEncoding().decoder).listen(scan);
      proc.stderr.transform(const SystemEncoding().decoder).listen(scan);
      proc.exitCode.then((_) {
        if (!completer.isCompleted) completer.complete(null);
      });
      return await completer.future.timeout(const Duration(seconds: 20), onTimeout: () => null);
    } catch (e) {
      debugPrint('[Tailscale] login error: $e');
      return null;
    }
  }

  static String? _cachedExe;

  static String _findExe() {
    final cached = _cachedExe;
    if (cached != null) return cached;
    const candidates = [
      '/usr/bin/tailscale',
      '/usr/local/bin/tailscale',
      '/Applications/Tailscale.app/Contents/MacOS/Tailscale',
      r'C:\Program Files\Tailscale\tailscale.exe',
    ];
    for (final c in candidates) {
      if (File(c).existsSync()) return _cachedExe = c;
    }
    return '';
  }
}
