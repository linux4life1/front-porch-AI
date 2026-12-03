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

import 'dart:math';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/image_prompt/image_prompt.dart';

import 'expression_pack_intensity.dart';
export 'expression_pack_normalizer.dart';

typedef PackSlotGenerator =
    Future<Uint8List?> Function({
      required String prompt,
      required String negativePrompt,
      required int seed,
      required double denoise,
    });

enum ExpressionSlotState { pending, generating, done, failed }

class PackQcVerdict {
  const PackQcVerdict({required this.samePerson, required this.expressionMatches, this.note = ''});

  final bool samePerson;
  final bool expressionMatches;

  final String note;

  bool get pass => samePerson && expressionMatches;
}

class ExpressionSlot {
  ExpressionSlot(this.emotion);

  final String emotion;

  ExpressionSlotState state = ExpressionSlotState.pending;
  Uint8List? bytes;

  bool keep = true;

  String? error;

  String? customPrompt;

  double? customDenoise;
  ExpressionIntensity? intensityOverride;

  int? customSeed;

  PackQcVerdict? qc;
}

class ExpressionPackSession extends ChangeNotifier {
  ExpressionPackSession({
    required List<String> emotions,
    required String basePrompt,
    required String negativePrompt,
    required double denoise,
    required PackSlotGenerator generate,
    int? seed, // fixed shared seed; default = random positive int
    bool editMode = false,
    ExpressionIntensity intensity = ExpressionIntensity.current,
    ExpressionPromptRules? promptRules,
    void Function()? onCancel,
  }) : _basePrompt = basePrompt,
       _onCancel = onCancel,
       _negativePrompt = negativePrompt,
       _denoise = denoise,
       _generate = generate,
       _editMode = editMode,
       _intensity = ExpressionIntensityState(intensity),
       _promptRules = (promptRules ?? ExpressionPromptRules()).copy(),
       _seed = seed ?? Random().nextInt(1 << 31),
       _slots = [for (final e in emotions) ExpressionSlot(e)];

  final String _basePrompt;
  final String _negativePrompt;
  final double _denoise;
  final PackSlotGenerator _generate;

  final void Function()? _onCancel;

  final bool _editMode;
  final ExpressionIntensityState _intensity;
  ExpressionIntensity get intensity => _intensity.value;
  ExpressionIntensity effectiveIntensityFor(int index) => _slots[index].intensityOverride ?? intensity;
  String intensityPromptFor(int index, ExpressionIntensity level) => _intensity.prompt(
    emotion: _slots[index].emotion,
    basePrompt: _basePrompt,
    editMode: _editMode,
    rules: _promptRules,
    level: level,
  );
  bool updateIntensity(ExpressionIntensity level) {
    if (_running || _disposed) return false;
    _intensity.value = level;
    notifyListeners();
    return true;
  }

  ExpressionPromptRules _promptRules;
  ExpressionPromptRules get promptRules => _promptRules;
  String originalPromptFor(int index, {ExpressionIntensity? intensity}) => originalExpressionPrompt(
    emotion: _slots[index].emotion,
    basePrompt: _basePrompt,
    editMode: _editMode,
    intensity: intensity ?? effectiveIntensityFor(index),
  );
  String previewPromptFor(int index, ExpressionPromptRules rules) {
    final custom = _slots[index].customPrompt;
    if (custom != null && custom.isNotEmpty) return custom;
    return rules.apply(originalPromptFor(index));
  }

  bool updatePromptRules(ExpressionPromptRules rules) {
    if (_running || _disposed) return false;
    _promptRules = rules.copy();
    notifyListeners();
    return true;
  }

  final int _seed;
  final List<ExpressionSlot> _slots;

  bool _running = false;
  bool _cancelRequested = false;
  bool _disposed = false;

  List<ExpressionSlot> get slots => List.unmodifiable(_slots);

  int get seed => _seed;

  bool get isRunning => _running;
  int get doneCount => _slots.where((s) => s.state == ExpressionSlotState.done).length;
  int get keptCount => _slots.where((s) => s.state == ExpressionSlotState.done && s.keep).length;
  int get pendingCount => _slots.where((s) => s.state == ExpressionSlotState.pending).length;

  Future<void> run() async {
    if (_running) return;
    _running = true;
    _cancelRequested = false;
    notifyListeners();
    for (final slot in _slots) {
      if (_cancelRequested) break;
      if (slot.state != ExpressionSlotState.pending) continue;
      await _generateSlot(slot, _seed);
      if (_disposed) return;
    }
    _running = false;
    notifyListeners();
  }

  String effectivePromptFor(int index) => _promptFor(_slots[index]);

  double effectiveDenoiseFor(int index) => _slots[index].customDenoise ?? _denoise;

  String _promptFor(ExpressionSlot slot) {
    final custom = slot.customPrompt;
    if (custom != null && custom.isNotEmpty) return custom;
    return composeExpressionPrompt(
      emotion: slot.emotion,
      basePrompt: _basePrompt,
      editMode: _editMode,
      rules: _promptRules,
      intensity: slot.intensityOverride ?? intensity,
    );
  }

  Future<void> reroll(
    int index, {
    String? promptOverride,
    double? denoiseOverride,
    bool newSeed = false,
    ExpressionIntensity? intensityOverride,
    bool useIntensityPrompt = false,
    bool followPackIntensity = false,
  }) async {
    if (_running) return;
    if (index < 0 || index >= _slots.length) return;
    final slot = _slots[index];
    if (slot.state == ExpressionSlotState.generating) return;
    if (followPackIntensity) {
      slot.intensityOverride = null;
    } else if (intensityOverride != null) {
      slot.intensityOverride = intensityOverride;
    }
    if (useIntensityPrompt) slot.customPrompt = null;
    if (!useIntensityPrompt && promptOverride != null && promptOverride.trim().isNotEmpty) {
      slot.customPrompt = promptOverride.trim();
    }
    if (denoiseOverride != null) slot.customDenoise = denoiseOverride;
    if (newSeed) slot.customSeed = Random().nextInt(1 << 31);
    _cancelRequested = false;
    _running = true;
    notifyListeners();
    await _generateSlot(slot, slot.customSeed ?? _seed);
    if (_disposed) return;
    _running = false;
    notifyListeners();
  }

  void cancel() {
    if (_cancelRequested) return;
    _cancelRequested = true;
    if (_running) _onCancel?.call();
  }

  void setKeep(int index, bool value) {
    if (index < 0 || index >= _slots.length) return;
    _slots[index].keep = value;
    notifyListeners();
  }

  Future<void> _generateSlot(ExpressionSlot slot, int slotSeed) async {
    slot.state = ExpressionSlotState.generating;
    slot.error = null;
    slot.qc = null;
    notifyListeners();
    Uint8List? result;
    String? error;
    try {
      final counterCues = kExpressionNegatives[slot.emotion] ?? '';
      result = await _generate(
        prompt: _promptFor(slot),
        negativePrompt: counterCues.isEmpty
            ? _negativePrompt
            : (_negativePrompt.trim().isEmpty ? counterCues : '$_negativePrompt, $counterCues'),
        seed: slotSeed,
        denoise: slot.customDenoise ?? _denoise,
      );
      if (result == null) error = 'Generation returned no image.';
    } catch (e) {
      error = e.toString();
    }
    if (_disposed) return;
    if (result != null) {
      slot.bytes = result;
      slot.state = ExpressionSlotState.done;
    } else if (_cancelRequested) {
      slot.state = ExpressionSlotState.pending;
    } else {
      slot.state = ExpressionSlotState.failed;
      slot.error = error;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class ExpressionPackImporter {
  ExpressionPackImporter._();

  static Future<int> importPack({
    required CharacterRepository repository,
    required StorageService storage,
    required String characterDbId,
    required String characterName,
    required List<ExpressionSlot> slots,
    bool replaceSameLabel = true,
  }) async {
    final kept = slots.where((s) => s.state == ExpressionSlotState.done && s.keep && s.bytes != null).toList();
    if (kept.isEmpty) return 0;

    var toRemove = const <String>[];
    if (replaceSameLabel) {
      final existing = await repository.getAvatarImages(characterDbId);
      final labels = kept.map((s) => s.emotion.toLowerCase()).toSet();
      toRemove = [
        for (final a in existing)
          if (labels.contains(a.label?.toLowerCase())) a.id,
      ];
    }

    final addedIds = <String>[];
    try {
      for (final slot in kept) {
        addedIds.add(await repository.addAvatar(characterDbId, characterName, slot.bytes!, slot.emotion));
      }
    } catch (_) {
      for (final id in addedIds) {
        try {
          await repository.removeAvatar(characterDbId, id);
        } catch (_) { /* no-op */ }
      }
      rethrow;
    }

    for (final id in toRemove) {
      try {
        await repository.removeAvatar(characterDbId, id);
      } catch (e) {
        debugPrint('[ExpressionPack] replace: failed to remove old $id: $e');
      }
    }

    final imported = addedIds.length;
    if (imported > 0 && !storage.expressionSettings.expressionEnabled) {
      await storage.expressionSettings.setExpressionEnabled(true);
    }
    return imported;
  }
}
