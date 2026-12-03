// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'image.dart';
import 'comfy_gguf_city96_write.dart';
import 'comfy_process_probe.dart';
import 'local_model_roots.dart' show comfyHostIsLocal;

export 'city96_records.dart';
export 'comfy_gguf_city96_target.dart' show City96Target, city96LoaderForUrl, city96PidForUrl, city96TargetForUrl;

bool isQwenImage21GgufUnet(String name) {
  final base = p.basename(name.replaceAll('\\', '/')).toLowerCase();
  if (!base.endsWith('.gguf')) return false;
  if (!base.contains('qwen') || !base.contains('image')) return false;
  return base.contains('2.1') || base.contains('2_1');
}

final RegExp _qwen3Vl = RegExp(r'qwen[-_ ]?3[-_ .]?vl');

bool isQwen3VlGgufEncoder(String name) {
  final base = p.basename(name.replaceAll('\\', '/')).toLowerCase();
  if (!base.endsWith('.gguf') || base.contains('mmproj')) return false;
  return _qwen3Vl.hasMatch(base);
}

bool graphNeedsCity96Patch(Map<String, dynamic> graph) {
  for (final node in graph.values) {
    if (node is! Map) continue;
    final inputs = node['inputs'];
    if (inputs is! Map) continue;
    for (final entry in inputs.entries) {
      final key = entry.key.toString();
      final value = entry.value;
      if (value is! String) continue;
      if (key == 'unet_name' && isQwenImage21GgufUnet(value)) return true;
      if (key.startsWith('clip_name') && isQwen3VlGgufEncoder(value)) {
        return true;
      }
    }
  }
  return false;
}

class ComfyLoaderUpdateNeeded implements Exception {
  const ComfyLoaderUpdateNeeded(this.message);

  final String message;

  @override
  String toString() => message;
}

enum City96State { notNeeded, ready, restartNeeded, needsUpdate }

class City96Check {
  const City96Check(this.state, [this.message, this.canUpdate = false, this.othersCanWrite = false]);

  final City96State state;
  final String? message;

  final bool canUpdate;

  final bool othersCanWrite;
}

const Symbol kCity96NoAsk = #fpaiCity96NoAsk;

T withoutCity96Ask<T>(T Function() body) => runZoned(body, zoneValues: {kCity96NoAsk: true});

const String kCity96ConfirmOnDesktop =
    'Confirm the update in Front Porch on the computer that runs ComfyUI, '
    'then generate again.';

class City96Question {
  const City96Question({required this.loaderPath, required this.comfyUrl, this.othersCanWrite = false});

  final String loaderPath;
  final String comfyUrl;

  final bool othersCanWrite;
}

typedef City96Locator = Future<File?> Function(String comfyUrl);

typedef City96Asker = Future<bool?> Function(City96Question question);

const String kCity96NeedsUpdate = 'This model needs the GGUF loader update.';

const String _kRestart =
    "ComfyUI-GGUF's loader was updated for Qwen-Image 2.1, but the ComfyUI "
    'that is running has not loaded it. Restart ComfyUI, then generate again.';

const String _kRestartAfterWrite =
    "ComfyUI-GGUF's loader was updated for Qwen-Image 2.1 (the original is "
    'saved as loader.py.bak). Restart ComfyUI, then generate again.';

String _needs(String why) => '$kCity96NeedsUpdate $why';

class City96Gate {
  City96Gate({
    City96Locator? locate,
    this.ask,
    this.probe = const ComfyProcessProbe(),
    Future<int?> Function(String comfyUrl)? pidFor,
    Future<void> Function(File loader, String patched)? write,
  }) : _locate = locate == null
           ? ((url) => city96TargetForUrl(url, probe: probe))
           : ((url) async => (loader: await locate(url), pid: null, refused: null)),
       _pidFor = pidFor ?? ((url) async => (await city96TargetForUrl(url, probe: probe)).pid),
       _write = write;

  final Future<City96Target> Function(String comfyUrl) _locate;
  final Future<void> Function(File loader, String patched)? _write;
  final Future<int?> Function(String comfyUrl) _pidFor;
  final ComfyProcessProbe probe;

  City96Asker? ask;

  final Map<String, bool> _answers = {};
  final Set<String> _existingSupport = {};

  void setExistingSupport(String comfyUrl, {required bool confirmed}) {
    if (confirmed) {
      _existingSupport.add(normalizeImageServerUrl(comfyUrl));
    } else {
      _existingSupport.remove(normalizeImageServerUrl(comfyUrl));
    }
  }

  bool hasExistingSupport(String comfyUrl) => _existingSupport.contains(normalizeImageServerUrl(comfyUrl));

  City96Records records = MemoryCity96Records();

  static City96Gate instance = City96Gate();

  static const Duration kStartMargin = Duration(seconds: 2);

  Future<bool> _notLoadedYet(String comfyUrl, File loader, String source) async {
    final record = await records.get(loader.path);
    final DateTime wrote;
    if (record != null && record.hash == city96Hash(source)) {
      wrote = record.at;
    } else {
      wrote = await loader.lastModified();
    }
    final pid = await _pidFor(comfyUrl);
    final started = pid == null ? null : await probe.processStart(pid);
    if (started == null) return true;
    return !started.isAfter(wrote.add(kStartMargin));
  }

  Future<(City96Check, File?, City96LoaderPatch?)> _inspect(String comfyUrl, Map<String, dynamic> graph) async {
    if (!graphNeedsCity96Patch(graph)) {
      return (const City96Check(City96State.notNeeded), null, null);
    }
    if (hasExistingSupport(comfyUrl)) {
      return (const City96Check(City96State.ready), null, null);
    }
    if (!await comfyHostIsLocal(comfyUrl)) {
      return (
        City96Check(
          City96State.needsUpdate,
          _needs(
            'This ComfyUI is on another computer, so Front Porch cannot '
            'update its ComfyUI-GGUF loader. Update ComfyUI-GGUF there.',
          ),
        ),
        null,
        null,
      );
    }
    final target = await _locate(comfyUrl);
    final loader = target.loader;
    if (loader == null) {
      return (
        City96Check(
          City96State.needsUpdate,
          _needs(
            target.refused ??
                'The ComfyUI running at $comfyUrl could not be found on this '
                    'computer (for example it runs in Docker), or it has no '
                    'ComfyUI-GGUF loader. Update ComfyUI-GGUF there.',
          ),
        ),
        null,
        null,
      );
    }
    final String source;
    try {
      source = await loader.readAsString();
    } on FileSystemException catch (e) {
      debugPrint('City96 loader unreadable: ${e.osError?.errorCode}');
      return (City96Check(City96State.needsUpdate, _needs('Its ComfyUI-GGUF loader could not be read.')), loader, null);
    }
    final patch = patchCity96Loader(source);
    if (!patch.recognized) {
      return (
        City96Check(
          City96State.needsUpdate,
          _needs(
            'This ComfyUI-GGUF loader is a version Front Porch does not '
            'recognize, so it was left alone.',
          ),
        ),
        loader,
        patch,
      );
    }
    if (!patch.changed) {
      if (await _notLoadedYet(comfyUrl, loader, source)) {
        return (const City96Check(City96State.restartNeeded, _kRestart), loader, patch);
      }
      return (const City96Check(City96State.ready), loader, patch);
    }
    final judged = await city96Judge(loader, probe: probe);
    if (judged.refusal != null) {
      return (City96Check(City96State.needsUpdate, _needs(judged.refusal!)), loader, patch);
    }
    return (
      City96Check(
        City96State.needsUpdate,
        _needs('Its ComfyUI-GGUF loader has not been updated yet.'),
        true,
        judged.othersCanWrite,
      ),
      loader,
      patch,
    );
  }

  Future<City96Check> check({required String comfyUrl, required Map<String, dynamic> graph}) async {
    final (result, _, _) = await _inspect(comfyUrl, graph);
    return result;
  }

  Future<City96Check> ensure({
    required String comfyUrl,
    required Map<String, dynamic> graph,
    bool askAgain = false,
  }) async {
    final (result, loader, patch) = await _inspect(comfyUrl, graph);
    if (loader == null || patch == null || !patch.changed) return result;
    if (!patch.recognized || !result.canUpdate) return result;
    final asker = ask;
    final known = askAgain ? null : _answers[loader.path];
    final bool yes;
    if (known != null) {
      yes = known;
    } else if (Zone.current[kCity96NoAsk] == true) {
      return City96Check(City96State.needsUpdate, _needs(kCity96ConfirmOnDesktop), true);
    } else if (asker == null) {
      return City96Check(
        City96State.needsUpdate,
        _needs('Open Front Porch on this computer to allow the update.'),
        true,
      );
    } else {
      final answer = await asker(
        City96Question(loaderPath: loader.path, comfyUrl: comfyUrl, othersCanWrite: result.othersCanWrite),
      );
      if (answer == null) {
        return City96Check(
          City96State.needsUpdate,
          _needs('Open Front Porch on this computer to allow the update.'),
          true,
        );
      }
      yes = answer;
      _answers[loader.path] = yes;
    }
    if (!yes) {
      return City96Check(City96State.needsUpdate, _needs('You chose not to update ComfyUI-GGUF.'), true);
    }
    try {
      await (_write ?? (l, text) => writeCity96Loader(l, text, probe: probe))(loader, patch.source);
    } on City96WriteRefused catch (e) {
      return City96Check(City96State.needsUpdate, _needs(e.message));
    } on FileSystemException catch (e) {
      debugPrint('City96 loader not written: ${e.osError?.errorCode}');
      return City96Check(City96State.needsUpdate, _needs('Its ComfyUI-GGUF loader could not be written.'), true);
    }
    await records.put(loader.path, City96Record(hash: city96Hash(patch.source), at: DateTime.now()));
    return const City96Check(City96State.restartNeeded, _kRestartAfterWrite);
  }

  Future<void> ensureOrThrow({required String comfyUrl, required Map<String, dynamic> graph}) async {
    final result = await ensure(comfyUrl: comfyUrl, graph: graph);
    switch (result.state) {
      case City96State.notNeeded:
      case City96State.ready:
        return;
      case City96State.restartNeeded:
      case City96State.needsUpdate:
        throw ComfyLoaderUpdateNeeded(result.message ?? kCity96NeedsUpdate);
    }
  }
}
