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

import 'tts/zonos_model_pack.dart';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/app_version.dart';

import 'desktop_spell_check_service.dart';
import 'kobold/kobold_preset_link_repair.dart';
import 'reasoning_effort_store.dart';
import 'gen_presets/gen_preset_follower.dart';
import 'storage/storage.dart';

class StorageService extends ChangeNotifier {
  final Completer<void> _initCompleter = Completer<void>();
  Future<void> get initialized => _initCompleter.future;

  bool rootDirectoriesUnavailable = false;

  SharedPreferences? _prefs;
  String? _rootPath;
  String? _customModelsPath;
  Directory? _binDir;

  late final GenerationSettings _generationSettings = GenerationSettings();
  late final BackendSettings _backendSettings = BackendSettings()..engineFolder = () => binDir.path;
  late final AppearanceSettings _appearance = AppearanceSettings();
  late final UiSettings _uiSettings = UiSettings(_appearance);
  late final TtsSettings _ttsSettings = TtsSettings();
  late final SttSettings _sttSettings = SttSettings();
  late final ImageGenSettings _imageGenSettings = ImageGenSettings();
  late final ExpressionSettings _expressionSettings = ExpressionSettings();
  late final WebServerSettings _webServerSettings = WebServerSettings();
  late final RealismSettings _realismSettings = RealismSettings();
  late final WebSearchSettings _webSearchSettings = WebSearchSettings();
  late final MemorySettings _memorySettings = MemorySettings();
  late final PresetSettings _presetSettings = PresetSettings();
  late final LorebookSettings _lorebookSettings = LorebookSettings();
  late final ToolVerdictSettings _toolVerdictSettings = ToolVerdictSettings();
  late final GenPresetSettings _genPresets = GenPresetSettings();
  late final GenPresetFollower _genPresetFollower = GenPresetFollower(generation: _generationSettings, backend: _backendSettings, presets: _genPresets);

  AppDirectories get directories => AppDirectories(rootPath: _rootPath, customModelsPath: _customModelsPath);

  final rootRelocation = RootRelocationGate();

  String? get rootPath => _rootPath;
  String? get customModelsPath => _customModelsPath;
  Directory get binDir => _binDir ?? Directory(_rootPath ?? '');
  Directory get modelsDir => directories.modelsDir;
  Directory get chatsDir => directories.chatsDir;
  Directory get worldsDir => directories.worldsDir;
  Directory get toolsDir => directories.toolsDir;
  Directory get skillsDir => directories.skillsDir;

  Directory get charactersDir => directories.charactersDir;

  Directory get groupsDir => directories.groupsDir;

  File resolveCharacterImage(String imagePath) => directories.resolveCharacterImage(imagePath);

  Directory characterAvatarDir(String characterName) => directories.characterAvatarDir(characterName);

  Directory characterBaseDir(String characterName) => directories.characterBaseDir(characterName);

  Directory get customBackgroundDir => directories.customBackgroundDir;
  Directory get audioDir => directories.audioDir;

  Directory get webThumbnailCacheDir => directories.webThumbnailCacheDir;
  Directory get stoopAssetCacheDir => directories.stoopAssetCacheDir;

  GenerationSettings get generationSettings => _generationSettings;
  BackendSettings get backendSettings => _backendSettings;
  UiSettings get uiSettings => _uiSettings;
  AppearanceSettings get appearance => _appearance;
  TtsSettings get ttsSettings => _ttsSettings;
  SttSettings get sttSettings => _sttSettings;
  ImageGenSettings get imageGenSettings => _imageGenSettings;
  ExpressionSettings get expressionSettings => _expressionSettings;
  WebServerSettings get webServerSettings => _webServerSettings;
  RealismSettings get realismSettings => _realismSettings;
  WebSearchSettings get webSearchSettings => _webSearchSettings;
  MemorySettings get memorySettings => _memorySettings;
  PresetSettings get presetSettings => _presetSettings;
  LorebookSettings get lorebookSettings => _lorebookSettings;
  ToolVerdictSettings get toolVerdictSettings => _toolVerdictSettings;
  GenPresetSettings get genPresets => _genPresets;

  GenPresetFollower get genPresetFollower => _genPresetFollower;

  String get spellCheckLanguage => DesktopSpellCheckService.activeLanguage;

  Future<void> setSpellCheckLanguage(String v) async {
    if (DesktopSpellCheckService.activeLanguage == v) return;
    DesktopSpellCheckService.activeLanguage = v;
    await _prefs?.setString(_k('spell_check_language'), v);
    notifyListeners();
  }

  Future<void> setCustomModelsPath(String? v) async {
    final normalized = (v != null && v.isNotEmpty) ? v : null;
    if (_customModelsPath == normalized) return;
    _customModelsPath = normalized;
    if (normalized != null) {
      await _prefs?.setString(_k('custom_models_path'), normalized);
    } else {
      await _prefs?.remove(_k('custom_models_path'));
    }
    notifyListeners();
  }

  StorageService({SharedPreferences? bootPrefs}) {
    if (bootPrefs != null) {
      void guarded(void Function() load) {
        try {
          load();
        } catch (e) {
          debugPrint('[Storage] boot settings load failed, defaults kept: $e');
        }
      }

      guarded(
        () => _appearance
          ..initializeBase(bootPrefs, notifyListeners)
          ..load(),
      );
      guarded(
        () => _uiSettings
          ..initializeBase(bootPrefs, notifyListeners)
          ..load(),
      );
    }
    _init();
  }

  StorageService.sandbox(String rootPath) {
    if (rootPath.contains('FrontPorchAI')) {
      throw ArgumentError('StorageService.sandbox refuses a live FrontPorchAI path: $rootPath');
    }
    _prefs = null;
    _rootPath = rootPath;
    _binDir = Directory(path.join(rootPath, 'koboldcpp_bin'));
    for (final dir in [chatsDir, modelsDir, worldsDir, charactersDir, groupsDir, customBackgroundDir, audioDir, toolsDir, skillsDir]) {
      try {
        dir.createSync(recursive: true);
      } catch (e) {
        rootDirectoriesUnavailable = true;
        debugPrint('[Storage] sandbox could not create "${dir.path}" ($e).');
      }
    }
    _generationSettings.initializeBase(null, notifyListeners);
    _backendSettings.initializeBase(null, notifyListeners);
    _appearance.initializeBase(null, notifyListeners);
    _uiSettings.initializeBase(null, notifyListeners);
    _ttsSettings.initializeBase(null, notifyListeners);
    _sttSettings.initializeBase(null, notifyListeners);
    _imageGenSettings.initializeBase(null, notifyListeners);
    _expressionSettings.initializeBase(null, notifyListeners);
    _webServerSettings.initializeBase(null, notifyListeners);
    _realismSettings.initializeBase(null, notifyListeners);
    _webSearchSettings.initializeBase(null, notifyListeners);
    _memorySettings.initializeBase(null, notifyListeners);
    _presetSettings.initializeBase(null, notifyListeners);
    _lorebookSettings.initializeBase(null, notifyListeners);
    _toolVerdictSettings.initializeBase(null, notifyListeners);
    _genPresets.initializeBase(null, notifyListeners);
    _generationSettings.load();
    _backendSettings.load();
    _appearance.load();
    _uiSettings.load();
    _ttsSettings.load();
    _sttSettings.load();
    _imageGenSettings.load();
    _expressionSettings.load();
    _webServerSettings.load();
    _realismSettings.load();
    unawaited(_webSearchSettings.load());
    _memorySettings.load();
    _presetSettings.load();
    _lorebookSettings.load();
    _toolVerdictSettings.load();
    if (!_initCompleter.isCompleted) _initCompleter.complete();
  }

  static String get _rootPathKey => isPreRelease ? 'root_path_beta' : 'root_path';

  static String _k(String key) => isPreRelease ? 'beta_$key' : key;

  Future<void> _init() async {
    _prefs = await SharedPreferences.getInstance();
    final docsDir = await getApplicationDocumentsDirectory();

    String? devOverride;
    if (isPreRelease) {
      devOverride = Platform.environment['FRONT_PORCH_AI_DATA_DIR'];
    }

    final defaultRootName = isPreRelease ? 'FrontPorchAI-Beta' : 'FrontPorchAI';
    final defaultRoot = path.join(docsDir.path, defaultRootName);
    _rootPath = devOverride ?? _prefs?.getString(_rootPathKey) ?? defaultRoot;
    if (devOverride != null) {
      debugPrint('[Storage] Using dev override data directory: $_rootPath');
    }
    _binDir = Directory(path.join(_rootPath!, 'koboldcpp_bin'));

    for (final dir in [chatsDir, modelsDir, worldsDir, toolsDir, skillsDir, charactersDir, groupsDir, customBackgroundDir]) {
      try {
        await dir.create(recursive: true);
      } catch (e) {
        rootDirectoriesUnavailable = true;
        debugPrint(
          '[Storage] ⚠ could not create "${dir.path}" ($e). Staying '
          'on this root anyway — the database is already open here, and '
          'moving would leave every portrait and chat file resolving '
          'somewhere the library\'s rows do not live.',
        );
      }
    }

    unawaited(
      ZonosModelPack.reclaimDownloads(modelsDir).catchError((Object error) {
        debugPrint('[Storage] Voice download cleanup deferred: $error');
      }),
    );
    _generationSettings.initializeBase(_prefs, notifyListeners);
    _backendSettings.initializeBase(_prefs, notifyListeners);
    _appearance.initializeBase(_prefs, notifyListeners);
    _uiSettings.initializeBase(_prefs, notifyListeners);
    _ttsSettings.initializeBase(_prefs, notifyListeners);
    _sttSettings.initializeBase(_prefs, notifyListeners);
    _imageGenSettings.initializeBase(_prefs, notifyListeners);
    _expressionSettings.initializeBase(_prefs, notifyListeners);
    _webServerSettings.initializeBase(_prefs, notifyListeners);
    _realismSettings.initializeBase(_prefs, notifyListeners);
    _webSearchSettings.initializeBase(_prefs, notifyListeners);
    _memorySettings.initializeBase(_prefs, notifyListeners);
    _presetSettings.initializeBase(_prefs, notifyListeners);
    _lorebookSettings.initializeBase(_prefs, notifyListeners);
    _toolVerdictSettings.initializeBase(_prefs, notifyListeners);
    _genPresets.initializeBase(_prefs, notifyListeners);

    try {
      _generationSettings.load();
      _backendSettings.load();
      _appearance.load();
      _uiSettings.load();
      _ttsSettings.load();
      _sttSettings.load();
      _imageGenSettings.load();
      _expressionSettings.load();
      _webServerSettings.load();
      _realismSettings.load();
      await _webSearchSettings.load();
      _memorySettings.load();
      _presetSettings.load();
      _lorebookSettings.load();
      _toolVerdictSettings.load();
      _genPresets.load();
      await repairKoboldPresetLinks(_presetSettings, engineDir: binDir.path);
      attachReasoningEffortMenuStore(_prefs);

      if (!_presetSettings.savedPrompts.any((p) => p['name'] == 'Immersive Roleplay')) {
        await _presetSettings.savePrompt('Immersive Roleplay', PresetSettings.defaultSystemPrompt);
      }

      final loadedCustom = _prefs?.getString(_k('custom_models_path'));
      _customModelsPath = (loadedCustom != null && loadedCustom.isNotEmpty) ? loadedCustom : null;

      final loadedSpell = _prefs?.getString(_k('spell_check_language'));
      if (loadedSpell != null && loadedSpell.isNotEmpty) {
        DesktopSpellCheckService.activeLanguage = loadedSpell;
      }
    } catch (e, st) {
      debugPrint(
        '[Storage] ⚠ settings load failed ($e) — booting with '
        'defaults for whatever did not load.\n$st',
      );
    }

    try {
      await _genPresetFollower.start();
      addListener(_genPresetFollower.onSettingsChanged);
    } catch (e) {
      debugPrint('[Storage] generation presets will not follow the model: $e');
    }

    if (!_initCompleter.isCompleted) _initCompleter.complete();
    notifyListeners();
  }

  Future<String?> setRootPath(String pathStr, {Future<void> Function()? beforeMove, Future<void> Function()? afterMove}) => rootRelocation.move(() async {
    try {
      await beforeMove?.call();
      return await _relocateRoot(pathStr);
    } finally {
      await afterMove?.call();
    }
  });

  Future<String?> _relocateRoot(String pathStr) async {
    final oldRoot = _rootPath;
    if (oldRoot == pathStr) return null;

    final refusal = await relocateRootDirectories(oldRoot, pathStr);
    if (refusal != null) return refusal;

    _rootPath = pathStr;
    _binDir = Directory(path.join(_rootPath!, 'koboldcpp_bin'));
    await _prefs?.setString(_rootPathKey, pathStr);

    await chatsDir.create(recursive: true);
    await modelsDir.create(recursive: true);
    await worldsDir.create(recursive: true);
    await toolsDir.create(recursive: true);
    await skillsDir.create(recursive: true);
    await charactersDir.create(recursive: true);
    await groupsDir.create(recursive: true);
    await customBackgroundDir.create(recursive: true);
    await audioDir.create(recursive: true);

    if (oldRoot != null) {
      await repointCustomBackgroundsAfterRootMove(
        oldRoot: oldRoot,
        newRoot: pathStr,
        backgrounds: uiSettings.customBackgrounds,
        remove: uiSettings.removeCustomBackground,
        add: uiSettings.addCustomBackground,
      );
    }

    notifyListeners();
    return null;
  }
}
