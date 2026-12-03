// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'package:front_porch_ai/services/backporch/api/backporch_account_api.dart';
import 'package:front_porch_ai/services/backporch/api/backporch_api_types.dart';
import 'package:front_porch_ai/services/backporch/api/backporch_catalog_api.dart';
import 'package:front_porch_ai/services/backporch/api/backporch_transport.dart';

import 'backporch_user.dart';
import 'stoop_character.dart';
import 'stoop_card.dart';
import 'stoop_creator.dart';
import 'stoop_message.dart';

export 'package:front_porch_ai/services/backporch/api/backporch_api_types.dart';

class BackporchApi {
  BackporchApi({String? baseUrl}) : baseUrl = baseUrl ?? overrideBaseUrl ?? defaultBaseUrl;

  static const String defaultBaseUrl = String.fromEnvironment(
    'BACKPORCH_BASE_URL',
    defaultValue: 'https://api.frontporchai.app',
  );

  @visibleForTesting
  static String? overrideBaseUrl;

  final String baseUrl;

  late final _transport = BackporchTransport(baseUrl);
  late final _account = BackporchAccountApi(_transport);
  late final _catalog = BackporchCatalogApi(_transport);

  Future<AuthResult> refresh(String refreshToken) async {
    final json = await _transport.post('/auth/refresh', {'refreshToken': refreshToken});
    return parseAuthResult(json);
  }

  Future<({BackporchUser user, String policyVersion})> me(String accessToken) async {
    return parseMeResult(await _transport.get('/auth/me', accessToken));
  }

  Future<AuthResult> signup({
    required String email,
    required String password,
    required String displayName,
    required DateTime dateOfBirth,
    String? installId,
  }) => _account.signup(
    email: email,
    password: password,
    displayName: displayName,
    dateOfBirth: dateOfBirth,
    installId: installId,
  );

  Future<AuthResult> login({required String email, required String password, String? installId, String? totp}) =>
      _account.login(email: email, password: password, installId: installId, totp: totp);

  Future<({String secret, String otpauthUrl, String qrDataUrl})> twoFactorSetup(String accessToken) =>
      _account.twoFactorSetup(accessToken);

  Future<void> twoFactorEnable(String accessToken, String totp) => _account.twoFactorEnable(accessToken, totp);

  Future<void> twoFactorDisable(String accessToken, String totp) => _account.twoFactorDisable(accessToken, totp);

  Future<({BackporchUser user, String policyVersion})> acceptPolicy(String accessToken, String version) =>
      _account.acceptPolicy(accessToken, version);

  Future<({BackporchUser user, String policyVersion})> setDisplayName(String accessToken, String displayName) =>
      _account.setDisplayName(accessToken, displayName);

  Future<({BackporchUser user, String policyVersion})> setNsfwEnabled(String accessToken, bool enabled) =>
      _account.setNsfwEnabled(accessToken, enabled);

  Future<({BackporchUser user, String policyVersion})> updateProfile(
    String accessToken, {
    required String bio,
    required List<String> links,
  }) => _account.updateProfile(accessToken, bio: bio, links: links);

  Future<({BackporchUser user, String policyVersion})> uploadAvatar({
    required String accessToken,
    required Uint8List bytes,
    required String filename,
  }) => _account.uploadAvatar(accessToken: accessToken, bytes: bytes, filename: filename);

  Future<({BackporchUser user, String policyVersion})> deleteAvatar(String accessToken) =>
      _account.deleteAvatar(accessToken);

  Future<({BackporchUser user, String policyVersion})> changeEmail(
    String accessToken, {
    required String newEmail,
    String? password,
    String? totp,
  }) => _account.changeEmail(accessToken, newEmail: newEmail, password: password, totp: totp);

  Future<({BackporchUser user, String policyVersion})> cancelEmailChange(String accessToken) =>
      _account.cancelEmailChange(accessToken);

  Future<void> forgotPassword(String email) => _account.forgotPassword(email);

  Future<void> deleteCharacter(String accessToken, String id) => _account.deleteCharacter(accessToken, id);

  Future<void> deleteAccount(String accessToken) => _account.deleteAccount(accessToken);

  Future<void> sendAppPing({required String accessToken, required Map<String, dynamic> payload}) =>
      _account.sendAppPing(accessToken: accessToken, payload: payload);

  Future<void> resendVerification(String accessToken) => _account.resendVerification(accessToken);

  Future<void> logout(String? refreshToken) => _account.logout(refreshToken);

  Future<({String id, String status})> uploadCharacter({
    required String accessToken,
    required Map<String, dynamic> payload,
    required Uint8List avatarBytes,
    required String avatarFilename,
  }) => _catalog.uploadCharacter(
    accessToken: accessToken,
    payload: payload,
    avatarBytes: avatarBytes,
    avatarFilename: avatarFilename,
  );

  Future<({String id, int version, String status})> publishVersion({
    required String accessToken,
    required String characterId,
    required Map<String, dynamic> payload,
    required Uint8List avatarBytes,
    required String avatarFilename,
  }) => _catalog.publishVersion(
    accessToken: accessToken,
    characterId: characterId,
    payload: payload,
    avatarBytes: avatarBytes,
    avatarFilename: avatarFilename,
  );

  Future<List<StoopCharacter>> myCharacters(String accessToken) => _catalog.myCharacters(accessToken);

  Future<List<StoopCard>> myDownloads(String accessToken) => _catalog.myDownloads(accessToken);

  String assetUrl(String assetId, {bool thumb = false}) => _catalog.assetUrl(assetId, thumb: thumb);

  Future<StoopBrowsePage> browse({
    required String accessToken,
    String sort = 'newest',
    String type = 'all',
    String? q,
    bool pick = false,
    bool following = false,
    int page = 0,
    int take = 24,
  }) => _catalog.browse(
    accessToken: accessToken,
    sort: sort,
    type: type,
    q: q,
    pick: pick,
    following: following,
    page: page,
    take: take,
  );

  Future<StoopCardDetail> cardDetail(String accessToken, String id) => _catalog.cardDetail(accessToken, id);

  Future<({int score, int myVote})> vote(String accessToken, String id, int value) =>
      _catalog.vote(accessToken, id, value);

  Future<Map<String, dynamic>> download(String accessToken, String id) => _catalog.download(accessToken, id);

  Future<Uint8List> assetBytes(String accessToken, String assetId, {bool thumb = false}) =>
      _catalog.assetBytes(accessToken, assetId, thumb: thumb);

  Future<void> reportCharacter(
    String accessToken,
    String characterId, {
    required String category,
    String reason = '',
  }) => _catalog.reportCharacter(accessToken, characterId, category: category, reason: reason);

  Future<StoopCreator> creatorProfile(String accessToken, String id) => _catalog.creatorProfile(accessToken, id);

  Future<({bool following, int followers})> setFollow(String accessToken, String creatorId, bool follow) =>
      _catalog.setFollow(accessToken, creatorId, follow);

  Future<List<StoopFollowedCreator>> myFollowing(String accessToken) => _catalog.myFollowing(accessToken);

  Future<({bool commentsEnabled, bool commentsLocked})> patchCardComments(
    String accessToken,
    String cardId, {
    bool? commentsEnabled,
    bool? commentsLocked,
  }) =>
      _catalog.patchCardComments(accessToken, cardId, commentsEnabled: commentsEnabled, commentsLocked: commentsLocked);

  Future<List<StoopMessage>> myMessages(String accessToken) => _catalog.myMessages(accessToken);

  Future<int> unreadMessageCount(String accessToken) => _catalog.unreadMessageCount(accessToken);

  Future<void> markMessagesRead(String accessToken) => _catalog.markMessagesRead(accessToken);

  Future<StoopMessage> sendMessage(String accessToken, String body) => _catalog.sendMessage(accessToken, body);
}
