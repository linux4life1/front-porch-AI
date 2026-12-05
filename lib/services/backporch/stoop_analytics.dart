// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';

import 'package:front_porch_ai/app_version.dart';
import 'package:front_porch_ai/providers/auth_state.dart';
import 'package:front_porch_ai/services/backporch/backporch_api.dart';
import 'package:front_porch_ai/services/backporch/backporch_auth_store.dart';
import 'package:front_porch_ai/services/services.dart';

class StoopAnalytics {
  StoopAnalytics(this._auth, this._hardware, {BackporchApi? api, BackporchAuthStore? store})
    : _api = api ?? BackporchApi(),
      _store = store ?? BackporchAuthStore() {
    _auth.addListener(_maybePing);
    unawaited(_maybePing()); // in case we're already signed in at startup
  }

  final AuthState _auth;
  final HardwareService _hardware;
  final BackporchApi _api;
  final BackporchAuthStore _store;

  bool _pinged = false; // once per launch

  Future<void> _maybePing() async {
    if (_pinged) return;
    if (!_auth.isLoggedIn || _auth.needsPolicyAcceptance || !_auth.analyticsEnabled) {
      return;
    }
    final token = _auth.accessToken;
    if (token == null || token.isEmpty) return;

    _pinged = true;
    try {
      await _api.sendAppPing(accessToken: token, payload: await _payload());
    } catch (_) {
      _pinged = false; // transient failure — let the next auth change retry
    }
  }

  Future<Map<String, dynamic>> _payload() async {
    final hw = _hardware.hardwareInfo;
    return {
      'installId': await _store.installId(),
      'platform': Platform.isMacOS
          ? 'macos'
          : Platform.isWindows
          ? 'windows'
          : Platform.isLinux
          ? 'linux'
          : 'other',
      'osVersion': _osVersion(),
      'appVersion': appVersion,
      'locale': _locale(),
      if (hw != null && hw.gpuName.isNotEmpty) 'gpu': hw.gpuName,
      if (hw != null && hw.vramMb > 0) 'vramMb': hw.vramMb,
    };
  }

  String _osVersion() {
    var v = Platform.operatingSystemVersion;
    final paren = v.indexOf('(');
    if (paren > 0) v = v.substring(0, paren);
    v = v.trim();
    if (Platform.isMacOS) {
      final m = RegExp(r'(\d+(?:\.\d+)*)').firstMatch(v);
      v = m != null ? 'macOS ${m.group(1)}' : 'macOS';
    }
    return v.length > 60 ? v.substring(0, 60) : v;
  }

  String _locale() {
    try {
      return WidgetsBinding.instance.platformDispatcher.locale.toLanguageTag();
    } catch (_) {
      return '';
    }
  }

  void dispose() => _auth.removeListener(_maybePing);
}
