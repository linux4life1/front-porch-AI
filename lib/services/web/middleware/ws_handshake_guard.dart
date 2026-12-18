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
/// `OSError.errorCode` is the platform errno, so both spellings are listed:
/// `ENOTCONN` is 107 on Linux and 57 on Apple platforms, `ECONNRESET` is 104
/// and 54. 32 is `EPIPE` everywhere. 22 (`EINVAL`) is included because
/// `getpeername` on a socket the peer has just reset reports it on Apple
/// platforms, paired with the reset — the guard's test sees one per aborted
/// connection. Residual risk: a genuine `EINVAL`/`ECONNRESET` that is not a
/// hung-up peer would be dropped here rather than reported, which in a server's
/// own socket handling means a peer that went away; anything that is not a
/// socket error still reports.
const Set<int> _vanishedClientErrnos = <int>{107, 57, 104, 54, 32, 22};

bool _isVanishedClient(Object error) => switch (error) {
  // A SocketException is by definition the transport reporting a peer or
  // endpoint that is no longer there: refused, reset, closed, or a write into
  // any of those. App-level faults surface as other types.
  SocketException _ => true,
  final OSError e => _vanishedClientErrnos.contains(e.errorCode),
  _ => false,
};

/// Absorbs WebSocket errors raised by a client that hung up mid-handshake.
///
/// Two distinct escapes, both found on PR #831's `web-e2e` job after the
/// Flutter 3.50.3 bump (the same job passed on 3.47.7):
///
/// 1. `shelf_web_socket` upgrades inside `request.hijack`'s callback
///    (`web_socket_handler.dart:94`), and dart:io reads `socket.remoteAddress`
///    there. A peer that already went away makes that throw `ENOTCONN`, and
///    the queued `101 Switching Protocols` write follows with `EPIPE`.
/// 2. shelf signals a hijack by throwing `HijackException` for the `shelf_io`
///    adapter to catch; across an `await` in the middleware chain it can
///    surface as an uncaught error instead.
///
/// Neither is catchable at a call site: both happen after the handler
/// returned. They report to the Zone that was current when the server started
/// listening, which under `flutter test` is the running suite's Zone — so a
/// browser closing a tab failed the suite with an error the app had already
/// outlived, while `phone-webkit` passed because it churns fewer sockets.
///
/// [wrap] therefore belongs around `shelf_io.serve`, NOT around one request:
/// dart:io binds the Futures that carry socket write failures to the Zone
/// current at listen time, and a per-request fork cannot see them.
///
/// A vanished client is not a server fault, and the socket is dead, so there
/// is nothing to answer. Every other error is handed straight back to the
/// parent Zone, which keeps real regressions audible in exactly the way that
/// made this one get found: an uncaught error still fails an E2E suite.
class WsHandshakeGuard {
  const WsHandshakeGuard();

  Zone wrap(Zone parent) => parent.fork(
    specification: ZoneSpecification(
      handleUncaughtError: (self, zoneParent, zone, error, stack) {
        if (error is shelf.HijackException) return;
        if (_isVanishedClient(error)) {
          debugPrint(
            '[WebServer] WebSocket handshake dropped a client '
            'that hung up mid-upgrade: $error',
          );
          return;
        }
        zoneParent.handleUncaughtError(zone, error, stack);
      },
    ),
  );
}
