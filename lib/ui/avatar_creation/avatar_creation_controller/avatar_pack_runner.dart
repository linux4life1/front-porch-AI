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

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show TextEditingController;

import 'package:front_porch_ai/services/capability/capability.dart';
import 'package:front_porch_ai/services/image/image.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/expression_pack_qc.dart';
import 'package:front_porch_ai/services/image_prompt/image_prompt.dart';

import 'avatar_run_stage.dart';
import 'avatar_card_anchor.dart';
import 'avatar_qc_gate.dart';

const double kCreatorPackDenoise = 0.7;

class AvatarPackRunner {
  AvatarPackRunner({
    required this.storage,
    required this.imageGen,
    required this.repository,
    required this.anchor,
    required this.qcGate,
    required this.promptController,
    required this.promptRules,
    required this.emotions,
    required this.applyPortrait,
    required this.isDisposed,
    required this.isCancelled,
    required this.onCancelled,
    required this.setStage,
    required this.fail,
    required this.notify,
  });

  final StorageService storage;
  final ImageGenService imageGen;
  final CharacterRepository repository;
  final AvatarCardAnchor anchor;
  final AvatarQcGate qcGate;
  final TextEditingController promptController;
  final ExpressionPromptRules Function() promptRules;

  final List<String> Function() emotions;
  final Future<bool> Function(Uint8List bytes) applyPortrait;
  final bool Function() isDisposed;
  final bool Function() isCancelled;

  final VoidCallback onCancelled;
  final ValueChanged<AvatarRunStage> setStage;
  final ValueChanged<String> fail;
  final VoidCallback notify;

  bool packBaseConverted = false;
  ExpressionPackSession? session;
  ExpressionPackQc? qc;
  int importedCount = 0;
  int flaggedExcluded = 0;
  bool? activePackEditMode;

  void reset() {
    activePackEditMode = null;
    importedCount = 0;
    flaggedExcluded = 0;
    packBaseConverted = false;
  }

  Future<bool> generatePortrait() async {
    setStage(AvatarRunStage.portrait);
    Uint8List? bytes;
    try {
      bytes = await withImageSource(
        ImageSource(ImageSourceKind.creator, anchor.card?.name ?? ''),
        () => imageGen.generateImage(prompt: promptController.text.trim(), isPortrait: true),
      );
    } catch (e) {
      debugPrint('[AvatarCreation] portrait generation failed: $e');
      bytes = null;
    }
    if (isDisposed()) return false;
    if (bytes == null) {
      fail(imageGen.statusMessage.isNotEmpty ? imageGen.statusMessage : 'Portrait generation returned no image.');
      return false;
    }
    try {
      if (await applyPortrait(bytes)) return !isDisposed();
      if (!isDisposed()) fail('The portrait could not be saved. Try generating it again.');
    } catch (error) {
      debugPrint('[AvatarCreation] portrait Save failed: $error');
      if (!isDisposed()) fail(error is StateError ? error.message : 'The portrait could not be saved. Try generating it again.');
    }
    return false;
  }

  Future<void> runPack(Uint8List? base) async {
    if (base == null) {
      fail('The expression pack needs a portrait to build from.');
      return;
    }
    String? refused;
    final normalized = await preparePackBase(base, onRefused: (r) => refused = r.message);
    if (isDisposed()) return;
    if (normalized == null) {
      fail(refused ?? 'The portrait image could not be decoded.');
      return;
    }
    packBaseConverted = normalized.converted;
    final plan = await planExpressionPack(storage);
    if (isDisposed() || isCancelled()) return;
    if (!plan.canStart) {
      fail(plan.refusal!);
      return;
    }
    final editMode = plan.edit;
    activePackEditMode = editMode;
    if (editMode) {
      setStage(AvatarRunStage.switching);
      await imageGen.nudgeComfyFree();
      if (isDisposed()) return;
    }
    final emotions = this.emotions();
    if (emotions.isEmpty) return;

    final flight = await beginExpressionPack(
      imageGen: imageGen,
      plan: plan,
      promptRules: promptRules(),
      emotions: emotions,
      basePrompt: '${promptController.text.trim()}, $kExpressionFraming',
      negativePrompt: storage.imageGenSettings.imageGenNegativePrompt,
      denoise: kCreatorPackDenoise,
      size: '${normalized.width}x${normalized.height}',
      baseImage: normalized.bytes,
      characterName: 'Character creator',
      onCancelled: () {
        onCancelled();
      },
    );
    if (isDisposed()) return;
    final s = flight.session;
    if (s == null) {
      fail(flight.busy ? kAlreadyGeneratingMessage : (flight.error ?? 'The expression pack could not start.'));
      return;
    }
    _replaceSession(s);
    setStage(AvatarRunStage.pack);
    await flight.done;
    if (isDisposed()) return;

    if (qcGate.enabled && s.doneCount > 0 && !isCancelled()) {
      setStage(AvatarRunStage.qc);
      final fire = await qcGate.visionFire();
      if (isDisposed()) return;
      if (fire != null) {
        final q = ExpressionPackQc(slots: s.slots, baseImageB64: base64Encode(normalized.bytes), fire: fire);
        _replaceQc(q);
        await q.run();
        if (isDisposed()) return;
        final slots = s.slots;
        for (var i = 0; i < slots.length; i++) {
          final verdict = slots[i].qc;
          if (verdict != null && !verdict.pass && slots[i].keep) {
            s.setKeep(i, false);
            flaggedExcluded++;
          }
        }
      }
    }

    setStage(AvatarRunStage.importing);
    final card = anchor.card!;
    importedCount = await ExpressionPackImporter.importPack(
      repository: repository,
      storage: storage,
      characterDbId: card.dbId!,
      characterName: card.name,
      slots: s.slots,
    );
    anchor.addEmotions([
      for (final slot in s.slots)
        if (slot.state == ExpressionSlotState.done && slot.keep) slot.emotion,
    ]);
  }

  void _replaceSession(ExpressionPackSession s) {
    session?.removeListener(notify);
    if (session != null) expressionPackBoard.release(session!);
    session?.dispose();
    session = s;
    s.addListener(notify);
  }

  void _replaceQc(ExpressionPackQc q) {
    qc?.removeListener(notify);
    qc?.dispose();
    qc = q;
    q.addListener(notify);
  }

  void dispose() {
    session?.cancel();
    session?.removeListener(notify);
    if (session != null) expressionPackBoard.release(session!);
    session?.dispose();
    qc?.cancel();
    qc?.removeListener(notify);
    qc?.dispose();
  }
}
