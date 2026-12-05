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

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/chargen/chargen.dart';
import 'package:front_porch_ai/services/chat/chat_command_handler.dart';

class SceneGuestFactory {
  const SceneGuestFactory(this._repository, this._storage);

  final CharacterRepository _repository;
  final StorageService _storage;

  Future<GuestMintResult> mint({
    required String name,
    required String concept,
    required LLMService? llm,
    required CharacterCard? host,
    String sceneGrounding = '',
    void Function(String step)? onStatus,
  }) async {
    if (llm == null || !llm.isReady) {
      return const GuestMintResult.failure('the LLM backend is not ready');
    }

    CharacterCard? card;
    try {
      card = await CharacterGenService(llm).generateCharacter(
        name: name,
        concept: groundedConceptFor(name, concept, sceneGrounding),
        onStatus: onStatus,
        worldLore: host?.scenario,
        nsfwEnabled: host?.frontPorchExtensions?.nsfwCooldownEnabled ?? false,
        abortInFlight: false,
        includeIdentityFacts: false,
      );
    } catch (e) {
      debugPrint('[SceneGuest:mint] generation failed: $e');
      return GuestMintResult.failure('$e');
    }
    if (card == null) {
      return const GuestMintResult.failure('the LLM did not produce a valid card');
    }
    if (card.description.isEmpty && concept.isNotEmpty) {
      card.description = concept;
    }

    card.scenario = '';

    final ext = (card.frontPorchExtensions ?? FrontPorchExtensions()).copyWith(tier: 'lite');
    card.frontPorchExtensions = ext;

    try {
      final charDir = _storage.charactersDir;
      if (!charDir.existsSync()) charDir.createSync(recursive: true);
      final epoch = DateTime.now().millisecondsSinceEpoch;
      var safeName = name.replaceAll(RegExp(r'[^\w\s]'), '').replaceAll(' ', '_');
      if (safeName.replaceAll('_', '').isEmpty) safeName = 'guest';
      final imagePath = p.join(charDir.path, '${safeName}_$epoch.png');
      card.imagePath = imagePath;
      ext.ensureStableId();
      await V2CardService().saveCardAsPng(card, imagePath, null);
      await _repository.addCharacter(card);
    } catch (e) {
      debugPrint('[SceneGuest:mint] persist failed: $e');
      return GuestMintResult.failure('saved generation but failed to store: $e');
    }
    if (card.dbId == null) {
      return const GuestMintResult.failure('created card has no id');
    }
    return GuestMintResult.success(card);
  }
}
