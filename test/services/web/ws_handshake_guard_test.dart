// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Web-server guard test: a client that hangs up during or right after the
// WebSocket handshake must not become an uncaught error in someone else's Zone.
//
// Two escapes are pinned here, both introduced by the Flutter 3.50.3 bump on
// PR #831 (the same web-e2e job passed on 3.47.7), and each one was missed by
// a shorter test the first time round:
//
//   1. `shelf_web_socket` upgrades inside `request.hijack`'s callback and
//      dart:io reads `socket.remoteAddress` there; a peer that already went
//      away throws ENOTCONN, and the queued 101 write follows with EPIPE.
//   2. shelf signals a hijack by throwing HijackException for shelf_io to
//      catch; across the await in the app's middleware chain it surfaces as an
//      uncaught error instead.
//
// Both report to the Zone that was current when the server started listening,
// which under `flutter test` is the running suite's. That is why the guard is
// applied around `shelf_io.serve` and not as request middleware: the first
// fix forked a Zone per request, killed escape 2's forwarding, and still let a
// socket write failure reach the suite. The ping test below is the one that
// reproduces that, so it is the real regression cover.
//
// Nothing here waits on a guessed delay: assertions poll until they hold or
// fail with what they saw.

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/web/middleware/ws_handshake_guard.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

const String _wsKey = 'dGhlIHNhbXBsZSBub25jZQ==';

/// Lines the guard logged, captured by overriding [debugPrint].
final List<String> _logs = <String>[];

int get _dropped =>
    _logs.where((l) => l.contains('hung up mid-upgrade')).length;

/// A server whose hijack callback fails on purpose, chosen by path. The throw
/// sits inside `request.hijack`, which is where `shelf_web_socket` does its
/// upgrade — the only honest place to reproduce this.
shelf.Handler _failingHandler() {
  return (shelf.Request request) {
    switch (request.url.path) {
      case 'plain':
        return Future.value(shelf.Response.ok('not an upgrade'));
      case 'enotconn':
      case 'epipe':
      case 'eperm':
      case 'bug':
        request.hijack((channel) {
          throw switch (request.url.path) {
            'enotconn' => const OSError(
              'Transport endpoint is not connected',
              107,
            ),
            'epipe' => const OSError('Broken pipe', 32),
            // A socket error that is NOT a hung-up peer: the guard must let
            // this through, or it has become a mute.
            'eperm' => const OSError('Permission denied', 13),
            _ => StateError('a real bug in a route'),
          };
        });
      default:
        return Future.value(shelf.Response.notFound('no such path'));
    }
  };
}

class _Recorded {
  final List<Object> errors = <Object>[];

  late final Zone zone = Zone.current.fork(
    specification: ZoneSpecification(
      handleUncaughtError: (self, parent, zone, error, stack) {
        errors.add(error);
      },
    ),
  );
}

/// Serves [handler] in the recording Zone, with the guard optionally wrapping
/// it the way `WebServerHost` does. Errors the guard does not own land in
/// [recorded], because the guard hands them straight back.
Future<(_Recorded, HttpServer)> _serve(
  shelf.Handler handler, {
  bool guarded = true,
}) async {
  final recorded = _Recorded();
  final zone = guarded
      ? const WsHandshakeGuard().wrap(recorded.zone)
      : recorded.zone;
  final server = await zone.run(
    () => shelf_io.serve(handler, InternetAddress.loopbackIPv4, 0),
  );
  return (recorded, server);
}

Future<void> _until(
  bool Function() cond,
  String what, {
  Duration? timeout,
}) async {
  final deadline = DateTime.now().add(timeout ?? const Duration(seconds: 5));
  while (DateTime.now().isBefore(deadline)) {
    if (cond()) return;
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  fail(
    'timed out waiting for: $what '
    '(escaped: ${<Object>[]} )',
  );
}

/// Sends one real upgrade request and hangs up without reading the response.
Future<void> _upgradeThenHangUp(HttpServer server, String path) async {
  final socket = await Socket.connect(
    InternetAddress.loopbackIPv4,
    server.port,
    timeout: const Duration(seconds: 5),
  );
  socket.write(
    'GET /$path HTTP/1.1\r\n'
    'Host: 127.0.0.1:${server.port}\r\n'
    'Upgrade: websocket\r\n'
    'Connection: Upgrade\r\n'
    'Sec-WebSocket-Key: $_wsKey\r\n'
    'Sec-WebSocket-Version: 13\r\n'
    'Origin: http://127.0.0.1\r\n'
    '\r\n',
  );
  await socket.flush();
  socket.destroy();
  await socket.close();
}

Future<int> _getStatus(HttpServer server, String path) async {
  final socket = await Socket.connect(
    InternetAddress.loopbackIPv4,
    server.port,
    timeout: const Duration(seconds: 5),
  );
  socket.write(
    'GET $path HTTP/1.1\r\n'
    'Host: 127.0.0.1:${server.port}\r\n'
    'Connection: close\r\n'
    '\r\n',
  );
  await socket.flush();
  final chunk = await socket.first.timeout(
    const Duration(seconds: 5),
    onTimeout: () => Uint8List(0),
  );
  socket.destroy();
  final line = String.fromCharCodes(chunk).split('\r\n').first;
  return int.tryParse(line.split(' ').elementAtOrNull(1) ?? '') ?? -1;
}

/// An echo endpoint that pings often enough that a dead peer is noticed while
/// the test is still running, which is what forces the write failure dart:io
/// reports to the serve-time Zone.
shelf.Handler _echo({Duration ping = const Duration(milliseconds: 120)}) =>
    webSocketHandler((WebSocketChannel channel, String? _) {
      channel.stream.listen(channel.sink.add, onDone: channel.sink.close);
    }, pingInterval: ping);

void main() {
  group('WsHandshakeGuard', () {
    final previousDebugPrint = debugPrint;
    setUp(() => _logs.clear());
    setUpAll(() {
      debugPrint = (String? message, {int? wrapWidth}) =>
          _logs.add(message ?? '');
    });
    tearDownAll(() => debugPrint = previousDebugPrint);

    test('unguarded, a hijack ENOTCONN escapes into the serve Zone', () async {
      final (recorded, server) = await _serve(
        _failingHandler(),
        guarded: false,
      );
      try {
        await _upgradeThenHangUp(server, 'enotconn');
        await _until(() => recorded.errors.isNotEmpty, 'escape');
      } finally {
        await server.close(force: true);
      }
      // The bug stated as a fact about shelf_io rather than an assumption:
      // an uncaught error from a hijack callback lands in the Zone that
      // called serve — under `flutter test`, the running suite.
      expect(recorded.errors, hasLength(1));
      expect(recorded.errors.single, isA<OSError>());
      expect(_dropped, 0, reason: 'no guard installed, so nothing dropped it');
    });

    test('guarded, ENOTCONN and EPIPE drop and nothing escapes', () async {
      final (recorded, server) = await _serve(_failingHandler());
      try {
        await _upgradeThenHangUp(server, 'enotconn');
        await _until(() => _dropped == 1, 'first drop');
        await _upgradeThenHangUp(server, 'epipe');
        await _until(() => _dropped == 2, 'second drop');
      } finally {
        await server.close(force: true);
      }
      expect(
        recorded.errors,
        isEmpty,
        reason:
            'a client that hung up is not the server failing: '
            '${recorded.errors}',
      );
      // Both drops logged, so the guard was genuinely what stopped them.
      expect(_dropped, 2, reason: 'logs: $_logs');
    });

    test(
      'guarded, every other error still escapes from that callback',
      () async {
        final (recorded, server) = await _serve(_failingHandler());
        try {
          await _upgradeThenHangUp(server, 'eperm');
          await _until(
            () => recorded.errors.any((e) => e is OSError && e.errorCode == 13),
            'unrelated OSError to escape',
          );
          await _upgradeThenHangUp(server, 'bug');
          await _until(
            () => recorded.errors.any((e) => e is StateError),
            'StateError to escape',
          );
        } finally {
          await server.close(force: true);
        }
        expect(
          recorded.errors,
          containsAllInOrder(<Object>[isA<OSError>(), isA<StateError>()]),
          reason: 'the guard drops hung-up clients, not genuine bugs',
        );
        expect(_dropped, 0);
      },
    );

    test(
      'the hijack still reaches shelf_io across an async middleware hop',
      () async {
        shelf.Handler hop(shelf.Handler inner) =>
            (shelf.Request request) async => inner(request);
        final (recorded, server) = await _serve(hop(_echo()));
        final ws = await WebSocket.connect(
          'ws://127.0.0.1:${server.port}/stream',
        );
        try {
          ws.add('token: hello');
          final reply = await ws.first.timeout(const Duration(seconds: 5));
          expect(reply, 'token: hello');
        } finally {
          await ws.close();
          await server.close(force: true);
        }
        expect(
          recorded.errors,
          isEmpty,
          reason:
              'shelf control flow must not be forwarded as a crash: '
              '${recorded.errors}',
        );
      },
    );

    test(
      'a dead peer noticed by a ping is absorbed, unguarded it is not',
      () async {
        // Unguarded first: this is the exact failure the per-request fork let
        // through, so it must reproduce before the guarded half can mean
        // anything.
        final (bare, bareServer) = await _serve(_echo(), guarded: false);
        var bareEscaped = false;
        for (var attempt = 0; attempt < 15 && !bareEscaped; attempt++) {
          await _upgradeThenHangUp(bareServer, 'stream');
          await Future<void>.delayed(const Duration(milliseconds: 200));
          bareEscaped = bare.errors.isNotEmpty;
        }
        await bareServer.close(force: true);
        expect(
          bareEscaped,
          isTrue,
          reason:
              'the repro must actually reach a write failure on a dead '
              'socket, or the guarded half below proves nothing',
        );

        final (recorded, server) = await _serve(_echo());
        for (var attempt = 0; attempt < 15 && _dropped == 0; attempt++) {
          await _upgradeThenHangUp(server, 'stream');
          await Future<void>.delayed(const Duration(milliseconds: 200));
        }
        await server.close(force: true);
        expect(
          _dropped,
          greaterThan(0),
          reason:
              'guarded: the dead-socket failure should have been logged '
              'as a hung-up client; escaped ${recorded.errors} logs $_logs',
        );
        expect(
          recorded.errors,
          isEmpty,
          reason: 'nothing may reach the caller Zone: ${recorded.errors}',
        );
      },
    );

    test('ordinary requests answer normally', () async {
      final (recorded, server) = await _serve(_failingHandler());
      try {
        expect(await _getStatus(server, '/plain'), 200);
        expect(await _getStatus(server, '/absent'), 404);
      } finally {
        await server.close(force: true);
      }
      expect(recorded.errors, isEmpty);
      expect(_dropped, 0);
    });
  });
}
