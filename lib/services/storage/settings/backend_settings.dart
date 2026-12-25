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

import 'dart:io';

import 'package:front_porch_ai/services/kobold/kcpps_codec.dart';

import 'chat_context_fields.dart';
import 'kobold_launch_fields.dart';
import 'settings_base.dart';
import 'preset_settings.dart'; // for parseKcppsFile (static)
import 'remote_api_key_vault.dart';
import 'remote_model_memory.dart';
import 'hf_settings.dart';
import 'worker_backend_settings.dart';

class BackendSettings with SettingsBase, WorkerBackendFields, KoboldLaunchFields, ChatContextFields {
  String _backendType = 'kobold'; // 'kobold' or 'openRouter'
  bool _backendChoiceDone = false; // first-launch engine choice answered
  String _remoteApiKey = '';
  String _remoteApiUrl = 'https://openrouter.ai/api/v1';
  String _remoteModelName = '';
  RemoteApiKeyVault _remoteApiKeys = RemoteApiKeyVault();

  RemoteModelMemory _remoteApiModels = RemoteModelMemory.decode(null);

  final HfSettings hf = HfSettings();

  bool _reasoningEnabled = false;
  String _reasoningEffort = 'medium';
  bool _koboldThinkingModel = false;

  bool _autostartBackend = false;
  bool _autostartOnChatOpen = true;
  String? _lastUsedModelPath;
  String? _activeKcppsPath;
  bool _kcppsHasModel = false;

  bool? _useCublas;
  bool? _useVulkan;
  bool? _useMetal;
  bool? _useRocm;
  bool _flashAttentionEnabled = true;
  bool _mlockEnabled = false; // was on everywhere; pins the model in RAM
  int _blasBatchSize = 512;
  int _gpuId = 0;
  int _gpuLayers = 0;

  @override
  String get backendType => _backendType;

  String get remoteApiKey => remoteApiKeyFor(_remoteApiUrl);
  String get remoteApiUrl => _remoteApiUrl;
  String get remoteModelName => _remoteModelName;

  String? Function(String url)? bearerOverlay;

  String remoteApiKeyFor(String url) => bearerOverlay?.call(url) ?? _remoteApiKeys.keyFor(url);

  List<String> get remoteApiUrlsWithKeys {
    final urls = _remoteApiKeys.urlsWithKeys.toSet();
    if (bearerOverlay?.call(kXaiApiV1) != null) {
      urls.add(normalizeRemoteApiUrl(kXaiApiV1));
    }
    return List<String>.unmodifiable(urls);
  }

  String remoteApiModelFor(String url) => _remoteApiModels.modelFor(normalizeRemoteApiUrl(url));

  Map<String, String> get rememberedRemoteModels => _remoteApiModels.bySlot;
  bool get reasoningEnabled => _reasoningEnabled;
  String get reasoningEffort => _reasoningEffort;
  bool get koboldThinkingModel => _koboldThinkingModel;
  bool get autostartBackend => _autostartBackend;
  bool get autostartOnChatOpen => _autostartOnChatOpen;
  String? get lastUsedModelPath => _lastUsedModelPath;
  @override
  String? get activeKcppsPath => _activeKcppsPath;
  bool get kcppsHasModel => _kcppsHasModel;

  static String? _kcppsModelPathOf(Map<String, dynamic>? parsed, [String? dir]) {
    final model = parsed == null ? '' : kcppsModelOf(parsed, engineDir: dir);
    return model.isEmpty ? null : model;
  }

  String Function()? engineFolder;

  String? get kcppsModelPath => _kcppsModelPathOf(PresetSettings.parseKcppsFile(_activeKcppsPath), engineFolder?.call());

  String? get kcppsMmprojPath {
    final v = PresetSettings.parseKcppsFile(_activeKcppsPath)?['mmproj'];
    return v is String && v.trim().isNotEmpty ? kcppsPathIn(v.trim(), engineFolder?.call()) : null;
  }

  bool get kcppsModelFileExists {
    final modelPath = kcppsModelPath;
    return modelPath != null && File(modelPath).existsSync();
  }

  bool? get useCublas => _useCublas;
  bool? get useVulkan => _useVulkan;
  bool? get useMetal => _useMetal;
  bool? get useRocm => _useRocm;
  bool get flashAttentionEnabled => _flashAttentionEnabled;
  bool get mlockEnabled => _mlockEnabled;
  int get blasBatchSize => _blasBatchSize;
  int get gpuId => _gpuId;
  int get gpuLayers => _gpuLayers;

  void load() {
    hf
      ..initializeBase(prefs, notify)
      ..load();
    _backendType = prefs?.getString(k('backend_type')) ?? 'kobold';
    _remoteApiKey = prefs?.getString(k('remote_api_key')) ?? '';
    _remoteApiUrl = prefs?.getString(k('remote_api_url')) ?? 'https://openrouter.ai/api/v1';
    _remoteModelName = prefs?.getString(k('remote_model_name')) ?? '';
    _remoteApiKeys = RemoteApiKeyVault.decode(prefs?.getString(k('remote_api_keys')));
    _remoteApiModels = RemoteModelMemory.decode(prefs?.getString(k('remote_api_models')));
    final beforeKey = _remoteApiKey;
    final beforeVault = _remoteApiKeys.encode();
    _remoteApiKey = applyLegacySharedRemoteApiKey(vault: _remoteApiKeys, activeUrl: _remoteApiUrl, sharedKey: _remoteApiKey);
    if (_remoteApiKey != beforeKey || _remoteApiKeys.encode() != beforeVault) {
      prefs?.setString(k('remote_api_key'), _remoteApiKey);
      prefs?.setString(k('remote_api_keys'), _remoteApiKeys.encode());
    }
    final modelSlot = _modelSlot();
    if (modelSlot.isNotEmpty) {
      if (_remoteModelName.isNotEmpty) {
        // The saved live selection is authoritative. A stale per-slot memory
        // from an older run must never silently replace it on the next switch.
        _remoteApiModels.pick(modelSlot, _remoteModelName);
        prefs?.setString(k('remote_api_models'), _remoteApiModels.encode());
      } else {
        final remembered = _remoteApiModels.modelFor(modelSlot);
        if (remembered.isNotEmpty) {
          _remoteModelName = remembered;
          prefs?.setString(k('remote_model_name'), remembered);
        }
      }
    }
    _reasoningEnabled = prefs?.getBool(k('reasoning_enabled')) ?? false;
    _reasoningEffort = prefs?.getString(k('reasoning_effort')) ?? 'medium';
    _koboldThinkingModel = prefs?.getBool(k('kobold_thinking_model')) ?? false;

    _autostartBackend = prefs?.getBool(k('autostart_backend')) ?? _autostartBackend;
    _autostartOnChatOpen = prefs?.getBool(k('autostart_on_chat_open')) ?? _autostartOnChatOpen;

    if (_backendType == 'pseudoRemote') {
      _backendType = 'kobold';
      prefs?.setString(k('backend_type'), 'kobold');
      if (prefs?.getBool(k('autostart_pseudo_remote')) ?? false) {
        _autostartBackend = true;
        prefs?.setBool(k('autostart_backend'), true);
      }
    }
    prefs?.remove(k('autostart_pseudo_remote'));

    _lastUsedModelPath = prefs?.getString(k('last_used_model_path'));
    _activeKcppsPath = prefs?.getString(k('active_kcpps_path'));

    final parsed = PresetSettings.parseKcppsFile(_activeKcppsPath);
    _kcppsHasModel = _kcppsModelPathOf(parsed) != null;

    _backendChoiceDone = prefs?.getBool(k('backend_choice_done')) ?? false;

    _useRocm = prefs?.getBool(k('use_rocm')) == true ? true : null;
    _useCublas = _useVulkan = _useMetal = null;
    for (final key in ['use_cublas', 'use_vulkan', 'use_metal', 'use_rocm']) {
      if (key != 'use_rocm' || _useRocm == null) prefs?.remove(k(key));
    }
    _flashAttentionEnabled = prefs?.getBool(k('flash_attention_enabled')) ?? _flashAttentionEnabled;
    _mlockEnabled = prefs?.getBool(k('mlock_enabled')) ?? _mlockEnabled;
    prefs?.remove(k('context_shift_enabled'));
    _blasBatchSize = prefs?.getInt(k('blas_batch_size')) ?? _blasBatchSize;
    _gpuId = prefs?.getInt(k('gpu_id')) ?? _gpuId;
    _gpuLayers = prefs?.getInt(k('gpu_layers')) ?? _gpuLayers;
    loadChatContext(_contextOf(parsed));
    loadWorkerBackend();
    loadKoboldLaunch();
  }

  Future<void> setRemoteApiKeyFor(String url, String value) async {
    if (value == bearerOverlay?.call(url)) return;
    _remoteApiKeys.put(url, value);
    if (normalizeRemoteApiUrl(url) == normalizeRemoteApiUrl(_remoteApiUrl)) {
      _remoteApiKey = value;
      await prefs?.setString(k('remote_api_key'), value);
    }
    await _persistRemoteApiKeys();
    notify();
  }

  String _modelSlot() => remoteModelSlot(backend: _backendType, url: _remoteApiUrl);

  Future<void> _persistRemoteApiModels() async {
    await prefs?.setString(k('remote_api_models'), _remoteApiModels.encode());
  }

  Future<void> _restoreLiveRemoteModel() async {
    _remoteModelName = _remoteApiModels.modelFor(_modelSlot());
    await prefs?.setString(k('remote_model_name'), _remoteModelName);
  }

  Future<void> setBackendType(String value) async {
    if (value != _backendType) {
      _remoteApiModels.park(_modelSlot(), _remoteModelName);
      _backendType = value;
      await _restoreLiveRemoteModel();
      await _persistRemoteApiModels();
    } else {
      _backendType = value;
    }
    await prefs?.setString(k('backend_type'), value);
    notify();
  }

  bool get backendChoiceDone => _backendChoiceDone;

  Future<void> setBackendChoiceDone(bool value) async {
    _backendChoiceDone = value;
    await prefs?.setBool(k('backend_choice_done'), value);
    notify();
  }

  Future<void> setRemoteApiKey(String value) async {
    if (value == bearerOverlay?.call(_remoteApiUrl)) return;
    _remoteApiKey = value;
    _remoteApiKeys.put(_remoteApiUrl, value);
    await prefs?.setString(k('remote_api_key'), value);
    await _persistRemoteApiKeys();
    notify();
  }

  Future<void> setRemoteApiUrl(String value) async {
    if (_remoteApiKey.isNotEmpty && remoteApiKeyBelongsToUrl(_remoteApiKey, _remoteApiUrl)) {
      _remoteApiKeys.put(_remoteApiUrl, _remoteApiKey);
    }
    final previousSlot = _modelSlot();
    _remoteApiModels.park(previousSlot, _remoteModelName);
    _remoteApiUrl = value;
    _remoteApiKey = _remoteApiKeys.keyFor(value);
    await prefs?.setString(k('remote_api_url'), value);
    await prefs?.setString(k('remote_api_key'), _remoteApiKey);
    await _persistRemoteApiKeys();
    if (previousSlot != _modelSlot()) await _restoreLiveRemoteModel();
    await _persistRemoteApiModels();
    notify();
  }

  Future<void> _persistRemoteApiKeys() async {
    await prefs?.setString(k('remote_api_keys'), _remoteApiKeys.encode());
  }

  Future<void> setRemoteModelName(String value) async {
    _remoteModelName = value;
    _remoteApiModels.pick(_modelSlot(), value);
    await prefs?.setString(k('remote_model_name'), value);
    await _persistRemoteApiModels();
    notify();
  }

  Future<void> setReasoningEnabled(bool value) async {
    _reasoningEnabled = value;
    await prefs?.setBool(k('reasoning_enabled'), value);
    notify();
  }

  Future<void> setReasoningEffort(String value) async {
    _reasoningEffort = value;
    await prefs?.setString(k('reasoning_effort'), value);
    notify();
  }

  Future<void> setKoboldThinkingModel(bool value) async {
    _koboldThinkingModel = value;
    await prefs?.setBool(k('kobold_thinking_model'), value);
    notify();
  }

  Future<void> setAutostartBackend(bool value) async {
    _autostartBackend = value;
    await prefs?.setBool(k('autostart_backend'), value);
    notify();
  }

  Future<void> setAutostartOnChatOpen(bool value) async {
    _autostartOnChatOpen = value;
    await prefs?.setBool(k('autostart_on_chat_open'), value);
    notify();
  }

  Future<void> setLastUsedModelPath(String? value) async {
    _lastUsedModelPath = value;
    if (value != null) {
      await prefs?.setString(k('last_used_model_path'), value);
    } else {
      await prefs?.remove(k('last_used_model_path'));
    }
    notify();
  }

  Future<void> setActiveKcppsPath(String? value) async {
    final hadPreset = _activeKcppsPath?.trim().isNotEmpty ?? false;
    _activeKcppsPath = value;
    final parsed = PresetSettings.parseKcppsFile(value);
    _kcppsHasModel = _kcppsModelPathOf(parsed) != null;
    await followPresetContext(hadPreset: hadPreset, hasPreset: value?.trim().isNotEmpty ?? false, presetContext: _contextOf(parsed));
    if (value != null) {
      await prefs?.setString(k('active_kcpps_path'), value);
    } else {
      await prefs?.remove(k('active_kcpps_path'));
    }
    notify();
  }

  Future<void> setUseCublas(bool? value) async {
    _useCublas = value;
    if (value != null) {
      await prefs?.setBool(k('use_cublas'), value);
    } else {
      await prefs?.remove(k('use_cublas'));
    }
    notify();
  }

  Future<void> setUseVulkan(bool? value) async {
    _useVulkan = value;
    if (value != null) {
      await prefs?.setBool(k('use_vulkan'), value);
    } else {
      await prefs?.remove(k('use_vulkan'));
    }
    notify();
  }

  Future<void> setUseMetal(bool? value) async {
    _useMetal = value;
    if (value != null) {
      await prefs?.setBool(k('use_metal'), value);
    } else {
      await prefs?.remove(k('use_metal'));
    }
    notify();
  }

  Future<void> setUseRocm(bool? value) async {
    _useRocm = value;
    if (value != null) {
      await prefs?.setBool(k('use_rocm'), value);
    } else {
      await prefs?.remove(k('use_rocm'));
    }
    notify();
  }

  Future<void> setFlashAttentionEnabled(bool value) async {
    _flashAttentionEnabled = value;
    await prefs?.setBool(k('flash_attention_enabled'), value);
    if (value) await retryRocmFlashAttention();
    notify();
  }

  Future<void> setMlockEnabled(bool value) async {
    _mlockEnabled = value;
    await prefs?.setBool(k('mlock_enabled'), value);
    notify();
  }

  Future<void> setBlasBatchSize(int value) async {
    _blasBatchSize = value;
    await prefs?.setInt(k('blas_batch_size'), value);
    notify();
  }

  Future<void> setGpuId(int value) async {
    _gpuId = value;
    await prefs?.setInt(k('gpu_id'), value);
    notify();
  }

  Future<void> setGpuLayers(int value) async {
    _gpuLayers = value;
    await prefs?.setInt(k('gpu_layers'), value);
    notify();
  }

  static int? _contextOf(Map<String, dynamic>? preset) {
    final context = preset?['contextsize'];
    return context is int ? context : null;
  }
}
