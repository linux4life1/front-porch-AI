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

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:path/path.dart' as p;

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/storage/settings/remote_api_key_vault.dart';
import 'package:front_porch_ai/services/storage/settings/remote_provider.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';

import 'package:front_porch_ai/ui/theme/app_colors.dart';
import 'package:front_porch_ai/ui/dialogs/dialogs.dart';

import 'package:front_porch_ai/ui/pages/settings_page/settings_page.dart';
import 'package:front_porch_ai/ui/settings/tabs/tabs.dart';
import 'package:front_porch_ai/utils/utils.dart';

export 'package:front_porch_ai/ui/pages/settings_page/settings_page.dart' show parseWebServerPort;

String modelListApiUrl(BackendType backend, String remoteApiUrl) => backend == BackendType.omlx ? 'http://localhost:8000/v1' : remoteApiUrl;

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  double? _dragCallBuffer;
  final _apiController = TextEditingController();
  final _remoteApiUrlController = TextEditingController();
  final _remoteApiKeyController = TextEditingController();
  String? _selectedModelPath;
  final TextEditingController _systemPromptController = TextEditingController();
  final TextEditingController _bannedPhrasesController = TextEditingController();

  List<RemoteModelInfo> _availableModels = [];
  String? _availableModelsKey;
  String? _lastAutoFetchKey;

  static List<RemoteModelInfo>? _modelsCache;
  static String? _modelsCacheKey;

  final _webServerPortDraft = WebServerPortDraft();

  final _launchModelExists = PathExistsMemo();
  final _kcppsModelExists = PathExistsMemo();
  bool _advancedLaunchExpanded = false;

  List<File> _localPresets = [];

  @override
  void initState() {
    super.initState();
    _apiController.text = Provider.of<KoboldService>(context, listen: false).baseUrl;
    _systemPromptController.text = Provider.of<StorageService>(context, listen: false).generationSettings.systemPrompt;
    _bannedPhrasesController.text = Provider.of<StorageService>(context, listen: false).realismSettings.bannedPhrases.join('\n');
    _remoteApiUrlController.text = Provider.of<StorageService>(context, listen: false).backendSettings.remoteApiUrl;
    _remoteApiKeyController.text = typedRemoteApiKey(Provider.of<StorageService>(context, listen: false).backendSettings);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _autoFetchModels();

      _scanLocalPresets();
    });
  }

  void _scanLocalPresets() {
    final storage = Provider.of<StorageService>(context, listen: false);
    final files = kcppsPresetFiles(storage.binDir.path);
    setState(() {
      _localPresets = files;
    });
  }

  void _autoFetchModels() async {
    final storage = Provider.of<StorageService>(context, listen: false);
    final activeBackend = Provider.of<LLMProvider>(context, listen: false).activeBackend;
    final apiUrl = modelListApiUrl(activeBackend, storage.backendSettings.remoteApiUrl);
    final hostKey = '${activeBackend.name}|$apiUrl';
    _lastAutoFetchKey = hostKey;
    if (_availableModelsKey != hostKey && _availableModels.isNotEmpty) {
      setState(() {
        _availableModels = [];
        _availableModelsKey = hostKey;
      });
    }
    if (activeBackend == BackendType.kobold || apiUrl.isEmpty) return; // Local or no API URL configured
    final apiKey = storage.backendSettings.remoteApiKeyFor(apiUrl);
    if (apiKey.isEmpty && !isLocalRemoteUrl(apiUrl) && !remoteApiUrlIsTrustedRouter(apiUrl)) {
      return; // no API configured
    }

    if (_modelsCache != null && _modelsCacheKey == apiUrl) {
      setState(() {
        _availableModels = _modelsCache!;
        _availableModelsKey = hostKey;
      });
    }

    final openRouter = Provider.of<OpenRouterService>(context, listen: false);
    try {
      final models = await openRouter.fetchAvailableModels(apiUrl: apiUrl, apiKey: apiKey);
      if (!mounted) return;
      final liveBackend = Provider.of<LLMProvider>(context, listen: false).activeBackend;
      final liveKey = '${liveBackend.name}|${modelListApiUrl(liveBackend, storage.backendSettings.remoteApiUrl)}';
      if (models.isNotEmpty && liveKey == hostKey) {
        _modelsCache = models;
        _modelsCacheKey = apiUrl;
        setState(() {
          _availableModels = models;
          _availableModelsKey = hostKey;
        });
      }
    } catch (_) {
      /* no-op */
    }
  }

  void _reloadChatIfRunning() {
    final llm = context.read<LLMProvider>();
    if (!llm.koboldService.isProcessRunning) return;
    final messenger = ScaffoldMessenger.of(context);
    unawaited(
      llm
          .reloadChatKobold()
          .then((result) {
            final words = result?.message;
            if (words != null) {
              messenger.showSnackBar(SnackBar(content: Text(words)));
            }
            if (result?.refusal != null && mounted) {
              setState(() => _selectedModelPath = null);
            }
          })
          .catchError((Object e) => debugPrint('[Settings] chat reload failed: $e')),
    );
  }

  void _openDatabaseCleanup(BuildContext context) {
    showDialog(context: context, builder: (_) => const DatabaseCleanupDialog());
  }

  @override
  void dispose() {
    _apiController.dispose();
    _remoteApiUrlController.dispose();
    _remoteApiKeyController.dispose();
    _bannedPhrasesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Stack(
      children: [
        DefaultTabController(
          length: 7,
          child: Scaffold(
            backgroundColor: AppColors.backgroundOf(context).withValues(alpha: 0),
            appBar: AppBar(
              title: Text('Settings', style: theme.textTheme.titleLarge),
              backgroundColor: AppColors.backgroundOf(context).withValues(alpha: 0),
              elevation: 0,
              iconTheme: theme.iconTheme,
              bottom: TabBar(
                labelColor: AppColors.textPrimary(context),
                unselectedLabelColor: AppColors.textSecondary(context),
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                overlayColor: WidgetStateProperty.all(AppColors.surfaceOf(context).withValues(alpha: 0)),
                splashFactory: NoSplash.splashFactory,
                tabs: const [
                  Tab(text: 'General'),
                  Tab(text: 'Appearance'),
                  Tab(text: 'Porch Life'),
                  Tab(text: 'Generation'),
                  Tab(text: 'Voice & Media'),
                  Tab(text: 'Backend'),
                  Tab(text: 'Advanced'),
                ],
              ),
            ),
            body: Material(
              type: MaterialType.transparency,
              child: TabBarView(
                children: [
                  GeneralTab(systemPromptController: _systemPromptController),
                  const AppearanceTab(),
                  const PorchLifeTab(),
                  GenerationTab(bannedPhrasesController: _bannedPhrasesController),
                  VoiceMediaTab(
                    dragCallBuffer: _dragCallBuffer,
                    onDragCallBufferChanged: (v) => setState(() => _dragCallBuffer = v),
                    availableModels: _availableModels,
                  ),
                  Builder(builder: (context) => _backendTab()),
                  Builder(
                    builder: (context) => SettingsAdvancedTab(
                      onPickStoragePath: () => pickStoragePath(this.context),
                      portDraft: _webServerPortDraft,
                      launchExpanded: _advancedLaunchExpanded,
                      onToggleLaunchExpanded: () => setState(() => _advancedLaunchExpanded = !_advancedLaunchExpanded),
                      launchModelExists: _launchModelExists.of,
                      onRocmChanged: () => setState(() {}),
                      onScanAndClean: _openDatabaseCleanup,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Consumer<ExpressionClassifierService>(
          builder: (context, expressionService, _) {
            if (!expressionService.isDownloading) {
              return const SizedBox.shrink();
            }
            return OnnxDownloadOverlay(classifierService: expressionService);
          },
        ),
      ],
    );
  }

  Widget _backendTab() {
    final storageService = Provider.of<StorageService>(context);
    final modelManager = Provider.of<ModelManager>(context);
    final llmProvider = Provider.of<LLMProvider>(context);
    final currentApiUrl = modelListApiUrl(llmProvider.activeBackend, storageService.backendSettings.remoteApiUrl);
    final currentHostKey = '${llmProvider.activeBackend.name}|$currentApiUrl';
    if (_lastAutoFetchKey != null && _lastAutoFetchKey != currentHostKey) {
      _lastAutoFetchKey = currentHostKey;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _autoFetchModels();
      });
    }
    final modelsForHost = _availableModelsKey == currentHostKey ? _availableModels : const <RemoteModelInfo>[];

    final kcppsModelExists = _kcppsModelExists.of(storageService.backendSettings.kcppsModelPath);
    if (_selectedModelPath == null && modelManager.models.isNotEmpty && !(storageService.backendSettings.kcppsHasModel && kcppsModelExists)) {
      _selectedModelPath = modelListStart(modelManager.models, storageService.backendSettings.lastUsedModelPath);
    }
    return BackendTab(
      apiUrlController: _remoteApiUrlController,
      apiKeyController: _remoteApiKeyController,
      availableModels: modelsForHost,
      onModelsFetched: (m) => setState(() {
        _availableModels = m;
        _availableModelsKey = currentHostKey;
        _modelsCache = m;
        _modelsCacheKey = currentApiUrl;
      }),
      selectedModelPath: _selectedModelPath,
      localPresets: _localPresets,
      onModelSelected: (val) {
        if (val == null) {
          setState(() {
            _selectedModelPath = null;
          });
        } else {
          setState(() {
            _selectedModelPath = val;
          });
          selectKoboldModel(storageService, val).then((_) => _reloadChatIfRunning());
        }
      },
      onVisionChanged: () => setState(() {}),
      onScanPresets: _scanLocalPresets,
      onKcppsChanged: (val) async {
        final model = await chooseKoboldPreset(storageService, val);
        if (!mounted) return;
        if (val != null && model != null) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Preset saved for model: ${p.basename(model)}')));
        }
        _reloadChatIfRunning();
        if (val != null && storageService.backendSettings.kcppsHasModel && _kcppsModelExists.of(storageService.backendSettings.kcppsModelPath)) {
          setState(() {
            _selectedModelPath = null;
          });
        }
      },
      onKcppsExternalClear: () async {
        await chooseKoboldPreset(storageService, null);
        if (!mounted) return;
        _reloadChatIfRunning();
      },
      onKcppsBrowsePicked: (path) async {
        await chooseKoboldPreset(storageService, path);
        if (!mounted) return;
        _scanLocalPresets();
        _reloadChatIfRunning();
        if (storageService.backendSettings.kcppsHasModel && _kcppsModelExists.of(storageService.backendSettings.kcppsModelPath)) {
          setState(() {
            _selectedModelPath = null;
          });
        }
      },
      onKcppsModelStatusChanged: (_) {
        setState(() {});
      },
      onGenerateKcppsDone: () {
        _scanLocalPresets();
        setState(() {});
      },
      onToggleBackend: () => toggleManagedBackend(context, pickedModel: () => _selectedModelPath),
      kcppsModelExists: kcppsModelExists,
    );
  }
}
