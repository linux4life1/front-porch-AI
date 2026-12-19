// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../dialogs/desktop_voice_selection.dart';

import 'package:provider/provider.dart';

import '../../models/zonos_accent.dart';
import '../../services/tts_service.dart';

class ZonosAccentFields extends StatefulWidget {
  const ZonosAccentFields({super.key, required this.value, required this.onChanged, this.voiceKey, this.pendingVoice});

  final ZonosAccent? value;
  final String? voiceKey;
  final DesktopVoiceSelection? pendingVoice;
  final ValueChanged<ZonosAccent?> onChanged;

  @override
  State<ZonosAccentFields> createState() => _ZonosAccentFieldsState();
}

class _ZonosAccentFieldsState extends State<ZonosAccentFields> {
  static int _nextPreview = 0;
  late final _previewId = 'zonos-accent-preview-${++_nextPreview}';
  TtsService? _previewService;
  String? _error;
  bool _requested = false;

  AudioPlayer? _player;
  int _epoch = 0;

  Future<void> _stopDraft(DesktopVoiceSelection pending) async {
    final request = '$_previewId-$_epoch';
    final epoch = ++_epoch;
    await Future.wait([pending.tts.voiceCreation.cancel('desktop', pending.choice.draft, request), ?_player?.stop()]);
    if (mounted && _epoch == epoch) setState(() => _requested = false);
  }

  @override
  void didUpdateWidget(ZonosAccentFields oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_requested && oldWidget.pendingVoice != null && (oldWidget.pendingVoice != widget.pendingVoice || oldWidget.value != widget.value)) {
      unawaited(_stopDraft(oldWidget.pendingVoice!));
    }
  }

  Future<void> _playPreview(TtsService tts) async {
    if (widget.pendingVoice case final pending?) {
      if (_requested) return _stopDraft(pending);
      final epoch = ++_epoch;
      setState(() {
        _requested = true;
        _error = null;
      });
      final choice = pending.choice;
      try {
        final audio = await tts.voiceCreation.audition(
          'desktop',
          choice.draft,
          choice.take,
          widget.value,
          preview: '$_previewId-$epoch',
          target: pending.recoveryTarget,
        );
        if (!mounted || _epoch != epoch) return;
        final player = _player ??= AudioPlayer();
        await player.play(BytesSource(audio, mimeType: 'audio/wav'));
        if (!mounted || _epoch != epoch) return;
        await player.onPlayerComplete.first.timeout(const Duration(seconds: 45));
      } catch (error) {
        if (mounted && epoch == _epoch) setState(() => _error = error is StateError ? error.message : 'Could not play this take. Change voice to try again.');
      } finally {
        if (mounted && epoch == _epoch) setState(() => _requested = false);
      }
      return;
    }
    if (_requested) {
      await tts.stop();
      return;
    }
    _previewService = tts;
    setState(() {
      _requested = true;
      _error = null;
    });
    try {
      await tts.previewZonosVoice(widget.voiceKey, widget.value, messageId: _previewId, isOpen: () => mounted);
      if (mounted) setState(() => _error = tts.lastError);
    } finally {
      if (mounted) setState(() => _requested = false);
    }
  }

  @override
  void dispose() {
    if (_requested && widget.pendingVoice != null) unawaited(_stopDraft(widget.pendingVoice!));
    unawaited(_player?.dispose());
    final tts = _previewService;
    if (tts?.currentMessageId == _previewId) tts?.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.value;
    final tts = context.watch<TtsService?>();
    final canPreview = tts != null && (widget.pendingVoice != null || (tts.canStreamZonos && tts.hasZonosPack));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey(current?.kind),
          initialValue: current?.kind.name ?? '',
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'ZONOS3 accent'),
          items: [
            const DropdownMenuItem(value: '', child: Text('Off · use the voice’s own accent')),
            for (final accent in ZonosAccentKind.values) DropdownMenuItem(value: accent.name, child: Text(accent.label)),
          ],
          onChanged: (id) {
            if (id == null || id.isEmpty) {
              widget.onChanged(null);
            } else {
              final kind = ZonosAccentKind.values.byName(id);
              final strength = current != null && current.kind.defaultStrength == kind.defaultStrength ? current.strength : kind.defaultStrength;
              widget.onChanged((kind: kind, strength: strength));
            }
          },
        ),
        if (current != null) ...[
          const SizedBox(height: 8),
          DropdownButtonFormField<double>(
            key: ValueKey(current.strength),
            initialValue: current.strength,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Accent strength'),
            items: [
              for (final strength in zonosAccentStrengths.where((s) => s <= 2))
                DropdownMenuItem(value: strength, child: Text('${strength.toStringAsFixed(1)}×')),
              const DropdownMenuItem<double>(enabled: false, child: Text('Advanced')),
              for (final strength in zonosAccentStrengths.where((s) => s > 2))
                DropdownMenuItem(value: strength, child: Text('${strength.toStringAsFixed(1)}×')),
            ],
            onChanged: (strength) {
              if (strength != null) widget.onChanged((kind: current.kind, strength: strength));
            },
          ),
          const SizedBox(height: 6),
          const Text('Accent effects vary by voice. If speech cuts out or sounds distorted, lower the strength or choose Off.'),
        ],
        if (canPreview)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              icon: Icon(_requested ? Icons.stop_circle_outlined : Icons.play_circle_outline),
              label: Text(
                _requested
                    ? 'Stop preview'
                    : (widget.pendingVoice != null
                          ? 'Preview this voice'
                          : widget.voiceKey?.startsWith('zonos-ref-') == true
                          ? 'Play a test line'
                          : 'Preview voice'),
              ),
              onPressed: () => _playPreview(tts),
            ),
          )
        else
          const Text('Enable ZONOS3 and download its model in Voice & Media to hear a preview.'),
        if (canPreview && tts.zonosSteeringReady == false) const Text('Accent steering is unavailable. Repair the ZONOS3 model in Voice & Media.'),
        if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      ],
    );
  }
}
