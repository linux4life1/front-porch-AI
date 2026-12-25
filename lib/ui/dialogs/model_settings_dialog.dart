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

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/widgets/gen_presets/gen_presets.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';

import 'package:front_porch_ai/ui/theme/app_colors.dart';
import 'package:front_porch_ai/ui/settings/widgets/widgets.dart';
import 'package:front_porch_ai/ui/settings/tabs/backend/backend.dart';
import 'package:front_porch_ai/ui/dialogs/model_settings/model_settings.dart';
import 'package:front_porch_ai/ui/waifu/waifu_member_model_dialog.dart';
import 'package:front_porch_ai/services/storage/settings/remote_provider.dart';
import 'package:front_porch_ai/utils/utils.dart';

class ModelSettingsDialog extends StatefulWidget {
  const ModelSettingsDialog({super.key, this.member});

  /// When set, the dialog configures this teammate (role, backend lane and
  /// model) instead of the workspace's shared model settings.
  final WaifuMemberScope? member;

  @override
  State<ModelSettingsDialog> createState() => _ModelSettingsDialogState();
}

class _ModelSettingsDialogState extends State<ModelSettingsDialog> {
  final _gpuLayersController = TextEditingController(text: '0');
  final _contextSizeController = TextEditingController(text: '');
  String? _selectedModelPath;

  String? _contextPreset;

  final _apiUrlController = TextEditingController();
  final _apiKeyController = TextEditingController();
  final _modelNameController = TextEditingController();
  String? _connectionStatus;
  bool _isTesting = false;
  bool _showKeyEditor = false;
  bool _xaiKeyOpen = false;

  List<File> _localPresets = [];
  final _kcppsModelExists = PathExistsMemo();

  @override
  void initState() {
    super.initState();
    final storage = Provider.of<StorageService>(context, listen: false);
    _selectedModelPath = storage.backendSettings.lastUsedModelPath;
    _gpuLayersController.text = storage.backendSettings.gpuLayers.toString();
    _contextSizeController.text = storage.backendSettings.contextSize
        .toString();
    _contextPreset = storage.backendSettings.activeKcppsPath;
    _apiUrlController.text = storage.backendSettings.remoteApiUrl;
    _apiKeyController.text = typedRemoteApiKey(storage.backendSettings);
    _modelNameController.text = storage.backendSettings.remoteModelName;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scanLocalPresets();
    });
  }

  void _scanLocalPresets() {
    final storage = Provider.of<StorageService>(context, listen: false);
    setState(() {
      _localPresets = kcppsPresetFiles(storage.binDir.path);
    });
  }

  Future<void> _choosePreset(String? path) async {
    final storage = Provider.of<StorageService>(context, listen: false);
    await chooseKoboldPreset(storage, path);
    if (!mounted) return;
    if (path != null &&
        storage.backendSettings.kcppsHasModel &&
        _kcppsModelExists.of(storage.backendSettings.kcppsModelPath)) {
      setState(() {
        _selectedModelPath = null;
      });
    }
  }

  Future<void> _browsePicked(String path) async {
    await _choosePreset(path);
    if (mounted) _scanLocalPresets();
  }

  Future<void> _restartBackend() =>
      restartKoboldBackend(context, pickedModel: () => _selectedModelPath);

  void _saveRemoteSettings({bool snackbar = false}) {
    final storage = Provider.of<StorageService>(context, listen: false);
    final llmProvider = Provider.of<LLMProvider>(context, listen: false);
    saveRemoteApiSettings(
      storage,
      activeBackend: llmProvider.activeBackend,
      apiUrl: _apiUrlController.text,
      apiKey: _apiKeyController.text,
      modelName: _modelNameController.text,
    );
    if (snackbar) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('API settings saved.')));
    }
  }

  String _probeKeyFor(String apiUrl) => remoteProbeKey(
    Provider.of<StorageService>(context, listen: false),
    typedKey: _apiKeyController.text,
    apiUrl: apiUrl,
  );

  Future<void> _testConnection() async {
    setState(() {
      _isTesting = true;
      _connectionStatus = null;
    });
    _saveRemoteSettings();
    final openRouter = Provider.of<OpenRouterService>(context, listen: false);
    final llmProvider = Provider.of<LLMProvider>(context, listen: false);
    final apiUrl = remoteProbeUrl(
      llmProvider.activeBackend,
      _apiUrlController.text,
    );
    final result = await openRouter.testConnection(
      apiUrl: apiUrl,
      apiKey: _probeKeyFor(apiUrl),
    );
    if (mounted) {
      setState(() {
        _isTesting = false;
        _connectionStatus = result;
      });
    }
  }

  Future<void> _showModelPicker() async {
    final llmProvider = Provider.of<LLMProvider>(context, listen: false);
    final apiUrl = remoteProbeUrl(
      llmProvider.activeBackend,
      _apiUrlController.text,
    );
    final selected = await pickRemoteModel(
      context,
      apiUrl: apiUrl,
      apiKey: _probeKeyFor(apiUrl),
      currentModel: _modelNameController.text,
    );
    if (selected != null && mounted) {
      setState(() {
        _modelNameController.text = selected;
      });
      _saveRemoteSettings();
    }
  }

  @override
  void dispose() {
    _gpuLayersController.dispose();
    _contextSizeController.dispose();
    _apiUrlController.dispose();
    _apiKeyController.dispose();
    _modelNameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final member = widget.member;
    if (member != null) return WaifuMemberModelDialog(scope: member);
    final llmProvider = Provider.of<LLMProvider>(context);
    final storage = Provider.of<StorageService>(context);
    final backend = llmProvider.activeBackend;
    final providerKind = resolveRemoteProviderKind(
      backendType: switch (backend) {
        BackendType.kobold => 'kobold',
        BackendType.omlx => 'omlx',
        BackendType.openRouter => 'openRouter',
      },
      url: storage.backendSettings.remoteApiUrl,
    );

    return Dialog(
      backgroundColor: AppColors.surfaceOf(context),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        width: 540,
        constraints: const BoxConstraints(maxHeight: 680),
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Model Settings',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary(context),
                  ),
                ),
                IconButton(
                  icon: Icon(
                    Icons.close,
                    color: AppColors.textSecondary(context),
                  ),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 16),

            RemoteProviderBar(
              selected: providerKind,
              showOmlx: Platform.isMacOS,
              onSelected: (kind) async {
                await applyRemoteProvider(
                  kind: kind,
                  storage: storage,
                  llm: llmProvider,
                  urlController: _apiUrlController,
                  keyController: _apiKeyController,
                  modelController: _modelNameController,
                );
                if (!mounted) return;
                setState(() {
                  _showKeyEditor = false;
                  _connectionStatus = null;
                });
              },
            ),
            const SizedBox(height: 16),

            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    backend == BackendType.kobold
                        ? _localSettings()
                        : _remoteSettings(isOmLx: backend == BackendType.omlx),
                    const ModelGenPresetPicker(
                      padding: EdgeInsets.only(top: 12, bottom: 12),
                    ),
                    WorkerBackendSection(
                      kcppsPresets: _localPresets,
                      compact: true,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _localSettings() {
    final storage = Provider.of<StorageService>(context);
    final modelManager = Provider.of<ModelManager>(context);
    final hardwareService = Provider.of<HardwareService>(context);
    final koboldService = Provider.of<KoboldService>(context);
    final kcppsModelExists =
        storage.backendSettings.kcppsHasModel &&
        _kcppsModelExists.of(storage.backendSettings.kcppsModelPath);
    if (_selectedModelPath == null &&
        modelManager.models.isNotEmpty &&
        !kcppsModelExists) {
      _selectedModelPath = modelListStart(
        modelManager.models,
        storage.backendSettings.lastUsedModelPath,
      );
    }
    final activePreset = storage.backendSettings.activeKcppsPath;
    if (activePreset != _contextPreset) {
      _contextPreset = activePreset;
      _contextSizeController.text = storage.backendSettings.contextSize
          .toString();
    }

    return LocalBackendSettings(
      storage: storage,
      models: modelManager.models,
      selectedModelPath: _selectedModelPath,
      showManagedByKcpps:
          storage.backendSettings.kcppsHasModel && kcppsModelExists,
      hardware: hardwareService,
      koboldRunning: koboldService.isRunning,
      localPresets: _localPresets,
      gpuLayersController: _gpuLayersController,
      contextSizeController: _contextSizeController,
      onModelChanged: (val) {
        if (val == null) {
          setState(() {
            _selectedModelPath = null;
          });
        } else {
          setState(() {
            _selectedModelPath = val;
          });
          selectKoboldModel(storage, val);
        }
      },
      onChoosePreset: _choosePreset,
      onBrowsePicked: _browsePicked,
      onRefresh: () => setState(() {}),
      onRestart: _restartBackend,
    );
  }

  Widget _remoteSettings({bool isOmLx = false}) {
    return RemoteBackendSettings(
      isOmLx: isOmLx,
      apiUrlController: _apiUrlController,
      apiKeyController: _apiKeyController,
      modelName: _modelNameController.text,
      showKeyEditor: _showKeyEditor,
      xaiKeyOpen: _xaiKeyOpen,
      connectionStatus: _connectionStatus,
      isTesting: _isTesting,
      onSave: _saveRemoteSettings,
      onKeySubmitted: () {
        _saveRemoteSettings();
        setState(() => _showKeyEditor = false);
      },
      onOpenXaiKey: () => setState(() => _xaiKeyOpen = true),
      onEditKey: () => setState(() => _showKeyEditor = true),
      onPickModel: () => _showModelPicker(),
      onTest: _testConnection,
    );
  }
}
