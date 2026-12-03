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
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:front_porch_ai/services/engine_health.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/stt/sherpa_whisper_engine.dart';
import 'package:front_porch_ai/services/stt/call_session.dart';

export 'package:front_porch_ai/services/stt/call_session.dart' show CallSession, CallStatus;

class SttService extends ChangeNotifier {
  final StorageService _storageService;
  final AudioRecorder _recorder = AudioRecorder();

  bool _isRecording = false;
  bool _isTranscribing = false;
  String? _lastTranscription;
  String? _lastError;
  String? _recordingPath;

  List<InputDevice> _inputDevices = [];
  String? _selectedDeviceId;

  late final CallSession call = CallSession(
    startRecording: startRecording,
    cancelRecording: cancelRecording,
    stopAndTranscribe: stopRecordingAndTranscribe,
  );

  Timer? _amplitudeTimer;
  double _currentAmplitude = 0.0; // 0.0 – 1.0 normalized

  bool get isRecording => _isRecording;
  bool get isTranscribing => _isTranscribing;
  bool get isBusy => _isRecording || _isTranscribing;
  String? get lastTranscription => _lastTranscription;
  String? get lastError => _lastError;
  double get currentAmplitude => _currentAmplitude;
  List<InputDevice> get inputDevices => _inputDevices;
  String? get selectedDeviceId => _selectedDeviceId;

  SttService(this._storageService) {
    _selectedDeviceId = _storageService.sttSettings.selectedMicId;
    call.addListener(notifyListeners);
  }

  Future<List<InputDevice>> refreshInputDevices() async {
    try {
      _inputDevices = await _recorder.listInputDevices();
      debugPrint('STT: found ${_inputDevices.length} input devices');
      if (_selectedDeviceId != null && !_inputDevices.any((d) => d.id == _selectedDeviceId)) {
        _selectedDeviceId = null;
        await _storageService.sttSettings.setSelectedMicId(null);
      }
      notifyListeners();
      return _inputDevices;
    } catch (e) {
      debugPrint('STT: failed to list devices: $e');
      _inputDevices = [];
      notifyListeners();
      return [];
    }
  }

  Future<void> setSelectedDevice(String? deviceId) async {
    _selectedDeviceId = deviceId;
    await _storageService.sttSettings.setSelectedMicId(deviceId);
    notifyListeners();
  }

  InputDevice? get _selectedDevice {
    if (_selectedDeviceId == null) return null;
    try {
      return _inputDevices.firstWhere((d) => d.id == _selectedDeviceId);
    } catch (_) {
      return null;
    }
  }

  Future<bool> checkMicAvailable() async {
    await refreshInputDevices();
    final hasPerm = await _recorder.hasPermission();
    return hasPerm;
  }

  bool get isAvailable => _storageService.sttSettings.sttEnabled;

  bool _isDownloading = false;
  double _downloadProgress = 0.0;
  String _downloadStatus = '';
  String? _downloadError;
  bool get isDownloading => _isDownloading;
  double get downloadProgress => _downloadProgress;
  String get downloadStatus => _downloadStatus;
  String? get downloadError => _downloadError;

  bool get isSelectedModelDownloaded {
    final root = _storageService.rootPath;
    if (root == null) return false;
    return SherpaWhisperEngine.isModelPresent(root, _storageService.sttSettings.whisperModel);
  }

  Future<bool> downloadModel() async {
    if (_isDownloading) return false;
    _isDownloading = true;
    _downloadProgress = 0.0;
    _downloadStatus = 'Starting download...';
    _downloadError = null;
    notifyListeners();

    try {
      final modelSize = _storageService.sttSettings.whisperModel;
      final root = _storageService.rootPath ?? (await getApplicationDocumentsDirectory()).path;
      debugPrint('STT: pre-downloading model=$modelSize');

      await SherpaWhisperEngine.downloadModel(
        root,
        modelSize,
        onProgress: (fraction) {
          _downloadProgress = fraction;
          _downloadStatus = 'Downloading... ${(fraction * 100).round()}%';
          notifyListeners();
        },
      );
      final ok = SherpaWhisperEngine.isModelPresent(root, modelSize);
      if (!ok) {
        SherpaWhisperEngine.purgeImplausibleFiles(root, modelSize);
        _downloadError =
            'Download finished but the model files failed '
            'verification — please try again.';
      }

      if (ok) {
        _downloadProgress = 1.0;
        _downloadStatus = 'Complete!';
      }
      _isDownloading = false;
      notifyListeners();
      return ok;
    } catch (e) {
      _downloadError = 'Download error: $e';
      debugPrint('STT: download error: $e');
      _isDownloading = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> startRecording() async {
    if (_isRecording || _isTranscribing) return;

    if (!await _recorder.hasPermission()) {
      _lastError = 'Microphone permission denied';
      notifyListeners();
      return;
    }

    try {
      final tempDir = Directory.systemTemp;
      _recordingPath = p.join(tempDir.path, 'stt_recording_${DateTime.now().millisecondsSinceEpoch}.wav');

      await _recorder.start(
        RecordConfig(
          encoder: AudioEncoder.wav,
          sampleRate: 16000,
          numChannels: 1,
          autoGain: true,
          echoCancel: true,
          noiseSuppress: true,
          device: _selectedDevice,
        ),
        path: _recordingPath!,
      );

      _isRecording = true;
      _lastError = null;
      _lastTranscription = null;
      _startAmplitudeMonitor();
      notifyListeners();
      debugPrint('STT: recording started → $_recordingPath');
    } catch (e) {
      _lastError = 'Failed to start recording: $e';
      debugPrint('STT: $e');
      notifyListeners();
    }
  }

  Future<String?> transcribeAudioFile(String audioPath) async {
    if (!File(audioPath).existsSync()) {
      _lastError = 'Audio file not found';
      return null;
    }
    _isTranscribing = true;
    notifyListeners();
    try {
      final result = await _transcribe(audioPath);
      if (result != null && result.isNotEmpty) {
        _lastTranscription = result;
        _lastError = null;
      }
      return result;
    } finally {
      _isTranscribing = false;
      notifyListeners();
    }
  }

  Future<String?> stopRecordingAndTranscribe() async {
    if (!_isRecording) return null;

    try {
      _stopAmplitudeMonitor();
      final path = await _recorder.stop();
      _isRecording = false;
      debugPrint('STT: recording stopped → $path');

      if (path == null || !File(path).existsSync()) {
        _lastError = 'Recording file not found';
        notifyListeners();
        return null;
      }

      final fileSize = File(path).lengthSync();
      if (fileSize < 1000) {
        _lastError = 'Recording too short';
        _cleanupRecording(path);
        notifyListeners();
        return null;
      }

      _isTranscribing = true;
      notifyListeners();

      final result = await _transcribe(path);
      _isTranscribing = false;
      _cleanupRecording(path);

      if (result != null && result.isNotEmpty) {
        _lastTranscription = result;
        _lastError = null;
      } else {
        _lastError = _lastError ?? 'No speech detected';
      }

      notifyListeners();
      return _lastTranscription;
    } catch (e) {
      _isRecording = false;
      _isTranscribing = false;
      _lastError = 'Transcription failed: $e';
      debugPrint('STT error: $e');
      notifyListeners();
      return null;
    }
  }

  Future<void> cancelRecording() async {
    if (!_isRecording) return;
    _stopAmplitudeMonitor();
    try {
      final path = await _recorder.stop();
      if (path != null) _cleanupRecording(path);
    } catch (e) {
      debugPrint('STT cancel failed: $e');
    }
    _isRecording = false;
    notifyListeners();
  }

  void _startAmplitudeMonitor() {
    _stopAmplitudeMonitor();
    var loggedAmplitudeError = false;
    _amplitudeTimer = Timer.periodic(const Duration(milliseconds: 100), (_) async {
      if (!_isRecording) return;
      try {
        final amp = await _recorder.getAmplitude();
        final dbfs = amp.current;
        _currentAmplitude = ((dbfs + 60) / 60).clamp(0.0, 1.0);
        call.onAmplitude(_currentAmplitude);
        notifyListeners();
      } catch (e) {
        if (!loggedAmplitudeError) {
          loggedAmplitudeError = true;
          debugPrint('STT amplitude read failed: $e');
        }
      }
    });
  }

  void _stopAmplitudeMonitor() {
    _amplitudeTimer?.cancel();
    _amplitudeTimer = null;
    _currentAmplitude = 0.0;
  }

  Future<String?> _transcribe(String audioPath) async {
    try {
      final modelSize = _storageService.sttSettings.whisperModel;
      final root = _storageService.rootPath ?? (await getApplicationDocumentsDirectory()).path;

      debugPrint('STT: transcribing with model=$modelSize');

      if (!SherpaWhisperEngine.canDecode(audioPath)) {
        _lastError =
            'Unsupported audio format — only WAV is supported. If this '
            'came from the web UI, refresh the page to update it.';
        EngineHealth.instance.reportFailure(EngineHealth.whisper, 'non-WAV audio uploaded (stale web page?)');
        return null;
      }

      if (!SherpaWhisperEngine.isModelPresent(root, modelSize)) {
        await downloadModel();
      }
      if (!SherpaWhisperEngine.isModelPresent(root, modelSize)) {
        _lastError = _downloadError ?? 'Whisper model is not downloaded yet.';
        EngineHealth.instance.reportFailure(
          EngineHealth.whisper,
          'model missing after download attempt',
          expected: true,
        );
        return null;
      }

      final text = await SherpaWhisperEngine.transcribe(root: root, size: modelSize, audioPath: audioPath);
      debugPrint('[STT-Native] transcribed "${text.length > 60 ? '${text.substring(0, 60)}...' : text}"');
      EngineHealth.instance.reportNative(EngineHealth.whisper);
      return text.isEmpty ? null : text;
    } catch (e) {
      _lastError = 'Transcription error: $e';
      EngineHealth.instance.reportFailure(EngineHealth.whisper, 'transcription failed: $e');
      debugPrint('STT error: $e');
      return null;
    }
  }

  void _cleanupRecording(String path) {
    try {
      File(path).deleteSync();
    } catch (e) {
      debugPrint('STT could not delete recording $path: $e');
    }
  }

  @override
  void dispose() {
    call.dispose();
    cancelRecording();
    _recorder.dispose();
    super.dispose();
  }
}
