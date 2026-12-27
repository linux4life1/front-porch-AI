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
  int _sequence = 0;
  String? _active;
  int? _drag;
  bool get _playing => _active != null;
  String? _error;

  void _stop() {
    final id = _active;
    _active = null;
    if (id != null && widget.tts?.currentMessageId == id) unawaited(widget.tts!.stop());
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
      setState(_stop);
      return;
    }
    final id = 'expression-preview-${identityHashCode(this)}-${++_sequence}';
    bool ownsPreview() => mounted && _active == id;
    setState(() {
      _error = null;
      _active = id;
    });
    try {
      await tts.previewZonosVoice(null, null, messageId: id, isOpen: ownsPreview, expression: true);
      if (ownsPreview()) _error = tts.lastError;
    } catch (e) {
      if (ownsPreview()) _error = 'Could not play the voice preview.';
    } finally {
      if (ownsPreview()) setState(() => _active = null);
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
