// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

const int kCivitaiModelsScope = 5;

String civitaiCredentialKey(String accountId) {
  final id = accountId.trim();
  if (id.isEmpty || id.contains('/') || id.contains(r'\')) {
    throw ArgumentError('account id');
  }
  return 'civitai_credential_$id';
}

String civitaiRedCredentialKey(String accountId) {
  return '${civitaiCredentialKey(accountId)}_red';
}

const _kUnreserved = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';

String pkceVerifier([Random? random]) {
  final rng = random ?? Random.secure();
  return String.fromCharCodes(List.generate(64, (_) => _kUnreserved.codeUnitAt(rng.nextInt(_kUnreserved.length))));
}

String pkceChallenge(String verifier) {
  final digest = sha256.convert(utf8.encode(verifier)).bytes;
  return base64Url.encode(digest).replaceAll('=', '');
}

String civitaiAuthorizeUrl({
  required String clientId,
  required String redirectUri,
  required String state,
  required String codeChallenge,
  String authorizeBase = 'https://auth.civitai.com/api/auth/oauth/authorize',
}) {
  return Uri.parse(authorizeBase)
      .replace(
        queryParameters: {
          'client_id': clientId,
          'redirect_uri': redirectUri,
          'response_type': 'code',
          'scope': '$kCivitaiModelsScope',
          'state': state,
          'code_challenge': codeChallenge,
          'code_challenge_method': 'S256',
        },
      )
      .toString();
}
