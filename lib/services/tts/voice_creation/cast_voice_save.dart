// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../../../database/character_voice_receipts.dart';
import '../zonos_voice_catalog.dart';
import 'voice_creation.dart';

extension CastVoiceSave on VoiceCreation {
  /// A separate explicit library save. Never repurpose the narrator's pending
  /// edit. Use the existing transactional publication and retry receipt.
  Future<String> saveCastVoice(String owner, PendingVoice chosen) {
    final name = ZonosVoiceCatalog.validateVoiceName(chosen.name);
    final target = 'cast:${chosen.draft}';
    return save<String>(
      owner,
      chosen,
      (id) async {
        final receipt = CharacterVoiceSave.current!;
        await receipt.database.transaction(() => receipt.record(receipt.database, id: target, name: name, assignedVoice: id));
        return id;
      },
      saved: (id) => id.isNotEmpty,
      replay: (receipt) => receipt.voice,
      target: target,
      createIntent: '$target:$name',
    );
  }
}
