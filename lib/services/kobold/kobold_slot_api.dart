// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// KoboldCpp's four calls for saving and loading the cache it holds: what the
// slot keeper asks of the engine, and nothing else.

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'package:front_porch_ai/services/kobold_admin_swap.dart';

class KoboldSlotCheck {
  const KoboldSlotCheck({required this.ok, this.slotTokens = const [], this.liveTokens = 0});

  final bool ok;

  final List<int> slotTokens;

  final int liveTokens;
}

class KoboldSlotLoad {
  const KoboldSlotLoad({required this.ok, this.tokens = 0});

  final bool ok;

  final int tokens;
}

class KoboldSlotSave {
  const KoboldSlotSave({required this.ok, this.bytes = 0, this.tokens = 0});

  final bool ok;
  final int bytes;
  final int tokens;
}

class KoboldSlotException implements Exception {
  const KoboldSlotException(this.message, {this.busy = false, this.timedOut = false});

  final String message;
  final bool busy;

  final bool timedOut;

  @override
  String toString() => message;
}

abstract class KoboldSlotApi {
  Future<KoboldSlotCheck> check();
  Future<KoboldSlotLoad> load(int slot);
  Future<KoboldSlotSave> save(int slot);

  Future<bool> clear();
}

class KoboldHttpSlotApi implements KoboldSlotApi {
  KoboldHttpSlotApi(this._baseUrl, {Duration timeout = kKoboldAdminHttpTimeout, http.Client Function()? client})
    : _timeout = timeout,
      _client = client ?? http.Client.new;

  final String Function() _baseUrl;
  final Duration _timeout;
  final http.Client Function() _client;

  @override
  Future<KoboldSlotCheck> check() async {
    final body = await _post('check_state', const {'slot': 0});
    final old = body['old_states'];
    return KoboldSlotCheck(
      ok: koboldAdminSuccessFlag(body['success']),
      slotTokens: [
        if (old is List)
          for (final s in old) s is Map ? _int(s['tokens']) : 0,
      ],
      liveTokens: _int(body['new_tokens']),
    );
  }

  @override
  Future<KoboldSlotLoad> load(int slot) async {
    final body = await _post('load_state', {'slot': slot});
    return KoboldSlotLoad(ok: koboldAdminSuccessFlag(body['success']), tokens: _int(body['new_tokens']));
  }

  @override
  Future<KoboldSlotSave> save(int slot) async {
    final body = await _post('save_state', {'slot': slot});
    return KoboldSlotSave(
      ok: koboldAdminSuccessFlag(body['success']),
      bytes: _int(body['new_state_size']),
      tokens: _int(body['new_tokens']),
    );
  }

  @override
  Future<bool> clear() async =>
      koboldAdminSuccessFlag((await _post('clear_state', const <String, Object>{}))['success']);

  static int _int(Object? v) => v is num ? v.toInt() : 0;

  Future<Map<dynamic, dynamic>> _post(String call, Map<String, Object> body) async {
    final client = _client();
    try {
      final response = await client
          .post(
            Uri.parse('${_baseUrl()}/api/admin/$call'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(_timeout);
      if (response.statusCode == 429 || response.statusCode == 503) {
        throw KoboldSlotException('KoboldCpp was busy (HTTP ${response.statusCode}).', busy: true);
      }
      if (response.statusCode != 200) {
        throw KoboldSlotException('KoboldCpp answered HTTP ${response.statusCode} to $call.');
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) {
        throw KoboldSlotException('KoboldCpp gave no usable answer to $call.');
      }
      return decoded;
    } on KoboldSlotException {
      rethrow;
    } on TimeoutException {
      throw KoboldSlotException('KoboldCpp did not answer $call in time.', timedOut: true);
    } on FormatException catch (e) {
      throw KoboldSlotException('KoboldCpp gave a broken answer to $call: $e');
    } on Object catch (e) {
      throw KoboldSlotException('KoboldCpp could not be asked $call: $e');
    } finally {
      client.close();
    }
  }
}
