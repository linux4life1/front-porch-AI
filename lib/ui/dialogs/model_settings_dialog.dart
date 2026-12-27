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
import 'package:front_porch_ai/ui/waifu/waifu_member_model_body.dart';
import 'package:front_porch_ai/services/storage/settings/remote_provider.dart';
import 'package:front_porch_ai/utils/utils.dart';

class ModelSettingsDialog extends StatefulWidget {
  const ModelSettingsDialog({super.key, this.team});

  /// When set, the dialog grows a team top bar — a Shared tab plus one per
  /// teammate — each configuring that character's role, backend lane and model.
  /// Left null (chat sidebar, error snackbar) it is the plain global dialog.
  final WaifuTeamScope? team;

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

  /// null = the Shared tab; otherwise a roster slot being configured.
  int? _tab;
  bool _globalReady = false;

  @override
  void initState() {
    super.initState();
    _tab = widget.team?.initialSlot;
    if (_tab == null) _prepareGlobal();
  }

  /// Populate the global-backend controllers. Skipped when the dialog opens on
  /// a teammate tab, so that view needs none of the app's backend providers;
  /// the Shared tab calls this if the user switches to it.
  void _prepareGlobal() {
    if (_globalReady) return;
    _globalReady = true;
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

  /// Shared + one chip per teammate; tapping switches the body below.
  Widget _teamTopBar(WaifuTeamScope team) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        ChoiceChip(
          selected: _tab == null,
          label: const Text('Shared'),
          onSelected: (_) => setState(() => _tab = null),
        ),
        for (final slot in team.session.roster)
          ChoiceChip(
            selected: _tab == slot,
            label: Text(team.session.member(slot).name),
            onSelected: (_) => setState(() => _tab = slot),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final team = widget.team;
    // A teammate's role/model needs none of the global backend providers, so
    // render that tab before touching them; it also keeps the member view
    // usable in isolation.
    if (team != null && _tab != null) {
      final slot = _tab!;
      return _shell(
        context,
        team: team,
        body: [
          Flexible(
            child: WaifuMemberModelBody(
              key: ValueKey(slot),
              session: team.session,
              slot: slot,
              onChanged: team.onChanged,
            ),
          ),
        ],
      );
    }

    _prepareGlobal();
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

    return _shell(
      context,
      team: team,
      body: [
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
    );
  }

  /// Shared dialog shell: title row, the team top bar when scoped to a team,
  /// then [body]. [body] widgets are spread into the same Column so a Flexible
  /// stays a direct child and keeps the global layout's bounded height.
  Widget _shell(
    BuildContext context, {
    required WaifuTeamScope? team,
    required List<Widget> body,
  }) {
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
            if (team != null) ...[
              _teamTopBar(team),
              const SizedBox(height: 16),
            ],
            ...body,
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
