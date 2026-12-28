// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../services/tts/zonos_voice_catalog.dart';
import '../../services/tts_service.dart';
import '../../utils/picker_prefs.dart';
import 'guarded_picker.dart';

class ZonosVoiceImportButton extends StatefulWidget {
  const ZonosVoiceImportButton({super.key, required this.onVoiceSelected});

  final ValueChanged<String> onVoiceSelected;

  @override
  State<ZonosVoiceImportButton> createState() => _ZonosVoiceImportButtonState();
}

class _ZonosVoiceImportButtonState extends State<ZonosVoiceImportButton> {
  bool _busy = false;
  String? _error;

  Future<void> _import(TtsService tts) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final selected = await GuardedPicker.pickFiles(
        context,
        category: PickerPrefs.catImport,
        type: FileType.custom,
        allowedExtensions: ['wav'],
        dialogTitle: 'Choose a ZONOS3 WAV reference',
      );
      if (!mounted || selected == null) return;
      final choice = selected.files.single;
      final path = choice.path;
      if (path == null || await File(path).length() > zonosReferenceMaxBytes) throw const FormatException('Choose a WAV reference under 6 MB');
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in File(path).openRead(0, zonosReferenceMaxBytes + 1)) {
        bytes.add(chunk);
      }
      final voice = await tts.importZonosVoice(p.basenameWithoutExtension(choice.name), bytes.takeBytes());
      if (!mounted) return;
      if (voice == null) throw const FormatException('The voice import was interrupted');
      widget.onVoiceSelected(voice.id);
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on StateError catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on FileSystemException {
      if (mounted) setState(() => _error = 'Could not read or save the WAV reference');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tts = context.watch<TtsService?>();
    if (tts?.canStreamZonos != true || !tts!.hasZonosPack) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton(onPressed: _busy ? null : () => _import(tts), child: Text(_busy ? 'Importing voice…' : 'Import WAV reference')),
        if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      ],
    );
  }
}
