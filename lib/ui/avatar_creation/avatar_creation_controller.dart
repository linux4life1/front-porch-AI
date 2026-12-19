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
import 'package:flutter/widgets.dart' show TextEditingController;

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/capability/capability.dart';
import 'package:front_porch_ai/services/image/image.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/expression_pack_qc.dart';
import 'package:front_porch_ai/services/image_prompt/image_prompt.dart';
import 'package:front_porch_ai/ui/dialogs/avatar_gallery/avatar_gallery_io.dart';

import 'avatar_creation_controller/avatar_creation_controller.dart';

export 'avatar_creation_controller/avatar_pack_runner.dart' show kCreatorPackDenoise;
export 'avatar_creation_controller/avatar_run_stage.dart';

class AvatarCreationController extends ChangeNotifier {
  AvatarCreationController({
    required this.ensureCardSaved,
    required this.repository,
    required this.storage,
    required this.imageGen,
    required this.resolveVisionFire,
    required this.peekVisionSupport,
    required String initialPrompt,
    CharacterCard? card,
    this.existingPortraitPath,
    this.serializePortraitWrite,
  }) : promptController = TextEditingController(text: initialPrompt),
       _packPromptRules = storage.expressionSettings.expressionPromptRules.copy() {
    _anchor = AvatarCardAnchor(ensureCardSaved: ensureCardSaved, repository: repository, isDisposed: () => _disposed, notify: notifyListeners, card: card);
    _engine = AvatarEngineProbe(storage: storage, imageGen: imageGen, isDisposed: () => _disposed, notify: notifyListeners);
    _qcGate = AvatarQcGate(resolveVisionFire: resolveVisionFire, peekVisionSupport: peekVisionSupport, isDisposed: () => _disposed, notify: notifyListeners);
    _runner = AvatarPackRunner(
      storage: storage,
      imageGen: imageGen,
      repository: repository,
      anchor: _anchor,
      qcGate: _qcGate,
      promptController: promptController,
      promptRules: () => _packPromptRules,
      emotions: () => missingEmotions,
      applyPortrait: applyPortrait,
      isDisposed: () => _disposed,
      isCancelled: () => _cancelRequested,
      onCancelled: () => _cancelRequested = true,
      setStage: _setStage,
      fail: _fail,
      notify: notifyListeners,
    );
    final configured = imageGen.isConfigured;
    source = configured && existingPortraitPath == null ? PortraitSource.generate : PortraitSource.upload;
    packEnabled = configured && packPossible;
  }

  final Future<CharacterCard?> Function() ensureCardSaved;

  final String? existingPortraitPath;
  final Future<bool> Function(Future<bool> Function())? serializePortraitWrite;

  final CharacterRepository repository;
  final StorageService storage;
  final ImageGenService imageGen;

  final Future<VisionEvalFn?> Function() resolveVisionFire;

  final Future<VisionSupport?> Function() peekVisionSupport;

  final TextEditingController promptController;

  late final AvatarCardAnchor _anchor;
  late final AvatarEngineProbe _engine;
  late final AvatarQcGate _qcGate;
  late final AvatarPackRunner _runner;

  CharacterCard? get card => _anchor.card;

  PortraitSource source = PortraitSource.upload;
  bool packEnabled = false;
  bool fullSet = false;
  ExpressionPromptRules _packPromptRules;

  Uint8List? portraitBytes;

  final List<({Uint8List bytes, String? emotion})> extraUploads = [];

  List<({String value, String label})> get modelOptions => _engine.modelOptions;
  bool? get connectionOk => _engine.connectionOk;
  bool get testingConnection => _engine.testingConnection;
  bool get loadingModels => _engine.loadingModels;

  bool get qcVisible => _qcGate.visible;
  bool get qcKnownSupported => _qcGate.knownSupported;
  bool get qcEnabled => _qcGate.enabled;
  bool get resolvingVision => _qcGate.resolving;

  AvatarRunStage stage = AvatarRunStage.idle;
  String statusDetail = '';

  bool get packBaseConverted => _runner.packBaseConverted;
  ExpressionPackSession? get session => _runner.session;
  ExpressionPackQc? get qc => _runner.qc;
  int get importedCount => _runner.importedCount;
  int get flaggedExcluded => _runner.flaggedExcluded;
  bool _cancelRequested = false;
  bool _disposed = false;

  bool get running => stage != AvatarRunStage.idle && stage != AvatarRunStage.done && stage != AvatarRunStage.failed;

  ImageGenBackend get backend => ImageGenBackend.fromKey(storage.imageGenSettings.imageGenBackend);
  bool get engineReady => imageGen.isConfigured;

  bool get packEditModeNow => (running ? _runner.activePackEditMode : null) ?? ImageReferenceResolver.packEditMode(storage.imageGenSettings);

  ImageReferenceCapability get editCapability =>
      ImageReferenceResolver.resolveForBackend(backend: backend, modelName: storage.imageGenSettings.imageGenEditModel);

  bool get packPossible {
    final controls = imageSurfaceFor(backend: backend, modelName: storage.imageGenSettings.imageGenEditModel);
    return engineReady && source != PortraitSource.none && (controls.showImg2img || packEditModeNow);
  }

  List<String> get chosenSet => fullSet ? kFullExpressionSet : kCuratedExpressionSet;

  List<String> get missingEmotions => [
    for (final e in chosenSet)
      if (!_anchor.existingEmotions.contains(e)) e,
  ];

  String? get ctaLabel {
    final wantPortrait = source == PortraitSource.generate;
    final wantPack = packEnabled && packPossible;
    final n = missingEmotions.length;
    if (wantPortrait && wantPack) {
      return 'Generate 1 portrait · $n expression${n == 1 ? '' : 's'}';
    }
    if (wantPortrait) return 'Generate 1 portrait';
    if (wantPack) return 'Generate $n expression${n == 1 ? '' : 's'}';
    return null;
  }

  bool get canRun {
    if (running || ctaLabel == null) return false;
    if (source == PortraitSource.generate) {
      return engineReady && promptController.text.trim().isNotEmpty;
    }
    return portraitBytes != null;
  }

  bool get promptEditable => !running || stage == AvatarRunStage.portraitReview;

  bool get canRegeneratePortrait => stage == AvatarRunStage.portraitReview && source == PortraitSource.generate && promptController.text.trim().isNotEmpty;

  void setSource(PortraitSource v) {
    if (running || source == v) return;
    source = v;
    if (!packPossible) packEnabled = false;
    notifyListeners();
  }

  void setFullSet(bool v) {
    if (fullSet == v) return;
    fullSet = v;
    notifyListeners();
  }

  void setPackEnabled(bool v) {
    if (running) return;
    packEnabled = v && packPossible;
    notifyListeners();
  }

  Future<void> setQcEnabled(bool v) => _qcGate.setEnabled(v);

  ExpressionPromptRules get packPromptRules => _packPromptRules;

  void setPackPromptRules(ExpressionPromptRules rules) {
    if (running) {
      throw StateError('Stop the pack before changing its prompt rules.');
    }
    _packPromptRules = rules.copy();
    notifyListeners();
  }

  Future<void> init() async {
    unawaited(initQcGate());
    unawaited(refreshEngine());
    await loadExistingPortrait();
    if (_anchor.card?.dbId != null) {
      await _anchor.loadExistingEmotions();
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> loadExistingPortrait() async {
    final path = existingPortraitPath;
    if (path == null || path.isEmpty) return;
    try {
      final file = File(path);
      if (!await file.exists()) return;
      portraitBytes = await file.readAsBytes();
      if (!_disposed) notifyListeners();
    } catch (e) {
      debugPrint('[AvatarCreation] Starting portrait unreadable: $e');
    }
  }

  Future<void> initQcGate() => _qcGate.init();

  Future<void> refreshEngine() => _engine.refresh();

  Future<bool> applyPortrait(Uint8List bytes) {
    final serialize = serializePortraitWrite;
    return serialize == null ? _applyPortrait(bytes) : serialize(() => _applyPortrait(bytes));
  }

  Future<bool> _applyPortrait(Uint8List bytes) async {
    if (!await _anchor.ensure()) return false;
    final card = _anchor.card!;
    await repository.replacePortrait(card, bytes);
    portraitBytes = bytes;
    if (!_disposed) notifyListeners();
    return true;
  }

  Future<bool> addExtraUpload(Uint8List bytes, String? emotion) {
    final serialize = serializePortraitWrite;
    return serialize == null ? _addExtraUpload(bytes, emotion) : serialize(() => _addExtraUpload(bytes, emotion));
  }

  Future<bool> _addExtraUpload(Uint8List bytes, String? emotion) async {
    if (!await _anchor.ensure()) return false;
    final card = _anchor.card!;
    if (emotion == null) {
      await repository.addLook(card.dbId!, card.name, bytes);
    } else {
      await repository.addAvatar(card.dbId!, card.name, bytes, emotion);
      _anchor.addEmotions([emotion]);
    }
    extraUploads.add((bytes: bytes, emotion: emotion));
    if (!_disposed) notifyListeners();
    return true;
  }

  Future<(int, int)> importExpressionZip(Uint8List zipBytes) async {
    final result = decodeSpritePack(zipBytes);
    final entries = result.entries;
    if (entries.isEmpty) return (0, result.unrecognized);
    Future<bool> importBatch() async {
      if (!await _anchor.ensure()) return false;
      final card = _anchor.card!;
      await repository.batchMedia.addExpressionAvatars(card.dbId!, card.name, entries.map((e) => (bytes: e.bytes, label: e.emotion)));
      extraUploads.addAll(entries.map((e) => (bytes: e.bytes, emotion: e.emotion)));
      _anchor.addEmotions(entries.map((e) => e.emotion).toList());
      if (!_disposed) notifyListeners();
      return true;
    }

    final serialize = serializePortraitWrite;
    if (!await (serialize == null ? importBatch() : serialize(importBatch))) {
      throw StateError('Finish saving the character, then retry the ZIP import.');
    }
    if (!storage.expressionSettings.expressionEnabled) {
      try {
        await storage.expressionSettings.setExpressionEnabled(true);
      } catch (_) {
        throw StateError('Imported ${entries.length} images. Enable expressions in Settings.');
      }
    }
    return (entries.length, result.unrecognized);
  }

  Future<void> run() async {
    if (running || ctaLabel == null) return;
    _runner.reset();
    _cancelRequested = false;
    statusDetail = '';
    final wantPortrait = source == PortraitSource.generate;

    _setStage(AvatarRunStage.saving);
    if (!await _anchor.ensure()) {
      _fail('The character could not be saved.');
      return;
    }
    if (_cancelRequested) {
      _setStage(AvatarRunStage.done);
      return;
    }

    if (wantPortrait) {
      if (!await _runner.generatePortrait()) return;
      if (_disposed) return;
      if (packEnabled && packPossible && !_cancelRequested) {
        _setStage(AvatarRunStage.portraitReview);
        return;
      }
      _setStage(AvatarRunStage.done);
      return;
    }

    await _generatePackAndFinish(portraitBytes);
  }

  Future<void> regeneratePortrait() async {
    if (!canRegeneratePortrait) return;
    _cancelRequested = false;
    if (!await _runner.generatePortrait()) return; // _fail set on error
    if (_disposed) return;
    _setStage(AvatarRunStage.portraitReview);
  }

  Future<void> continueFromReview({bool withPack = true}) async {
    if (stage != AvatarRunStage.portraitReview) return;
    _cancelRequested = false;
    if (!withPack) {
      _setStage(AvatarRunStage.done);
      return;
    }
    await _generatePackAndFinish(portraitBytes);
  }

  void cancel() {
    if (_cancelRequested) return;
    _cancelRequested = true;
    session?.cancel();
    qc?.cancel();
    notifyListeners();
  }

  Future<void> _generatePackAndFinish(Uint8List? base) async {
    if (packEnabled && packPossible && !_cancelRequested) {
      await _runner.runPack(base);
      if (_disposed || stage == AvatarRunStage.failed) return;
    }
    _setStage(AvatarRunStage.done);
  }

  void _setStage(AvatarRunStage s) {
    stage = s;
    if (!_disposed) notifyListeners();
  }

  void _fail(String message) {
    statusDetail = message;
    _setStage(AvatarRunStage.failed);
  }

  @override
  void dispose() {
    _disposed = true;
    _runner.dispose();
    promptController.dispose();
    super.dispose();
  }
}
