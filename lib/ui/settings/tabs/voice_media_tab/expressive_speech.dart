// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:front_porch_ai/services/storage/settings/tts_settings.dart';
import 'package:front_porch_ai/services/tts_service.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';

class ExpressiveSpeech extends StatefulWidget {
  const ExpressiveSpeech({super.key, required this.settings, required this.tts});
  final TtsSettings settings;
  final TtsService? tts;

  @override
  State<ExpressiveSpeech> createState() => _ExpressiveSpeechState();
}

class _ExpressiveSpeechState extends State<ExpressiveSpeech> {
  late final _id = 'expression-preview-${identityHashCode(this)}';
  int? _drag;
  bool _playing = false;
  String? _error;

  void _stop() {
    _playing = false;
    if (widget.tts?.currentMessageId == _id) unawaited(widget.tts!.stop());
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  Future<void> _preview() async {
    final tts = widget.tts;
    if (tts == null) return;
    if (_playing) {
      _stop();
      return;
    }
    setState(() {
      _error = null;
      _playing = true;
    });
    try {
      await tts.previewZonosVoice(null, null, messageId: _id, isOpen: () => mounted && _playing, expression: true);
      if (mounted) _error = tts.lastError;
    } catch (e) {
      if (mounted) _error = 'Could not play the voice preview.';
    } finally {
      if (mounted) setState(() => _playing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    final mode = s.speechMode;
    final strength = _drag ?? s.expressionIntensity;
    final muted = TextStyle(fontSize: 13, height: 1.4, color: AppColors.textSecondary(context));
    final ready = s.expressionEngine == 'zonos3' && s.ttsEnabled && widget.tts?.supportsDelivery == true;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.cardOf(context), borderRadius: BorderRadius.circular(8)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Expressive speech',
                  style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.textPrimary(context)),
                ),
              ),
              Semantics(
                label: 'Expressive speech',
                child: DropdownButton<SpeechMode>(
                  value: mode,
                  dropdownColor: AppColors.cardOf(context),
                  items: const [
                    DropdownMenuItem(value: SpeechMode.off, child: Text('Off')),
                    DropdownMenuItem(value: SpeechMode.automatic, child: Text('Automatic')),
                    DropdownMenuItem(value: SpeechMode.directed, child: Text('Directed')),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    _stop();
                    setState(() => _error = null);
                    unawaited(s.setExpression(mode: value.name));
                  },
                ),
              ),
            ],
          ),
          Text(s.expressionHelp, style: muted),
          if (mode != SpeechMode.off) ...[
            const SizedBox(height: 8),
            Text(s.expressionNote(ready: ready), style: muted),
            if (s.expressionEngine != 'plain') ...[
              Row(
                children: [
                  Text('Intensity', style: muted),
                  Expanded(
                    child: Semantics(
                      label: 'Expression intensity',
                      child: Slider(
                        value: strength.toDouble(),
                        min: 0,
                        max: 100,
                        divisions: 20,
                        activeColor: AppColors.formAccentOf(context),
                        semanticFormatterCallback: (v) => '${v.round()}%',
                        onChanged: (value) => setState(() => _drag = value.round()),
                        onChangeEnd: (value) {
                          _stop();
                          unawaited(s.setExpression(intensity: value.round()));
                          setState(() => _drag = null);
                        },
                      ),
                    ),
                  ),
                  Text('$strength%', style: muted),
                ],
              ),
              if (ready)
                OutlinedButton.icon(
                  onPressed: _preview,
                  icon: Icon(_playing ? Icons.stop : Icons.play_arrow),
                  label: Text(_playing ? 'Stop preview' : 'Hear example'),
                ),
              if (_error != null)
                Semantics(
                  liveRegion: true,
                  child: Text(_error!, style: muted.copyWith(color: StatusColors.dangerOf(context))),
                ),
            ],
          ],
        ],
      ),
    );
  }
}
