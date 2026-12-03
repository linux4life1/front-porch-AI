// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import 'package:front_porch_ai/services/comfy_ui_service.dart';
import 'package:front_porch_ai/services/storage/settings/image_gen_settings.dart';

import 'bounded_process.dart';
import 'comfy_model_paths.dart';
import 'local_model_roots.dart';

const List<int> kComfyFallbackPorts = [8188, 8000, 8189];

const Duration kComfyProbeTimeout = Duration(milliseconds: 1500);

String? normalizeComfyAddress(String input) {
  final withScheme = ComfyUiService.ensureHttpScheme(input);
  if (withScheme.isEmpty) return null;
  final uri = Uri.tryParse(withScheme);
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      (uri.path.isNotEmpty && uri.path != '/')) {
    return null;
  }
  final written = RegExp(r':(\d+)$').firstMatch(withScheme.split('/')[2]);
  if (written != null) {
    final port = int.parse(written.group(1)!);
    if (port < 1 || port > 65535) return null;
  }
  return withScheme;
}

Future<bool> comfyAnswersAt(String url, {Duration timeout = kComfyProbeTimeout}) async {
  final client = http.Client();
  try {
    final root = ComfyUiService.ensureHttpScheme(url);
    final r = await client.get(Uri.parse('$root/system_stats')).timeout(timeout);
    if (r.statusCode != 200) return false;
    final body = jsonDecode(r.body);
    if (body is! Map) return false;
    final system = body['system'];
    return system is Map && system['comfyui_version'] is String;
  } catch (_) {
    return false;
  } finally {
    client.close();
  }
}

String? comfyDesktopConfigPath() {
  final env = Platform.environment;
  final home = env['HOME'] ?? env['USERPROFILE'] ?? '';
  if (Platform.isMacOS) {
    return p.join(home, 'Library', 'Application Support', 'ComfyUI', 'config.json');
  }
  if (Platform.isWindows) {
    final roaming = env['APPDATA'] ?? p.join(home, 'AppData', 'Roaming');
    return p.join(roaming, 'ComfyUI', 'config.json');
  }
  final xdg = env['XDG_CONFIG_HOME'];
  final config = (xdg == null || xdg.isEmpty) ? p.join(home, '.config') : xdg;
  return p.join(config, 'ComfyUI', 'config.json');
}

Future<int?> comfyDesktopPort({String? configPath}) async {
  final path = configPath ?? comfyDesktopConfigPath();
  if (path == null) return null;
  try {
    final config = jsonDecode(await File(path).readAsString());
    final base = config is Map ? config['basePath'] : null;
    if (base is! String || base.isEmpty) return null;
    final settings = jsonDecode(await File(p.join(base, 'user', 'default', 'comfy.settings.json')).readAsString());
    final args = settings is Map ? settings['Comfy.Server.LaunchArgs'] : null;
    final port = args is Map ? args['port'] : null;
    final value = port is int ? port : int.tryParse('$port');
    return (value != null && value > 0 && value < 65536) ? value : null;
  } on FileSystemException {
    return null;
  } on FormatException {
    return null;
  }
}

List<int> comfyProcessPorts(List<ComfyProcessSnapshot> processes) {
  final ports = <int>[];
  for (final proc in processes) {
    final hints = comfyLaunchHints(proc.command, cwd: proc.cwd, executable: proc.executable);
    final port = hints.port;
    if (port != null && !ports.contains(port)) ports.add(port);
  }
  return ports;
}

List<String> comfyUrlCandidates({
  required String saved,
  List<int> processPorts = const [],
  int? desktopPort,
  List<int> fallbackPorts = kComfyFallbackPorts,
}) {
  final out = <String>[];
  void add(String url) {
    final normal = ComfyUiService.ensureHttpScheme(url);
    if (normal.isNotEmpty && !out.contains(normal)) out.add(normal);
  }

  if (saved.trim().isNotEmpty) add(saved);
  for (final port in [...processPorts, ?desktopPort, ...fallbackPorts]) {
    add('http://127.0.0.1:$port');
  }
  return out;
}

class ComfyUrlFinder {
  ComfyUrlFinder({
    Future<List<ComfyProcessSnapshot>> Function()? processes,
    Future<int?> Function()? desktopPort,
    this.fallbackPorts = kComfyFallbackPorts,
    this.timeout = kComfyProbeTimeout,
    this.lookupTimeout = kComfyLookupTimeout,
  }) : _processes = processes ?? scanComfyProcesses,
       _desktopPort = desktopPort ?? comfyDesktopPort;

  final Future<List<ComfyProcessSnapshot>> Function() _processes;
  final Future<int?> Function() _desktopPort;
  final List<int> fallbackPorts;
  final Duration timeout;

  final Duration lookupTimeout;

  static List<ComfyProcessSnapshot> _noProcesses() {
    debugPrint('ComfyUI: the process list took too long; trying usual ports');
    return const [];
  }

  Future<bool> answers(String url) => _outside(() => comfyAnswersAt(url, timeout: timeout));

  static Future<T> _outside<T>(Future<T> Function() work) => Zone.root.run(work);

  Future<String?> find(String saved) => _outside(() => _find(saved));

  Future<String?> _find(String saved) async {
    final (processes, desktop) = await (
      _processes().timeout(lookupTimeout, onTimeout: _noProcesses).catchError((_) => const <ComfyProcessSnapshot>[]),
      _desktopPort().timeout(lookupTimeout, onTimeout: () => null).catchError((_) => null),
    ).wait;
    final candidates = comfyUrlCandidates(
      saved: saved,
      processPorts: comfyProcessPorts(processes),
      desktopPort: desktop,
      fallbackPorts: fallbackPorts,
    );
    final answers = await Future.wait([for (final url in candidates) comfyAnswersAt(url, timeout: timeout)]);
    for (var i = 0; i < candidates.length; i++) {
      if (answers[i]) return candidates[i];
    }
    return null;
  }
}

class ComfyRedial {
  const ComfyRedial({this.foundAt, this.adopted = false, this.saved = ''});

  final String? foundAt;

  final bool adopted;

  final String saved;

  bool get reachable => foundAt != null && (adopted || foundAt == saved);

  String? get offer => (foundAt != null && !reachable) ? foundAt : null;
}

Future<ComfyRedial> redialComfy(ImageGenSettings settings, {ComfyUrlFinder? finder}) {
  final running = _redialing;
  if (running != null && identical(_redialingFor, settings)) return running;
  _redialingFor = settings;
  late final Future<ComfyRedial> look;
  look = Zone.root.run(
    () => _redial(settings, finder ?? ComfyUrlFinder()).whenComplete(() {
      if (identical(_redialing, look)) _redialing = null;
    }),
  );
  return _redialing = look;
}

Future<ComfyRedial>? _redialing;
ImageGenSettings? _redialingFor;

Future<ComfyRedial> _redial(ImageGenSettings settings, ComfyUrlFinder look) async {
  final saved = ComfyUiService.ensureHttpScheme(settings.comfyUiUrl);
  if (await look.answers(saved)) {
    return ComfyRedial(foundAt: saved, saved: saved);
  }
  final found = await look.find(saved);
  if (found == null || found == saved) {
    return ComfyRedial(foundAt: found, saved: saved);
  }
  if (settings.comfyUiUrlExplicit) {
    return ComfyRedial(foundAt: found, saved: saved);
  }
  debugPrint('ComfyUI: found at $found, using it (was $saved)');
  await settings.adoptFoundComfyUiUrl(found);
  return ComfyRedial(foundAt: found, adopted: true, saved: saved);
}
