import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/services/backend_manager.dart';
import 'package:front_porch_ai/services/kobold/kobold.dart';
import 'package:front_porch_ai/services/kobold_service.dart';
import 'package:front_porch_ai/services/storage_service.dart';

enum SetupStep { idle, checkingBackend, firstRunChoice, startingBackend, complete, error }

class SetupService extends ChangeNotifier {
  final StorageService _storageService;
  final BackendManager _backendManager;
  final KoboldService _koboldService;

  SetupStep _currentStep = SetupStep.idle;
  String? _errorMessage;

  SetupStep get currentStep => _currentStep;
  String? get errorMessage => _errorMessage;

  SetupService(this._storageService, this._backendManager, this._koboldService);

  Future<void> runAutoSetup() async {
    await _backendManager.architectureKnown;
    if (_currentStep != SetupStep.idle && _currentStep != SetupStep.error) {
      return;
    }

    if (_backendManager.isIntelMac) {
      _currentStep = SetupStep.complete;
      notifyListeners();
      return;
    }

    _errorMessage = null;
    _currentStep = SetupStep.checkingBackend;
    notifyListeners();

    try {
      await _storageService.initialized;

      final backendType = _storageService.backendSettings.backendType;
      final isLocalBackend = backendType != 'openRouter' && backendType != 'omlx';
      if (!isLocalBackend) {
        if (!_storageService.backendSettings.backendChoiceDone) {
          await _storageService.backendSettings.setBackendChoiceDone(true);
        }
        _currentStep = SetupStep.complete;
        notifyListeners();
        return;
      }

      await _backendManager.checkBackendAvailability();
      if (_backendManager.backendPath == null) {
        if (!_storageService.backendSettings.backendChoiceDone) {
          _currentStep = SetupStep.firstRunChoice;
          notifyListeners();
          return;
        }
        unawaited(_backendManager.ensureEngineInstalled());
        _currentStep = SetupStep.complete;
        notifyListeners();
        return;
      }

      if (!_storageService.backendSettings.backendChoiceDone) {
        await _storageService.backendSettings.setBackendChoiceDone(true);
      }

      _currentStep = SetupStep.complete;
      notifyListeners();

      await Future.delayed(const Duration(seconds: 5));

      if (_storageService.backendSettings.autostartBackend &&
          !_koboldService.isRunning &&
          resolveKoboldLaunch(_storageService).canLaunch) {
        _currentStep = SetupStep.startingBackend;
        notifyListeners();

        final engine = await _backendManager.engineForStart();
        if (engine == null) {
          debugPrint('[Setup] autostart skipped: the engine is gone');
        } else if (!_koboldService.isRunning) {
          await _koboldService.launch(engine);
        }

        _currentStep = SetupStep.complete;
        notifyListeners();
      }
    } catch (e) {
      _errorMessage = e.toString();
      _currentStep = SetupStep.error;
      notifyListeners();
    }
  }

  Future<void> chooseManagedEngine() async {
    await _storageService.backendSettings.setBackendChoiceDone(true);
    unawaited(_backendManager.ensureEngineInstalled());
    _currentStep = SetupStep.complete;
    notifyListeners();
  }

  Future<void> chooseOwnBackend() async {
    await _storageService.backendSettings.setBackendType('openRouter');
    await _storageService.backendSettings.setBackendChoiceDone(true);
    _currentStep = SetupStep.complete;
    notifyListeners();
  }

  void reset() {
    _currentStep = SetupStep.idle;
    _errorMessage = null;
    notifyListeners();
  }
}
