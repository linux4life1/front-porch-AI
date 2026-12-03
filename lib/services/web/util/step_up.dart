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

import 'package:shelf/shelf.dart' as shelf;

import 'package:front_porch_ai/services/web/auth/auth_service.dart';
import 'package:front_porch_ai/services/web/util/client_ip.dart';
import 'package:front_porch_ai/services/web/util/json_response.dart';

bool _credentialWriteNeedsStepUp(
  Map<String, dynamic> body, {
  required String currentUrl,
  required String urlKey,
  required String keyKey,
}) {
  if (body.containsKey(urlKey) && body[urlKey].toString() != currentUrl) {
    return true;
  }
  final apiKey = body[keyKey]?.toString();
  return apiKey != null && apiKey.isNotEmpty;
}

bool remoteCredentialWriteNeedsStepUp(Map<String, dynamic> body, {required String currentRemoteApiUrl}) {
  return _credentialWriteNeedsStepUp(body, currentUrl: currentRemoteApiUrl, urlKey: 'remoteApiUrl', keyKey: 'apiKey');
}

bool workerCredentialWriteNeedsStepUp(Map<String, dynamic> body, {required String currentWorkerRemoteApiUrl}) {
  return _credentialWriteNeedsStepUp(
    body,
    currentUrl: currentWorkerRemoteApiUrl,
    urlKey: 'workerRemoteApiUrl',
    keyKey: 'workerApiKey',
  );
}

bool workerPathWriteNeedsStepUp(
  Map<String, dynamic> body, {
  required String currentWorkerModelPath,
  required String currentWorkerKcppsPath,
}) {
  if (body.containsKey('workerKoboldModelPath') &&
      (body['workerKoboldModelPath']?.toString() ?? '') != currentWorkerModelPath) {
    return true;
  }
  if (body.containsKey('workerKoboldKcppsPath') &&
      (body['workerKoboldKcppsPath']?.toString() ?? '') != currentWorkerKcppsPath) {
    return true;
  }
  return false;
}

bool hfTokenWriteNeedsStepUp(Map<String, dynamic> body) {
  final token = body['hfToken']?.toString();
  return token != null && token.trim().isNotEmpty;
}

bool searchApiKeyWriteNeedsStepUp(Map<String, dynamic> body) {
  final realism = body['realism'];
  if (realism is! Map) return false;
  final key = realism['searchApiKey']?.toString();
  return key != null && key.isNotEmpty;
}

bool imageConfigWriteNeedsStepUp(
  Map<String, dynamic> body, {
  required String currentRemoteApiUrl,
  required String currentLocalUrl,
  required String currentComfyUrl,
  required String currentDrawThingsHost,
  int? currentDrawThingsPort,
}) {
  if (remoteCredentialWriteNeedsStepUp(body, currentRemoteApiUrl: currentRemoteApiUrl)) {
    return true;
  }
  if (body['localUrl'] is String && body['localUrl'].toString() != currentLocalUrl) {
    return true;
  }
  if (body['comfyUrl'] is String && body['comfyUrl'].toString() != currentComfyUrl) {
    return true;
  }
  if (body['drawThingsHost'] is String && body['drawThingsHost'].toString() != currentDrawThingsHost) {
    return true;
  }
  if (body['drawThingsPort'] is int && body['drawThingsPort'] != currentDrawThingsPort) {
    return true;
  }
  return false;
}

bool remoteCredentialPreviewNeedsStepUp(
  Map<String, dynamic> body, {
  required String currentRemoteApiUrl,
  required String currentRemoteApiKey,
}) {
  final previewUrl = body['apiUrl']?.toString();
  if (previewUrl != null && previewUrl.trim().isNotEmpty && previewUrl.trim() != currentRemoteApiUrl.trim()) {
    return true;
  }
  final previewKey = body['apiKey']?.toString();
  if (previewKey != null && previewKey.isNotEmpty) {
    return previewKey != currentRemoteApiKey;
  }
  return false;
}

Future<shelf.Response?> denyUnlessSteppedUp({
  required AuthService auth,
  required Map<String, dynamic> body,
  required shelf.Request request,
}) async {
  final status = await auth.verifyStepUp(
    currentPassword: body['currentPassword']?.toString() ?? '',
    totpCode: body['totpCode']?.toString(),
    ip: requestClientIp(request),
  );
  if (status == CredentialChangeStatus.success) return null;
  return stepUpError(status);
}

shelf.Response stepUpError(CredentialChangeStatus status) {
  switch (status) {
    case CredentialChangeStatus.invalidCurrentPassword:
      return JsonResponse.unauthorized('Current password is incorrect');
    case CredentialChangeStatus.totpRequired:
      return JsonResponse.error(401, 'Two-factor code required', extra: const {'totpRequired': true});
    case CredentialChangeStatus.lockedOut:
      return JsonResponse.tooManyRequests('Too many attempts, try again later');
    case CredentialChangeStatus.notSetUp:
      return JsonResponse.error(409, 'Account not configured');
    case CredentialChangeStatus.alreadyEnabled:
    case CredentialChangeStatus.invalidInput:
    case CredentialChangeStatus.success:
      return JsonResponse.unauthorized('Re-authentication required');
  }
}
