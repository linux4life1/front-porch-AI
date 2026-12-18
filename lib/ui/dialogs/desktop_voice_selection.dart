// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';

import '../../database/character_voice_receipts.dart';
import '../../services/tts/voice_creation/voice_creation.dart';
import '../../services/tts_service.dart';
import '../widgets/warm_dialog.dart';

class DesktopVoiceSelection {
  const DesktopVoiceSelection(this.tts, this.choice, {this.description, this.recoveryTarget});
  final String? recoveryTarget;
  final String? description;
  final TtsService tts;

  static Future<T> saveExisting<T>(TtsService? tts, String? id, String? original, Future<T> Function() save) {
    if (id == null || id == original || !id.startsWith('zonos-ref-')) return save();
    if (tts == null) throw StateError('Could not check this voice. Choose another voice before saving.');
    return tts.voiceCreation.withAssignment(id, original, save);
  }

  final PendingVoice choice;

  String get name => choice.name;

  Widget undoLabel(String id, String saveAction) {
    final previous = tts.previousVoiceLabel(id);
    return Text('Undo restores $previous. $saveAction adds this voice to the shared library.');
  }

  Future<T> save<T>(
    Future<T> Function(String id) write, {
    required bool Function(T) saved,
    required FutureOr<T> Function(CharacterVoiceReceipt) replay,
    String? expectedVoice,
    String? target,
    String? createIntent,
  }) =>
      tts.voiceCreation.save('desktop', choice, write, saved: saved, replay: replay, expectedVoice: expectedVoice, target: target, createIntent: createIntent);

  Future<void> clear() => tts.voiceCreation.discard('desktop', choice.draft, confirmRelease: true, selectedTake: choice.take);
  void discard() => unawaited(tts.voiceCreation.discard('desktop', choice.draft));
}

Future<bool> confirmRecoveredReplacement(BuildContext context, DesktopVoiceSelection previous, DesktopVoiceSelection selection) async {
  final replace = await showWarmDialogOf<bool>(
    context,
    builder: (dialog) => WarmDialog(
      title: 'Replace recovered voice?',
      content: Text('Replace “${previous.name}” with “${selection.name}”? Undo won’t restore the recovered voice.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Keep recovered voice')),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Replace recovered voice')),
      ],
    ),
  );
  return replace == true;
}

Future<bool> confirmPendingVoiceRelease(BuildContext context, DesktopVoiceSelection pending) async {
  try {
    await pending.clear();
    return true;
  } on StateError catch (error) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
    return false;
  }
}

Future<bool?> showVoiceConflict(
  BuildContext context, {
  required String saved,
  required String choice,
  String saveAction = 'Save & Finish',
  String field = 'voice',
}) => showDialog<bool>(
  context: context,
  builder: (ctx) => AlertDialog(
    scrollable: true,
    title: Text('Saved $field changed'),
    content: field == 'voice'
        ? Text('Saved voice: $saved. Your choice: $choice. Choose a voice, then $saveAction again.')
        : Text(
            'Saved $field: ${saved.isEmpty ? "(empty)" : saved}\n\nYour choice: ${choice.isEmpty ? "(empty)" : choice}\n\nChoose which to keep, then $saveAction again.',
          ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
      TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Use saved $field')),
      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Reapply my choice')),
    ],
  ),
);
