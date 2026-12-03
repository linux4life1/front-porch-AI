// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'civitai_oauth.dart';

typedef CivitaiKeyRead = Future<String?> Function(String key);
typedef CivitaiKeyWrite = Future<void> Function(String key, String value);
typedef CivitaiKeyDelete = Future<void> Function(String key);

const String kCivitaiKeyUnreadable =
    "Couldn't read your saved CivitAI key. Searching without a key still "
    'works; downloads and adult results need it.';

class CivitaiKeyStoreException implements Exception {
  const CivitaiKeyStoreException(this.message);

  final String message;

  @override
  String toString() => 'CivitaiKeyStoreException: $message';
}

class CivitaiCredentialStore {
  final CivitaiKeyRead readKey;
  final CivitaiKeyWrite writeKey;
  final CivitaiKeyDelete deleteKey;

  CivitaiCredentialStore({required this.readKey, required this.writeKey, required this.deleteKey});

  factory CivitaiCredentialStore.secure([
    FlutterSecureStorage storage = const FlutterSecureStorage(
      mOptions: MacOsOptions(usesDataProtectionKeychain: false),
    ),
  ]) {
    return CivitaiCredentialStore(
      readKey: (key) => storage.read(key: key),
      writeKey: (key, value) => storage.write(key: key, value: value),
      deleteKey: (key) => storage.delete(key: key),
    );
  }

  @visibleForTesting
  static CivitaiCredentialStore? debugStore;

  static Future<CivitaiCredentialStore> open() async {
    return debugStore ?? CivitaiCredentialStore.secure();
  }

  Future<T> _guard<T>(String action, Future<T> Function() run) async {
    try {
      return await run();
    } on ArgumentError {
      rethrow;
    } catch (e) {
      debugPrint('civitai key store $action failed: ${e.runtimeType}');
      throw CivitaiKeyStoreException(action == 'read' ? kCivitaiKeyUnreadable : 'Could not save the CivitAI key.');
    }
  }

  Future<void> save(String accountId, String token) {
    final trimmed = token.trim();
    if (trimmed.isEmpty) throw ArgumentError('token');
    final key = civitaiCredentialKey(accountId);
    return _guard('write', () => writeKey(key, trimmed));
  }

  Future<String?> read(String accountId) {
    final key = civitaiCredentialKey(accountId);
    return _guard('read', () async {
      final value = await readKey(key);
      if (value == null || value.trim().isEmpty) return null;
      return value;
    });
  }

  Future<void> signOut(String accountId) {
    final key = civitaiCredentialKey(accountId);
    return _guard('write', () async {
      await deleteKey(key);
      await deleteKey(civitaiRedCredentialKey(accountId));
    });
  }
}
