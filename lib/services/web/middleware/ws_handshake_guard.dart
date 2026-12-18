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
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:shelf/shelf.dart' as shelf;

/// `getpeername()`/`write` failures that mean the peer already hung up.
///
/// `OSError.errorCode` is the platform errno, so both spellings of `ENOTCONN`
/// are listed: 107 on Linux, 57 on Apple platforms. 32 is `EPIPE` everywhere.
const Set<int> _vanishedClientErrnos = <int>{107, 57, 32};

bool _isVanishedClient(Object error) => switch (error) {
  final OSError e => _vanishedClientErrnos.contains(e.errorCode),
  final SocketException e => _vanishedClientErrnos.contains(
    e.osError?.errorCode,
  ),
  _ => false,
};

/// Drops WebSocket-handshake errors raised by a client that hung up mid-upgrade.
///
/// `shelf_web_socket` performs the upgrade inside `request.hijack`'s callback,
/// and `dart:io` reads `socket.remoteAddress` there
/// (`WebSocket.fromUpgradedSocket` → `_WebSocketImpl._fromSocket`). If the
/// client is gone, that read throws `OSError: Transport endpoint is not
/// connected`, and the queued write of the `101 Switching Protocols` response
/// follows with `SocketException: Write failed (Broken pipe)`.
///
/// Neither is catchable at our call site: the hijack callback runs after the
/// handler returned, inside whichever Zone was current when the callback was
/// created — today the Zone active at `shelf_io.serve`. Under `flutter test`
/// that is the running test's Zone, so a browser closing a tab failed the
/// suite with an error the app had already outlived (PR #831 `web-e2e`
/// desktop-chromium, which passed on Flutter 3.47.7 and fails on 3.50.3).
///
/// Forking a Zone for the upgrade request makes the hijack closure capture
/// THIS Zone, so the two errnos above land here. A vanished client is not a
/// server fault, and the socket is already dead, so there is nothing to answer.
/// Every other error is handed to the Zone we were called from, which keeps
/// real regressions audible in exactly the way that made this one get found:
/// an uncaught error still fails an E2E suite.
///
/// Only `Upgrade: websocket` requests take the forked path — the same gate
/// `GzipMiddleware` uses — so ordinary API calls keep the ambient Zone and pay
/// nothing.
class WsHandshakeGuard {
  const WsHandshakeGuard();

  shelf.Middleware get middleware => (shelf.Handler inner) {
    return (shelf.Request request) {
      if (request.headers[HttpHeaders.upgradeHeader]?.toLowerCase() !=
          'websocket') {
        return inner(request);
      }

      final outerZone = Zone.current;
      // Zone.fork + run, deliberately NOT runZonedGuarded: a guarded Zone
      // turns the body's own throw into a zone error, and shelf signals a
      // hijack by throwing HijackException for shelf_io to catch. Routing
      // that here loses the handshake.
      final guarded = outerZone.fork(
        specification: ZoneSpecification(
          handleUncaughtError: (self, parent, zone, error, stack) {
            // `shelf` signals a hijack by throwing HijackException for the
            // shelf_io adapter to catch. Across an await in the middleware
            // chain it can surface here instead, and forwarding it would
            // report shelf's own control flow as a crash. The request is
            // hijacked at this point, so there is no response to write.
            if (error is shelf.HijackException) return;
            if (_isVanishedClient(error)) {
              debugPrint(
                '[WebServer] WebSocket handshake dropped a client '
                'that hung up mid-upgrade: $error',
              );
              return;
            }
            outerZone.handleUncaughtError(error, stack);
          },
        ),
      );
      return guarded.run(() => inner(request));
    };
  };
}
