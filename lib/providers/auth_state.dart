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

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show PaintingBinding;
import 'package:front_porch_ai/services/backporch/backporch.dart';

enum AuthStatus { unknown, loggedOut, loggedIn }

class AuthState extends ChangeNotifier {
  AuthState({BackporchApi? api, BackporchAuthStore? store})
    : _api = api ?? BackporchApi(),
      _store = store ?? BackporchAuthStore();

  final BackporchApi _api;
  final BackporchAuthStore _store;

  AuthStatus _status = AuthStatus.unknown;
  BackporchUser? _user;
  String? _accessToken;
  String? _refreshToken;
  String _policyVersion = '';

  bool _analyticsEnabled = true;

  Timer? _refreshTimer;

  AuthStatus get status => _status;
  BackporchUser? get user => _user;
  bool get isLoggedIn => _status == AuthStatus.loggedIn && _user != null;
  String? get accessToken => _accessToken;

  bool get analyticsEnabled => _analyticsEnabled;

  String get policyVersion => _policyVersion;

  bool get needsPolicyAcceptance =>
      isLoggedIn && _policyVersion.isNotEmpty && _user!.acceptedPolicyVersion != _policyVersion;

  Future<void> init() async {
    _analyticsEnabled = await _store.analyticsEnabled();
    final tokens = await _store.read();
    if (!tokens.hasRefresh) {
      _clearSession();
      return;
    }
    _accessToken = tokens.access;
    _refreshToken = tokens.refresh;

    if (_accessToken != null && _accessToken!.isNotEmpty) {
      try {
        final me = await _api.me(_accessToken!);
        _user = me.user;
        _policyVersion = me.policyVersion;
        _status = AuthStatus.loggedIn;
        _scheduleTokenRefresh();
        notifyListeners();
        return;
      } on BackporchApiException catch (e) {
        if (e.statusCode != 401) {
          _clearSession();
          return;
        }
      } catch (_) {
        _clearSession();
        return;
      }
    }

    try {
      await _applyAuth(await _api.refresh(_refreshToken!));
    } on BackporchApiException catch (e) {
      if (e.statusCode == 401) {
        await _store.clear();
      }
      _clearSession();
    } catch (_) {
      _clearSession();
    }
  }

  Future<void> signup({
    required String email,
    required String password,
    required String displayName,
    required DateTime dateOfBirth,
  }) async {
    await _applyAuth(
      await _api.signup(
        email: email.trim(),
        password: password,
        displayName: displayName.trim(),
        dateOfBirth: dateOfBirth,
        installId: await _store.installId(),
      ),
    );
  }

  Future<void> login({required String email, required String password, String? totp}) async {
    await _applyAuth(
      await _api.login(email: email.trim(), password: password, installId: await _store.installId(), totp: totp),
    );
  }

  Future<({String secret, String otpauthUrl, String qrDataUrl})> setupTwoFactor() {
    return _api.twoFactorSetup(_accessToken!);
  }

  Future<void> enableTwoFactor(String totp) async {
    if (_accessToken == null) return;
    await _api.twoFactorEnable(_accessToken!, totp);
    await _refreshUser();
  }

  Future<void> disableTwoFactor(String totp) async {
    if (_accessToken == null) return;
    await _api.twoFactorDisable(_accessToken!, totp);
    await _refreshUser();
  }

  Future<void> _refreshUser() async {
    if (_accessToken == null) return;
    final me = await _api.me(_accessToken!);
    _user = me.user;
    _policyVersion = me.policyVersion;
    notifyListeners();
  }

  Future<void> logout() async {
    await _api.logout(_refreshToken);
    await _store.clear();
    _clearSession();
    await _forgetStoopArt();
  }

  Future<void> _forgetStoopArt() async {
    await StoopAssetCache.forgetAll();
    PaintingBinding.instance.imageCache.clear();
  }

  Future<void> acceptPolicy() async {
    if (_accessToken == null) return;
    final me = await _api.acceptPolicy(_accessToken!, _policyVersion);
    _user = me.user;
    _policyVersion = me.policyVersion;
    notifyListeners();
  }

  Future<void> setDisplayName(String displayName) async {
    if (_accessToken == null) return;
    final me = await _api.setDisplayName(_accessToken!, displayName.trim());
    _user = me.user;
    _policyVersion = me.policyVersion;
    notifyListeners();
  }

  BackporchApiException get _noSession => const BackporchApiException(401, 'not_signed_in');

  Future<void> updateProfile({required String bio, required List<String> links}) async {
    if (_accessToken == null) throw _noSession;
    final me = await _api.updateProfile(_accessToken!, bio: bio, links: links);
    _user = me.user;
    _policyVersion = me.policyVersion;
    notifyListeners();
  }

  Future<void> uploadAvatar(Uint8List bytes, String filename) async {
    if (_accessToken == null) throw _noSession;
    final me = await _api.uploadAvatar(accessToken: _accessToken!, bytes: bytes, filename: filename);
    _user = me.user;
    _policyVersion = me.policyVersion;
    notifyListeners();
  }

  Future<void> removeAvatar() async {
    if (_accessToken == null) throw _noSession;
    final me = await _api.deleteAvatar(_accessToken!);
    _user = me.user;
    _policyVersion = me.policyVersion;
    notifyListeners();
  }

  Future<void> changeEmail({required String newEmail, String? password, String? totp}) async {
    if (_accessToken == null) throw _noSession;
    final me = await _api.changeEmail(_accessToken!, newEmail: newEmail.trim(), password: password, totp: totp);
    _user = me.user;
    _policyVersion = me.policyVersion;
    notifyListeners();
  }

  Future<void> cancelEmailChange() async {
    if (_accessToken == null) throw _noSession;
    final me = await _api.cancelEmailChange(_accessToken!);
    _user = me.user;
    _policyVersion = me.policyVersion;
    notifyListeners();
  }

  Future<void> setNsfwEnabled(bool enabled) async {
    if (_accessToken == null) return;
    final me = await _api.setNsfwEnabled(_accessToken!, enabled);
    _user = me.user;
    _policyVersion = me.policyVersion;
    notifyListeners();
  }

  Future<void> setAnalyticsEnabled(bool enabled) async {
    _analyticsEnabled = enabled;
    await _store.setAnalyticsEnabled(enabled);
    notifyListeners();
  }

  Future<void> deleteAccount() async {
    if (_accessToken != null) {
      await _api.deleteAccount(_accessToken!);
    }
    await _store.clear();
    _clearSession();
    await _forgetStoopArt();
  }

  Future<void> _applyAuth(AuthResult r) async {
    _user = r.user;
    _accessToken = r.accessToken;
    _refreshToken = r.refreshToken;
    _policyVersion = r.policyVersion;
    _status = AuthStatus.loggedIn;
    await _store.save(accessToken: r.accessToken, refreshToken: r.refreshToken);
    _scheduleTokenRefresh();
    notifyListeners();
  }

  void _scheduleTokenRefresh() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(const Duration(minutes: 12), (_) => _refreshAccessToken());
  }

  Future<void> _refreshAccessToken() async {
    if (_refreshToken == null) return;
    try {
      final r = await _api.refresh(_refreshToken!);
      _user = r.user;
      _accessToken = r.accessToken;
      _refreshToken = r.refreshToken;
      _policyVersion = r.policyVersion;
      await _store.save(accessToken: r.accessToken, refreshToken: r.refreshToken);
      notifyListeners();
    } catch (_) { /* no-op */ }
  }

  void _clearSession() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
    _user = null;
    _accessToken = null;
    _refreshToken = null;
    _policyVersion = '';
    _status = AuthStatus.loggedOut;
    notifyListeners();
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }
}
