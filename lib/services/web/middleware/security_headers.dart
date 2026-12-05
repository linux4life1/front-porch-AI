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

import 'package:front_porch_ai/services/image/civitai_images.dart' show kCivitaiImageHost;
import 'package:front_porch_ai/services/web/web_server_deps.dart';

class SecurityHeaders {
  SecurityHeaders(this._deps);

  final WebServerDeps _deps;

  static const String contentSecurityPolicy =
      "default-src 'self'; "
      "script-src 'self' blob:; "
      "style-src 'self' 'unsafe-inline'; "
      "img-src 'self' data: blob: https://$kCivitaiImageHost; "
      "font-src 'self'; "
      "connect-src 'self'; "
      "worker-src 'self' blob:; "
      "media-src 'self' blob:; "
      "object-src 'none'; "
      "base-uri 'self'; "
      "form-action 'self'; "
      "frame-ancestors 'none'";

  shelf.Middleware get middleware => (shelf.Handler inner) {
    return (shelf.Request request) async {
      final response = await inner(request);
      final headers = <String, String>{
        'X-Content-Type-Options': 'nosniff',
        'X-Frame-Options': 'DENY',
        'Referrer-Policy': 'no-referrer',
        'Content-Security-Policy': contentSecurityPolicy,
      };
      if (_deps.isSecure(request)) {
        headers['Strict-Transport-Security'] = 'max-age=31536000; includeSubDomains';
      }
      return response.change(headers: headers);
    };
  };
}
