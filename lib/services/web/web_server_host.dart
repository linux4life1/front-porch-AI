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

import 'package:flutter/foundation.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/auth/auth_service.dart';
import 'package:front_porch_ai/services/web/middleware/ws_handshake_guard.dart';
import 'package:front_porch_ai/services/web/facade/facades.dart';
import 'package:front_porch_ai/services/web/host/host.dart';
import 'package:front_porch_ai/services/web/server_bootstrap.dart';
import 'package:front_porch_ai/services/web/streaming/stream_hub.dart';
import 'package:front_porch_ai/services/web/tunnels/tunnels.dart';

export 'package:front_porch_ai/services/web/tunnels/remote_setup_result.dart';

class WebServerHost extends ChangeNotifier {
  WebServerHost(this._storage);

  final StorageService _storage;
  AppDatabase? _db;
  final WebHostServices _services = WebHostServices();
  late final WebLiveRelays _relays = WebLiveRelays(_storage, _services);
  StoryFacade? _storyFacade;

  HttpServer? _server;
  AuthService? _auth;
  StreamHub? _streamHub;
  TunnelManager? _tunnelManager;
  String? _lanIp;

  int _startGeneration = 0;

  bool _hasActiveClient = false;
  String? _connectedClientIp;
  String? _connectedClientInfo;

  bool get isRunning => _server != null;
  int get port => _server?.port ?? _storage.webServerSettings.webServerPort;
  String? get lanIp => _lanIp;

  String? get lastStartError => _lastStartError;
  String? _lastStartError;

  bool get lastStartPortConflict => _lastStartPortConflict;
  bool _lastStartPortConflict = false;

  Future<int?> findFreePortNear(int port) async {
    for (var candidate = port + 1; candidate <= port + 20; candidate++) {
      try {
        final probe = await ServerSocket.bind(
          InternetAddress.loopbackIPv4,
          candidate,
        );
        await probe.close();
        return candidate;
      } catch (_) {
        /* no-op */
      }
    }
    return null;
  }

  bool get hasActiveClient => _hasActiveClient;
  String? get connectedClientIp => _connectedClientIp;
  String? get connectedClientInfo => _connectedClientInfo;

  void markClientActive(String? ip, String info) {
    if (_hasActiveClient && _connectedClientIp == ip) return;
    _hasActiveClient = true;
    _connectedClientIp = ip;
    _connectedClientInfo = info;
    notifyListeners();
  }

  void disconnectClient() {
    if (!_hasActiveClient) return;
    _hasActiveClient = false;
    _connectedClientIp = null;
    _connectedClientInfo = null;
    notifyListeners();
  }

  void setDatabase(AppDatabase db) {
    if (identical(_db, db)) return;
    _db = db;
    _auth = null;
    if (!isRunning) return;
    final port = _server!.port;
    unawaited(() async {
      try {
        await stop();
        await start(port);
        _lastStartError = null;
        _lastStartPortConflict = false;
      } catch (e) {
        _lastStartError = describeStartFailure(e, port);
        _lastStartPortConflict = e is SocketException;
        debugPrint(
          '[WebServerHost] Restart after the database was swapped failed: $e',
        );
        try {
          await stop();
        } catch (_) {
          /* no-op */
        }
        notifyListeners();
      }
    }());
  }

  void setChatService(ChatService chatService) => _services.chat = chatService;

  void setCharacterRepository(CharacterRepository repo) =>
      _services.characters = repo;
  void setGroupChatRepository(GroupChatRepository repo) =>
      _services.groups = repo;
  void setLlmProvider(LLMProvider provider) => _services.llm = provider;
  void setFolderService(FolderService service) => _services.folders = service;
  void setUserPersonaService(UserPersonaService service) =>
      _services.personas = service;
  void setWorldRepository(WorldRepository repo) => _services.worlds = repo;
  void setModelManager(ModelManager manager) => _services.models = manager;
  void setHardwareService(HardwareService service) =>
      _services.hardware = service;
  void setImageGenService(ImageGenService service) =>
      _services.imageGen = service;
  void setKoboldService(KoboldService service) => _services.kobold = service;
  void setTtsService(TtsService service) => _services.tts = service;
  void setSttService(SttService service) => _services.stt = service;
  void setExpressionClassifierService(ExpressionClassifierService service) =>
      _services.expressions = service;
  void setStoryRepository(StoryRepository repo) => _services.stories = repo;
  void setUpdateService(UpdateService service) => _services.update = service;

  void setStoryPipelineService(StoryPipelineService service) {
    _services.storyPipeline = service;
    _storyFacade?.pipeline = service;
  }

  AuthService? get auth {
    final db = _db;
    if (db == null) return null;
    return _auth ??= AuthService(db);
  }

  TunnelManager? get tunnels => _tunnelManager;

  Future<bool> startSafely(int port, {bool isAutoStart = false}) async {
    final settings = _storage.webServerSettings;
    if (isAutoStart && settings.webServerStarting) {
      debugPrint(
        '[WebServerHost] Previous start did not finish — disabling the web '
        'server so the app launches cleanly (re-enable it in Settings).',
      );
      await settings.setWebServerStarting(false);
      await settings.setWebServerEnabled(false);
      return false;
    }
    try {
      await settings.setWebServerStarting(true);
      await start(port).timeout(const Duration(seconds: 25));
      await settings.setWebServerStarting(false);
      _lastStartError = null;
      _lastStartPortConflict = false;
      return isRunning;
    } catch (e) {
      _lastStartError = describeStartFailure(e, port);
      _lastStartPortConflict = e is SocketException;
      debugPrint('[WebServerHost] Web server start failed: $e — disabling.');
      await settings.setWebServerStarting(false);
      await settings.setWebServerEnabled(false);
      try {
        await stop();
      } catch (_) {
        /* no-op */
      }
      return false;
    }
  }

  static String describeStartFailure(Object e, int port) {
    if (e is TimeoutException) {
      return 'Starting timed out (it took too long, so the app stopped '
          'waiting to keep itself responsive). This is usually temporary — '
          'try again.';
    }
    if (e is SocketException) {
      final code = e.osError?.errorCode;
      final msg = '${e.message} ${e.osError?.message ?? ''}'.toLowerCase();
      if (code == 48 ||
          code == 98 ||
          code == 10048 ||
          msg.contains('already in use') ||
          msg.contains('shared flag')) {
        return 'Its "door number" (port $port) is already in use by another '
            'program on this computer — usually a second running copy of '
            'Front Porch AI. Close the other program, or let the app switch '
            'to a free one.';
      }
      if (code == 13 || code == 10013 || msg.contains('access')) {
        return 'This computer refused access to door number (port) $port — '
            'Windows sometimes reserves numbers for itself. Switching to a '
            'different one fixes this.';
      }
      return 'Could not open port $port: ${e.osError?.message ?? e.message}';
    }
    return 'Start failed: $e';
  }

  Future<void> stop() async {
    _startGeneration++;
    final server = _server;
    final wired =
        _streamHub != null || _tunnelManager != null || _relays.isWired;
    if (server == null && !wired) return;
    _server = null;
    _storyFacade = null;
    _relays.detach();
    await _streamHub?.dispose();
    _streamHub = null;
    await _tunnelManager?.dispose();
    _tunnelManager = null;
    await server?.close(force: true);
    _lanIp = null;
    _hasActiveClient = false;
    _connectedClientIp = null;
    _connectedClientInfo = null;
    debugPrint('[WebServerHost] Stopped');
    notifyListeners();
  }

  Future<void> start([int? portOverride]) async {
    if (isRunning) return;
    final int generation = ++_startGeneration;
    final db = _db;
    if (db == null) {
      throw StateError('WebServerHost.start() called before setDatabase()');
    }

    final settings = _storage.webServerSettings;
    final bindPort = portOverride ?? settings.webServerPort;

    final tailscale = TailscaleProvider();
    final tsRunning = settings.webServerAutoRemote
        ? (await tailscale.status()).running
        : false;
    final exposeAll =
        settings.webServerAllowLan ||
        (settings.webServerAutoRemote && tsRunning);
    final bindAddress = exposeAll ? InternetAddress.anyIPv4 : '127.0.0.1';

    final auth = _auth ??= AuthService(db);
    await auth.sessions.sweep();

    final chatService = _services.chat;
    final streamHub = _streamHub = chatService != null
        ? StreamHub(
            chatService.tokenStream,
            () => chatService.isGenerating,
            isScenarioProse: () =>
                chatService.turnEngine.progress.streamingScenarioProse,
          )
        : null;

    _relays.attachLive(streamHub);

    final characterFacade = CharacterFacade(
      db,
      _storage,
      _services.folders,
      chatService,
      _services.characters,
    );

    if (streamHub != null) {
      _relays.attachLibrary(characterFacade, streamHub);
      _relays.attachSettings(streamHub);
    }

    final tunnelManager = _tunnelManager = TunnelManager(
      bindPort,
      tailscale: tailscale,
    );

    final assembled = assembleWebServerDeps(
      services: _services,
      storage: _storage,
      db: db,
      auth: auth,
      streamHub: streamHub,
      characterFacade: characterFacade,
      tunnelManager: tunnelManager,
      onClientActive: markClientActive,
    );
    final deps = assembled.deps;
    _storyFacade = assembled.storyFacade;

    // dart:io binds socket-write failures to the Zone that is current when the
    // server starts listening, so the hung-up-client guard has to wrap serve
    // itself; a per-request middleware fork cannot see them.
    final guardedZone = const WsHandshakeGuard().wrap(Zone.current);
    final bound =
        await guardedZone.run(
            () => shelf_io.serve(buildWebHandler(deps), bindAddress, bindPort),
          )
          ..autoCompress = true;

    if (generation != _startGeneration) {
      await bound.close(force: true);
      debugPrint('[WebServerHost] Abandoned start — closed the late socket');
      return;
    }
    _server = bound;

    if (exposeAll) {
      final ip = await detectPrivateLanIp();
      if (generation != _startGeneration) return;
      _lanIp = ip;
    }
    debugPrint(
      '[WebServerHost] Listening on http://${exposeAll ? (_lanIp ?? '0.0.0.0') : 'localhost'}:${bound.port}',
    );

    if (settings.webServerAutoRemote && tsRunning) {
      await tunnelManager.enableTailscale();
    }
    notifyListeners();
  }

  Future<RemoteSetupResult> setupRemoteAccess({bool restart = true}) async {
    await _storage.webServerSettings.setWebServerAutoRemote(true);

    if (restart && isRunning) await stop();
    if (!isRunning) await start(_storage.webServerSettings.webServerPort);

    final tunnels = _tunnelManager;
    if (tunnels == null) {
      return const RemoteSetupResult(outcome: TailscaleServeOutcome.failed);
    }

    final serve = await tunnels.enableTailscale();
    final ts = await tunnels.tailscaleStatus();
    final dns = ts.magicDnsName;
    final portUrl = dns != null ? 'http://$dns:${tunnels.port}' : null;

    final best = serve.url ?? portUrl;
    final reachable = best != null && await tunnels.verifyReachable(best);

    return RemoteSetupResult(
      outcome: serve.outcome,
      httpsUrl: serve.url,
      portUrl: portUrl,
      reachable: reachable,
    );
  }
}
