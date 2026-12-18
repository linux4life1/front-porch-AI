// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Web-server guard test: a client that hangs up during the WebSocket
// handshake must not become an uncaught error in someone else's Zone.
//
// `shelf_web_socket` upgrades inside `request.hijack`'s callback (its
// web_socket_handler.dart:94), and dart:io reads `socket.remoteAddress` there.
// When the peer already went away that throws ENOTCONN, and the queued 101
// write follows with EPIPE. The callback runs after our handler returned, so
// the error lands in whichever Zone was current at `shelf_io.serve` — under
// `flutter test`, the running suite's.
//
// PR #831's web-e2e desktop-chromium job failed exactly this way, twice, on
// Flutter 3.50.3; the same job passed on 3.47.7. No PWA assertion failed.
//
// Everything is driven through a real HttpServer, because whether shelf_io
// runs a hijack callback in the Zone the handler ran in is shelf's behavior
// and this repo may not assume it. The first two tests pin that fact in both
// directions: unguarded the error escapes, guarded it does not. Nothing here
// waits on a fixed delay — each assertion polls until it holds or times out,
// so none of them can pass by being early or fail by being slow.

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

/// A server whose hijack callback fails on purpose, chosen by path.
///
/// The throw happens inside `request.hijack`, which is where
/// `shelf_web_socket` does its upgrade — the only place this is honest to
/// reproduce.
shelf.Handler _failingHandler() {
  return (shelf.Request request) {
    switch (request.url.path) {
      case 'plain':
        return Future.value(shelf.Response.ok('not an upgrade'));
      case 'enotconn':
      case 'epipe':
      case 'einval':
      case 'bug':
        request.hijack((channel) {
          throw switch (request.url.path) {
            'enotconn' => const OSError(
              'Transport endpoint is not connected',
              107,
            ),
            'epipe' => const OSError('Broken pipe', 32),
            'einval' => const OSError('Invalid argument', 22),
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

/// Serves [handler] inside a Zone that records what would have crashed the
/// isolate, so a test can see exactly which errors escaped.
Future<(_Recorded, HttpServer)> _serveInRecordingZone(
  shelf.Handler handler,
) async {
  final recorded = _Recorded();
  final server = await recorded.zone.run(
    () => shelf_io.serve(handler, InternetAddress.loopbackIPv4, 0),
  );
  return (recorded, server);
}

/// Polls [cond] until it holds, failing the test after [timeout] instead of
/// sleeping a guessed duration.
Future<void> _until(
  bool Function() cond,
  String what, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    if (cond()) return;
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  fail('timed out after ${timeout.inMilliseconds}ms waiting for: $what');
}

/// Sends one real upgrade request over a socket.
Future<void> _upgrade(HttpServer server, String path) async {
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

/// Status code of a plain GET. Raw socket on purpose: `flutter_test` swaps
/// `HttpClient` for a mock that answers every request without touching the
/// network, which would make a real server round-trip untestable here.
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

void main() {
  const guard = WsHandshakeGuard();
  final previousDebugPrint = debugPrint;

  setUp(() => _logs.clear());
  setUpAll(() {
    debugPrint = (String? message, {int? wrapWidth}) =>
        _logs.add(message ?? '');
  });
  tearDownAll(() => debugPrint = previousDebugPrint);

  group('WsHandshakeGuard', () {
    test('unguarded, a hijack ENOTCONN escapes into the serve Zone', () async {
      final (recorded, server) = await _serveInRecordingZone(_failingHandler());
      try {
        await _upgrade(server, 'enotconn');
        await _until(
          () => recorded.errors.isNotEmpty,
          'the unguarded hijack error to escape',
        );
      } finally {
        await server.close(force: true);
      }

      // This is the bug, stated as a fact about shelf_io rather than an
      // assumption: an uncaught error from a hijack callback lands in the Zone
      // that called serve — which under `flutter test` is the running suite.
      expect(recorded.errors, hasLength(1));
      expect(recorded.errors.single, isA<OSError>());
      expect(_dropped, 0, reason: 'no guard installed, so nothing dropped it');
    });

    test('guarded, ENOTCONN and EPIPE drop and nothing escapes', () async {
      final handler = guard.middleware(_failingHandler());
      final (recorded, server) = await _serveInRecordingZone(handler);
      try {
        await _upgrade(server, 'enotconn');
        await _until(() => _dropped == 1, 'the first handshake drop');
        await _upgrade(server, 'epipe');
        await _until(() => _dropped == 2, 'the second handshake drop');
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
      // Non-vacuous: both drops were logged, so the guard was genuinely the
      // thing standing between those errors and the Zone.
      expect(_dropped, 2, reason: 'logs: $_logs');
    });

    test(
      'guarded, every other error still escapes from that callback',
      () async {
        final handler = guard.middleware(_failingHandler());
        final (recorded, server) = await _serveInRecordingZone(handler);
        try {
          await _upgrade(server, 'einval');
          await _until(
            () => recorded.errors.any((e) => e is OSError && e.errorCode == 22),
            'the unrelated OSError to escape',
          );
          await _upgrade(server, 'bug');
          await _until(
            () => recorded.errors.any((e) => e is StateError),
            'the StateError to escape',
          );
        } finally {
          await server.close(force: true);
        }

        expect(
          recorded.errors,
          containsAllInOrder(<Object>[isA<OSError>(), isA<StateError>()]),
          reason: 'the guard drops hung-up clients, not genuine bugs',
        );
        expect(_dropped, 0, reason: 'logs: $_logs');
      },
    );

    test(
      'ordinary requests answer normally and keep the ambient Zone',
      () async {
        final handler = guard.middleware(_failingHandler());
        final (recorded, server) = await _serveInRecordingZone(handler);
        try {
          expect(await _getStatus(server, '/plain'), 200);
          expect(await _getStatus(server, '/absent'), 404);
        } finally {
          await server.close(force: true);
        }
        expect(recorded.errors, isEmpty);
        expect(_dropped, 0);
      },
    );

    test(
      'a real WebSocket client still connects and echoes through the guard',
      () async {
        final handler = guard.middleware(
          webSocketHandler((WebSocketChannel channel, String? _) {
            channel.stream.listen(channel.sink.add, onDone: channel.sink.close);
          }),
        );
        final (recorded, server) = await _serveInRecordingZone(handler);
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
        expect(recorded.errors, isEmpty);
        expect(_dropped, 0, reason: 'logs: $_logs');
      },
    );

    // The app never hands shelf_io a bare handler: every route sits behind
    // async middlewares, so the hijack throw crosses an `await` before
    // shelf_io can catch it. That hop is what made the guard forward shelf's
    // own control-flow exception into the test Zone, which is how PR #831's
    // desktop-chromium job failed after the first fix. The short handler above
    // passes without catching it, so the topology is part of the contract.
    test(
      'the hijack still reaches shelf_io across an async middleware hop',
      () async {
        shelf.Handler hop(shelf.Handler inner) =>
            (shelf.Request request) async => inner(request);
        final handler = guard.middleware(
          hop(
            webSocketHandler((WebSocketChannel channel, String? _) {
              channel.stream.listen(
                channel.sink.add,
                onDone: channel.sink.close,
              );
            }),
          ),
        );
        final (recorded, server) = await _serveInRecordingZone(handler);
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
        expect(_dropped, 0, reason: 'logs: $_logs');
      },
    );
  });
}
