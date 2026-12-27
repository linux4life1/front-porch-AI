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

import 'dart:convert';

import 'package:http/http.dart' as http;

import 'package:front_porch_ai/services/reasoning_effort.dart';
import 'package:front_porch_ai/services/storage/settings/remote_api_key_vault.dart';

enum RemoteReachability { unknown, checking, reachable, unreachable }

const kSkipRemoteAutoPing = bool.fromEnvironment('FLUTTER_TEST');

String remoteBackendStatusLabel({required bool configured, required RemoteReachability reachability}) {
  if (!configured) {
    return reachability == RemoteReachability.reachable ? 'Connected — pick a model' : 'Not configured';
  }
  return switch (reachability) {
    RemoteReachability.unknown => 'Configured',
    RemoteReachability.checking => 'Checking…',
    RemoteReachability.reachable => 'Ready',
    RemoteReachability.unreachable => 'Configured but unreachable',
  };
}

const kAppAttributionTitle = 'Front Porch AI';
const kAppAttributionReferer = 'https://github.com/linux4life1/front-porch-AI';

Map<String, String> remoteAuthHeaders(String apiKey) => {if (apiKey.isNotEmpty) 'Authorization': 'Bearer $apiKey'};

Map<String, String> trustedRouterAttributionHeaders(String apiUrl) =>
    remoteApiUrlIsTrustedRouter(apiUrl) ? const {'HTTP-Referer': kAppAttributionReferer, 'X-Title': kAppAttributionTitle} : const {};

Map<String, String> remoteChatAttributionHeaders(String apiUrl) => remoteApiUrlIsOpenRouter(apiUrl) || remoteApiUrlIsTrustedRouter(apiUrl)
    ? const {'HTTP-Referer': kAppAttributionReferer, 'X-Title': kAppAttributionTitle}
    : const {};

Map<String, String> remoteRequestHeaders({required String apiUrl, required String apiKey}) => {
  ...remoteAuthHeaders(apiKey),
  ...trustedRouterAttributionHeaders(apiUrl),
};

class RemotePingResult {
  final bool ok;
  final String message;

  const RemotePingResult({required this.ok, required this.message});
}

Future<RemotePingResult> pingRemoteModels({
  required String apiUrl,
  required String apiKey,
  required http.Client client,
  Duration timeout = const Duration(seconds: 5),
}) async {
  if (apiUrl.isEmpty) {
    return const RemotePingResult(ok: false, message: 'API URL is empty.');
  }
  if (apiKey.isEmpty && !isLocalRemoteUrl(apiUrl)) {
    return const RemotePingResult(ok: false, message: 'API key is empty.');
  }

  try {
    final base = apiUrl.endsWith('/') ? apiUrl.substring(0, apiUrl.length - 1) : apiUrl;
    final uri = Uri.parse(remoteApiUrlIsTrustedRouter(apiUrl) ? '$base/key' : '$base/models');
    final response = await client
        .get(
          uri,
          headers: remoteRequestHeaders(apiUrl: apiUrl, apiKey: apiKey),
        )
        .timeout(timeout);

    if (response.statusCode == 200) {
      return const RemotePingResult(ok: true, message: 'Connection successful!');
    }
    var msg = 'HTTP ${response.statusCode}';
    try {
      final body = jsonDecode(response.body);
      if (body is Map) {
        final err = body['error'];
        if (err is Map && err['message'] != null) {
          msg = err['message'].toString();
        } else if (err is String && err.isNotEmpty) {
          msg = err;
        }
      }
    } catch (_) {
      /* no-op */
    }
    return RemotePingResult(ok: false, message: 'Connection failed: $msg');
  } catch (e) {
    return RemotePingResult(ok: false, message: 'Connection failed: $e');
  }
}

class RemoteApiHealth {
  RemoteReachability reachability = RemoteReachability.unknown;
  int _pingGen = 0;
  http.Client Function()? httpClientFactory;
  void Function()? onChanged;

  bool get isReachable => reachability == RemoteReachability.reachable;
  bool get isChecking => reachability == RemoteReachability.checking;

  http.Client _newClient() => httpClientFactory?.call() ?? http.Client();

  void reset() => _set(RemoteReachability.unknown);

  void markReachable() => _set(RemoteReachability.reachable);

  void _set(RemoteReachability next) {
    if (reachability == next) return;
    reachability = next;
    onChanged?.call();
  }

  Future<void> ping({required String apiUrl, required String apiKey}) async {
    if (apiUrl.isEmpty || (apiKey.isEmpty && !isLocalRemoteUrl(apiUrl))) {
      ++_pingGen;
      _set(RemoteReachability.unknown);
      return;
    }
    final gen = ++_pingGen;
    _set(RemoteReachability.checking);
    final client = _newClient();
    final owned = httpClientFactory == null;
    try {
      final result = await pingRemoteModels(apiUrl: apiUrl, apiKey: apiKey, client: client);
      if (gen != _pingGen) return;
      _set(result.ok ? RemoteReachability.reachable : RemoteReachability.unreachable);
    } finally {
      if (owned) client.close();
    }
  }

  Future<String> testConnection({required String liveUrl, required String liveKey, String? apiUrl, String? apiKey}) async {
    final url = apiUrl ?? liveUrl;
    final key = apiKey ?? liveKey;
    final client = _newClient();
    final owned = httpClientFactory == null;
    try {
      final result = await pingRemoteModels(apiUrl: url, apiKey: key, client: client);
      if (url == liveUrl && key == liveKey) {
        _set(result.ok ? RemoteReachability.reachable : RemoteReachability.unreachable);
      }
      return result.message;
    } finally {
      if (owned) client.close();
    }
  }
}
