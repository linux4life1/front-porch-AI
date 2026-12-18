// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../../services/tts/voice_creation/voice_creation.dart';
import '../../services/tts/zonos_voice_catalog.dart';
import '../theme/app_colors.dart';
import '../widgets/warm_dialog.dart';
import 'tts_settings_dialog.dart';

class ManageVoicesButton extends StatelessWidget {
  const ManageVoicesButton(this.creator, {super.key});
  final VoiceCreation creator;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: () => showWarmDialogOf<void>(context, builder: (_) => _Library(creator)),
    icon: const Icon(Icons.library_music_outlined, size: 18),
    label: const Text('Manage voices'),
  );
}

class _Library extends StatefulWidget {
  const _Library(this.creator);
  final VoiceCreation creator;
  @override
  State<_Library> createState() => _LibraryState();
}

class _LibraryState extends State<_Library> {
  final _audio = AudioPlayer();
  late final StreamSubscription<void> _completion;
  List<SavedVoice>? _voices;
  bool _busy = false;
  String? _error;
  String? _playing;

  @override
  void initState() {
    super.initState();
    _completion = _audio.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = null);
    });
    unawaited(_run());
  }

  @override
  void dispose() {
    unawaited(_completion.cancel());
    unawaited(_audio.dispose());
    super.dispose();
  }

  Future<void> _run([Future<void> Function()? action]) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _audio.stop();
      _playing = null;
      if (!mounted) return;
      await action?.call();
      _voices = await widget.creator.library();
    } catch (error) {
      _error = switch (error) {
        StateError(:final message) => message,
        FormatException(:final message) => message,
        _ => 'Could not access the voice library. Check the files and retry.',
      };
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit(SavedVoice voice, {required bool delete}) async {
    var name = voice.rawName;
    final confirmed = await showWarmDialogOf<bool>(
      context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          backgroundColor: AppColors.cardOf(context),
          scrollable: true,
          title: Text(delete ? 'Delete ${voice.name}?' : 'Rename voice'),
          content: delete
              ? const Text('This permanently removes the saved sample and voice from this computer.')
              : TextFormField(
                  initialValue: name,
                  autofocus: true,
                  decoration: InputDecoration(labelText: 'Voice name', errorText: ZonosVoiceCatalog.voiceNameError(name)),
                  onChanged: (value) => update(() => name = value),
                ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            FilledButton(
              onPressed: !delete && ZonosVoiceCatalog.voiceNameError(name) != null ? null : () => Navigator.pop(context, true),
              child: Text(delete ? 'Delete voice' : 'Save name'),
            ),
          ],
        ),
      ),
    );
    if (mounted && confirmed == true) {
      await _run(() => delete ? widget.creator.deleteVoice(voice.id) : widget.creator.renameVoice(voice.id, name));
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: AppColors.cardOf(context),
    title: const Text('Manage voices'),
    scrollable: true,
    content: SizedBox(
      width: 480,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_voices case final voices?) ...[
            Text('${voices.length} of 64 saved on this computer. To delete a voice in use, choose a replacement in each listed location first.'),
            if (widget.creator.reservedSlots > 0)
              Text('${widget.creator.reservedSlots} slots reserved for pending saves. Finish or clear a pending save, or wait up to 30 minutes.'),
            for (final voice in voices) ...[
              const Divider(),
              Text(voice.name, style: Theme.of(context).textTheme.titleMedium),
              Text(voice.usage.isEmpty ? 'Unused' : voice.usage),
              if (voice.locations.isNotEmpty) Text(voice.locations),
              Wrap(
                children: [
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () {
                            final stop = _playing == voice.id;
                            _run(() async {
                              if (stop) return;
                              final data = await widget.creator.savedSample(voice.id);
                              if (!mounted) return;
                              await _audio.play(BytesSource(data, mimeType: 'audio/wav'));
                              _playing = voice.id;
                            });
                          },
                    child: Text(_playing == voice.id ? 'Stop' : 'Play sample'),
                  ),
                  TextButton(onPressed: _busy ? null : () => _edit(voice, delete: false), child: const Text('Rename')),
                  TextButton(onPressed: _busy || voice.usage.isNotEmpty ? null : () => _edit(voice, delete: true), child: const Text('Delete')),
                ],
              ),
            ],
          ],
          if (_busy) const LinearProgressIndicator(),
          if (_error case final error?)
            Semantics(
              liveRegion: true,
              child: Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: _busy ? null : () => _run(), child: const Text('Refresh')),
      FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
    ],
  );
}

class VoiceChatNotice extends StatelessWidget {
  const VoiceChatNotice(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(liveRegion: true, child: Text(message)),
      if (message != 'Ready for chat.')
        TextButton(
          onPressed: () => showWarmDialogOf<void>(context, builder: (_) => const TtsSettingsDialog()),
          child: const Text('Voice & Media settings'),
        ),
    ],
  );
}
