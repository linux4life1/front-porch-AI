// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show TextInputFormatter;
import 'package:uuid/uuid.dart';

import '../../models/zonos_accent.dart';
import '../../services/tts/voice_creation/voice_creation.dart';
import '../../services/tts/zonos_model_pack.dart';
import '../../services/tts/zonos_voice_catalog.dart';
import '../../services/tts_service.dart';
import '../theme/app_colors.dart';
import 'desktop_voice_selection.dart';
import 'voice_setup_panel.dart';

export 'desktop_voice_selection.dart';

class CreateVoiceDialog extends StatefulWidget {
  const CreateVoiceDialog({super.key, this.previous, required this.tts, required this.accent, required this.saveAction, this.voiceFor, this.characterName});
  final DesktopVoiceSelection? previous;
  final TtsService tts;
  final ZonosAccent? accent;
  final String saveAction;
  final String? voiceFor;
  final String? characterName;

  @override
  State<CreateVoiceDialog> createState() => _CreateVoiceDialogState();
}

class _CreateVoiceDialogState extends State<CreateVoiceDialog> {
  final _id = const Uuid().v4();
  final _description = TextEditingController();
  final _name = TextEditingController();
  final _audio = AudioPlayer();
  final _generateControl = FocusNode();
  final _sampleControl = FocusNode();
  final _dialogueControl = FocusNode();
  final _playbackStop = FocusNode();
  final _statusControl = FocusNode(skipTraversal: true);
  FocusNode? _operationStart;
  final _numbers = <String, int>{};
  int _serial = 0;
  final _takes = <String, ({VoiceDesigner provider, String description})>{};
  final _auditioned = <String>{};
  late final StreamSubscription<void> _completion;
  VoiceDesigner? _selectedProvider;
  String? _selected;
  String? _operation;
  ({VoiceDesigner provider, String description})? _generating;
  String? _status;
  String? _error;
  bool _playing = false;
  bool _dialoguePlaying = false;
  bool _closedWithSelection = false;
  bool _requestedTake = false;
  int _epoch = 0;
  bool _loading = true;
  VoiceCreation get _creator => widget.tts.voiceCreation;

  @override
  void initState() {
    super.initState();
    _selectedProvider = _creator.setupProvider;
    _description.text = widget.previous?.description ?? '';
    _name.text = widget.previous?.name ?? String.fromCharCodes((widget.characterName ?? widget.voiceFor ?? '').trim().runes.take(80));
    _completion = _audio.onPlayerComplete.listen((_) {
      if (!mounted || !_playing) return;
      if (_playbackStop.hasFocus) _playbackStart.requestFocus();
      setState(() {
        _playing = false;
        _status = 'Playback finished.';
      });
    });
    widget.tts.addListener(_ttsChanged);
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      await _creator.refresh();
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not check the voice models.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _ttsChanged() {
    _selectedProvider = _creator.setupProvider ?? _selectedProvider;
    if (widget.tts.isSpeaking && _playing) unawaited(_stop());
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _epoch++;
    widget.tts.removeListener(_ttsChanged);
    unawaited(_completion.cancel());
    unawaited(_audio.dispose());
    if (_requestedTake && !_closedWithSelection) unawaited(_creator.discard('desktop', _id));
    _description.dispose();
    _name.dispose();
    _generateControl.dispose();
    _sampleControl.dispose();
    _dialogueControl.dispose();
    _playbackStop.dispose();
    _statusControl.dispose();
    super.dispose();
  }

  VoiceDesigner? get _provider {
    if (_selectedProvider case final selected?) return selected;
    for (final designer in [VoiceDesigner.qwen, VoiceDesigner.moss]) {
      if (_creator.modelStatus(designer)?.phase == ZonosModelPhase.ready) return designer;
    }
    return VoiceDesigner.qwen;
  }

  Future<void> _run(String take, String status, Future<void> Function(bool Function()) action) async {
    if (_operation != null) return;
    final epoch = ++_epoch;
    bool current() => mounted && epoch == _epoch;
    setState(() {
      _operation = take;
      _status = status;
      _error = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (current() && _operation != null) _statusControl.requestFocus();
    });
    try {
      await action(current);
    } on VoiceGenerationInterrupted {
      if (current()) setState(() => _status = 'Voice creation stopped.');
    } catch (error) {
      if (current()) {
        setState(() {
          _status = null;
          if (error is StateError && error.message.contains('expired')) {
            _reconcile(take);
          }
          _error = switch (error) {
            StateError(:final message) => message,
            FormatException(:final message) => message,
            _ => 'Could not finish this voice request. Try again.',
          };
        });
      }
    } finally {
      if (current()) {
        setState(() {
          _operation = null;
          _generating = null;
        });
      }
    }
  }

  void _reconcile(String operation) {
    final ids = _creator.retainedTakes('desktop', _id);
    _takes.removeWhere((id, _) => !ids.contains(id));
    _numbers.removeWhere((id, _) => !ids.contains(id));
    _auditioned.removeWhere((id) => !ids.contains(id));
    if (ids.contains(operation) && !_takes.containsKey(operation) && _generating != null) {
      _takes[operation] = _generating!;
      _numbers[operation] = ++_serial;
    }
    if (!_takes.containsKey(_selected)) _selected = _takes.keys.firstOrNull;
    _generating = null;
  }

  Future<void> _generate() async {
    final provider = _provider;
    if (provider == null) return;
    final description = _description.text;
    final id = const Uuid().v4();
    await _stop();
    if (!mounted) return;
    _operationStart = _generateControl;
    await _run(id, 'Generating voice…', (current) async {
      _generating = (provider: provider, description: description);
      final retained = _selected;
      _requestedTake = true;
      await _creator.generate('desktop', _id, id, provider, description, retain: retained);
      if (!current()) return;
      setState(() {
        _reconcile(id);
        _selected = id;
        _status = 'Take $_serial selected.';
      });
    });
  }

  Future<void> _play(bool dialogue) async {
    final currentTake = _selected;
    if (currentTake == null) return;
    await _stop();
    if (!mounted || currentTake != _selected) return;
    _operationStart = dialogue ? _dialogueControl : _sampleControl;
    await _run(currentTake, dialogue ? 'Preparing dialogue…' : 'Preparing sample…', (current) async {
      final Uint8List wav = dialogue ? await _creator.audition('desktop', _id, currentTake, widget.accent) : _creator.sample('desktop', _id, currentTake);
      if (!current()) return;
      await _audio.setSource(BytesSource(wav, mimeType: 'audio/wav'));
      if (!current()) return;
      await _audio.resume();
      if (!current()) {
        await _audio.stop();
        return;
      }
      setState(() {
        if (dialogue) _auditioned.add(currentTake);
        _playing = true;
        _dialoguePlaying = dialogue;
        _status = dialogue ? 'Playing dialogue.' : 'Playing sample.';
      });
    });
  }

  Future<void> _stop() async {
    await _audio.stop();
    if (mounted && _playing) setState(() => _playing = false);
  }

  FocusNode get _playbackStart => _dialoguePlaying ? _dialogueControl : _sampleControl;

  Future<void> _stopPlayback() async {
    _playbackStart.requestFocus();
    await _stop();
    if (mounted) setState(() => _status = 'Playback stopped.');
  }

  Future<void> _cancel() async {
    final operation = _operation;
    if (operation == null) return;
    _epoch++;
    _statusControl.requestFocus();
    setState(() => _status = 'Stopping…');
    try {
      await _creator.cancel('desktop', _id, operation);
      await _stop();
      if (mounted) {
        setState(() {
          final generating = _generating != null;
          _reconcile(operation);
          _status = generating && _takes.containsKey(operation) ? 'Take $_serial finished before Stop.' : 'Voice creation stopped.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _status = null;
          _error = 'Could not stop this voice request.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _operation = null);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _operationStart?.requestFocus();
        });
      }
    }
  }

  void _use() {
    final take = _selected;
    final name = _name.text.trim();
    if (take == null || ZonosVoiceCatalog.voiceNameError(name) != null || !_auditioned.contains(take) || _operation != null) return;
    _closedWithSelection = true;
    Navigator.of(context).pop(DesktopVoiceSelection(widget.tts, (draft: _id, take: take, name: name), description: _takes[take]!.description));
  }

  Widget _panel(BuildContext context, String heading, List<Widget> controls) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      border: Border.all(color: AppColors.borderOf(context)),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(heading, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        ...controls,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final provider = _provider;
    final renderer = _creator.rendererStatus.phase;
    final tooLong = utf8.encode(_description.text.trim()).length > 1024;
    final rendererReady = renderer == ZonosModelPhase.ready || renderer == ZonosModelPhase.repair;
    final ready = provider != null && _creator.modelStatus(provider)?.phase == ZonosModelPhase.ready;
    final busy = _operation != null;
    final replace = _takes.length == 2 ? _numbers[_takes.keys.firstWhere((id) => id != _selected)] : null;
    final nameError = ZonosVoiceCatalog.voiceNameError(_name.text);
    final canUseVoice = !busy && _auditioned.contains(_selected) && nameError == null;
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final describe = _panel(context, 'Describe the voice', [
      TextField(
        controller: _description,
        decoration: InputDecoration(
          labelText: 'Voice description',
          hintText: 'A soft alto with clear diction and a measured pace',
          errorMaxLines: 3,
          errorText: tooLong ? 'Shorten the description to 1,024 UTF-8 bytes or fewer.' : null,
        ),
        minLines: 2,
        maxLines: 4,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 8),
      DropdownButtonFormField<VoiceDesigner>(
        isExpanded: true,
        key: ValueKey(provider),
        initialValue: provider,
        decoration: const InputDecoration(labelText: 'Change generator'),
        hint: const Text('Select a voice generator'),
        items: [for (final designer in VoiceDesigner.values) DropdownMenuItem(value: designer, child: Text(designer.label))],
        onChanged: busy || _creator.settingUp ? null : (value) => setState(() => _selectedProvider = value),
      ),
      if (provider != null) VoiceSetupPanel(_creator, provider),
      const ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text('Sample script · English'),
        children: [Align(alignment: Alignment.centerLeft, child: Text(voiceCreationScript))],
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton(
            focusNode: _generateControl,
            onPressed: ready && rendererReady && !_creator.libraryFull && !busy && _description.text.trim().isNotEmpty && !tooLong ? _generate : null,
            child: Text(
              replace != null
                  ? 'Replace take $replace'
                  : _takes.isEmpty
                  ? 'Generate voice'
                  : 'Generate another',
            ),
          ),
          if (busy) OutlinedButton(onPressed: _status == 'Stopping…' ? null : _cancel, child: const Text('Stop')),
        ],
      ),
    ]);
    final audition = _panel(context, 'Audition takes', [
      if (_takes.isEmpty) const Text('Listen in dialogue before choosing a voice. The original sample is optional.'),
      if (_takes.isNotEmpty) ...[
        const SizedBox(height: 8),
        const Text('Takes'),
        Wrap(
          spacing: 8,
          children: [
            for (final entry in _takes.entries)
              ChoiceChip(
                label: Text('Take ${_numbers[entry.key]} · ${entry.value.provider.label}'),
                selected: _selected == entry.key,
                onSelected: busy
                    ? null
                    : (_) async {
                        await _stop();
                        if (mounted) {
                          setState(() {
                            _selected = entry.key;
                            _status = 'Take ${_numbers[entry.key]} selected.';
                          });
                        }
                      },
              ),
          ],
        ),
        if (_takes[_selected] case final take?) Text('Selected description · ${take.description}'),
        Wrap(
          spacing: 8,
          children: [
            FilledButton(focusNode: _dialogueControl, onPressed: busy || !rendererReady ? null : () => _play(true), child: const Text('Hear in dialogue')),
            OutlinedButton(focusNode: _sampleControl, onPressed: busy ? null : () => _play(false), child: const Text('Play original sample')),
          ],
        ),
        Text(
          widget.accent != null && renderer == ZonosModelPhase.repair
              ? 'Dialogue uses the voice’s own accent until the accent files are repaired.'
              : 'Dialogue uses this card’s ZONOS3 accent setting.',
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _name,
          inputFormatters: [TextInputFormatter.withFunction((old, next) => next.text.runes.length > 80 && next.composing.isCollapsed ? old : next)],
          decoration: InputDecoration(labelText: 'Voice name', helperText: 'Use up to 80 characters.', errorText: _name.text.isEmpty ? null : nameError),
          onChanged: (_) => setState(() {}),
        ),
      ] else ...[
        const SizedBox(height: 8),
        const Text('Generate a take to hear it here.'),
      ],
    ]);
    return AlertDialog(
      backgroundColor: AppColors.cardOf(context),
      title: Row(
        children: [
          Expanded(
            child: Focus(autofocus: true, skipTraversal: true, child: Text(widget.voiceFor == null ? 'Create voice' : 'Create voice for ${widget.voiceFor}')),
          ),
          IconButton(tooltip: 'Close', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
        ],
      ),
      scrollable: true,
      content: SizedBox(
        width: wide ? 840 : 580,
        child: _loading
            ? Semantics(liveRegion: true, child: const Text('Checking voice creation on this host…'))
            : !_creator.supported
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Voice creation is unavailable on this host.'),
                  OutlinedButton(onPressed: _load, child: const Text('Retry')),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Saved voices are reusable on this computer. Exporting the card does not include the audio.'),
                  const SizedBox(height: 8),
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: describe),
                        const SizedBox(width: 12),
                        Expanded(child: audition),
                      ],
                    )
                  else ...[
                    describe,
                    const SizedBox(height: 10),
                    audition,
                  ],
                  if (_status case final status?)
                    Focus(
                      focusNode: _statusControl,
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          _operation != null && _creator.operationStatus('desktop', _id, _operation!) == 'queued'
                              ? 'Waiting for the current voice request…'
                              : status,
                        ),
                      ),
                    ),
                  if (_error case final error?)
                    Semantics(
                      liveRegion: true,
                      child: Text(error, style: TextStyle(color: AppColors.negativeAccentOf(context))),
                    ),
                ],
              ),
      ),
      actions: [
        if (_creator.supported && _selected != null && !canUseVoice && !busy)
          Text(!_auditioned.contains(_selected) ? 'Hear this take in dialogue to continue.' : 'Check the voice name to continue.')
        else if (_creator.supported)
          Text('Applies when you choose ${widget.saveAction}.'),
        if (_playing && !busy) OutlinedButton(focusNode: _playbackStop, onPressed: _stopPlayback, child: const Text('Stop')),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(onPressed: canUseVoice ? _use : null, child: const Text('Use this voice')),
      ],
    );
  }
}
