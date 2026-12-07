// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/services/comfy_ui_service.dart';
import 'package:front_porch_ai/services/image/image.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/storage/settings/image_gen_settings.dart';

import 'studio_desk_host.dart';

class StudioDeskComfyWatch {
  StudioDeskComfyWatch(this._host, {required this.recheck});

  final StudioDeskHost _host;

  final void Function(ImageGenSettings settings) recheck;

  ComfyBackoff? _comfyBackoff;
  Future<bool>? _looking;
  Timer? _comfyUpWatch;
  bool _askingIfUp = false;
  bool? _comfyUp;
  String? _comfyOffer;

  String? get offer => _comfyOffer;

  void clearOffer() => _host.rebuildState(() => _comfyOffer = null);

  ImageGenSettings _settings() => _host.context.read<StorageService>().imageGenSettings;

  ComfyUrlFinder _finder() {
    try {
      return _host.context.read<ComfyUrlFinder?>() ?? ComfyUrlFinder();
    } on ProviderNotFoundException {
      return ComfyUrlFinder();
    }
  }

  Future<bool> look() => _looking ??= _lookOnce().whenComplete(() => _looking = null);

  Future<bool> _lookOnce() async {
    if (!_host.mounted) return true;
    final settings = _settings();
    if (settings.imageGenBackend != 'comfyui') return true;
    final found = await redialComfy(settings, finder: _finder());
    if (!_host.mounted) return true;
    if (found.offer != _comfyOffer) {
      _host.rebuildState(() => _comfyOffer = found.offer);
    }
    _noteComfy(found.reachable, settings.comfyUiUrl);
    if (found.reachable) recheck(settings);
    return found.reachable;
  }

  void _noteComfy(bool up, String url) {
    if (_comfyUp == up) return;
    _comfyUp = up;
    debugPrint(up ? 'ComfyUI: answering at $url' : 'ComfyUI: not answering at $url; looking for it');
  }

  void watch(StudioReadyReport report) {
    final settings = _settings();
    if (settings.imageGenBackend != 'comfyui') {
      _comfyBackoff?.stop();
      _stopUpWatch();
      return;
    }
    if (report.objectInfo != null) {
      _comfyBackoff?.stop();
      _noteComfy(true, settings.comfyUiUrl);
      _comfyUpWatch ??= Timer.periodic(kComfyUpCheckEvery, (_) => _stillUp());
      return;
    }
    _stopUpWatch();
    _noteComfy(false, settings.comfyUiUrl);
    (_comfyBackoff ??= ComfyBackoff(attempt: look)).start();
  }

  void _stopUpWatch() {
    _comfyUpWatch?.cancel();
    _comfyUpWatch = null;
  }

  Future<void> _stillUp() async {
    if (_askingIfUp || !_host.mounted) return;
    final settings = _settings();
    if (settings.imageGenBackend != 'comfyui') {
      _stopUpWatch();
      return;
    }
    _askingIfUp = true;
    try {
      final url = ComfyUiService.ensureHttpScheme(settings.comfyUiUrl);
      if (await _finder().answers(url) || !_host.mounted) return;
      _stopUpWatch();
      _noteComfy(false, settings.comfyUiUrl);
      recheck(settings);
    } finally {
      _askingIfUp = false;
    }
  }

  void dispose() {
    _comfyBackoff?.stop();
    _comfyUpWatch?.cancel();
  }
}
