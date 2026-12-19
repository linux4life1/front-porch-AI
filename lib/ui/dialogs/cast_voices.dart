// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/services/chat/scenario_opening.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../models/models.dart';
import '../../models/zonos_accent.dart';
import '../../services/chat/cast_handoff.dart';
import '../../services/chat/scenario_speech.dart';
import '../../services/chat/scenario_turn.dart';
import '../../services/services.dart';
import '../../services/tts/voice_creation/cast_voice_save.dart';
import '../widgets/character_voice_picker.dart';
import '../widgets/warm_dialog.dart';
import 'create_voice_button.dart';

const castModes = {
  'fixed': 'Assigned voices only',
  'suggest': 'Suggest new speakers',
  'auto': 'Auto-assign existing voices',
  'narrator': 'Narrator only',
};

class CastEditorButton extends StatelessWidget {
  const CastEditorButton({
    super.key,
    required this.cast,
    required this.opening,
    this.name,
    this.setting,
    this.description,
    this.personality,
    required this.narrator,
    this.accent,
    required this.onChanged,
  });
  final ScenarioCast cast;
  final TextEditingController opening;
  final TextEditingController? name, setting, description, personality;
  final String narrator;
  final ZonosAccent? accent;
  final ValueChanged<ScenarioCast> onChanged;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    icon: const Icon(Icons.record_voice_over_outlined, size: 18),
    label: Text(cast.roles.isEmpty ? 'Cast voices' : 'Cast voices (${cast.roles.length})'),
    onPressed: () async {
      final source = ScenarioOpening(
        opening.text,
        ScenarioCardSnapshot(
          setting: setting?.text ?? '',
          rules: '',
          description: description?.text ?? '',
          personality: personality?.text ?? '',
          examples: '',
        ),
        name?.text ?? '',
        context.read<UserPersonaService?>()?.persona.name ?? 'User',
      );
      final result = await showWarmDialogOf<ScenarioCast>(
        context,
        builder: (_) => CastVoicesDialog(initial: source.forChat(cast), text: source.text, narrator: narrator, accent: accent),
      );
      if (context.mounted && result != null) onChanged(source.forCard(result));
    },
  );
}

class CastMessageButton extends StatelessWidget {
  const CastMessageButton({super.key, required this.chat, required this.message});
  final ChatService chat;
  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final turn = ScenarioTurn(chat.sessionStore, message, chat.sceneGuestCards);
    if (turn.snapshot == null) return const SizedBox.shrink();
    final suggestion = chat.isTurnBusy ? null : turn.suggestedName;
    return IconButton(
      tooltip: suggestion == null ? 'Cast voices' : 'Cast voices · Add $suggestion',
      icon: Badge(isLabelVisible: suggestion != null, child: const Icon(Icons.record_voice_over_outlined, size: 17)),
      visualDensity: VisualDensity.compact,
      onPressed: () => showWarmDialogOf(
        context,
        builder: (_) => CastVoicesDialog(initial: turn.cast, text: turn.text, narrator: turn.host?.ttsVoice, turn: turn, chat: chat),
      ),
    );
  }
}

class CastVoicesDialog extends StatefulWidget {
  const CastVoicesDialog({super.key, required this.initial, required this.text, this.narrator, this.accent, this.turn, this.chat});
  final ScenarioCast initial;
  final String text;
  final String? narrator;
  final ZonosAccent? accent;
  final ScenarioTurn? turn;
  final ChatService? chat;
  @override
  State<CastVoicesDialog> createState() => _CastVoicesDialogState();
}

class _CastVoicesDialogState extends State<CastVoicesDialog> {
  late final String? baseline;
  late final roles = [...widget.initial.roles];
  late String mode = widget.initial.mode;
  late final picks = {...(widget.turn?.picks ?? widget.initial.opening)};
  String? expanded;
  int aliasVersion = 0;
  String? error;
  bool busy = false;
  bool get inChat => widget.turn != null;
  TtsService? tts;
  late final preview = 'cast-${const Uuid().v4()}';
  bool playing = false;
  @override
  void initState() {
    super.initState();
    // Capture the baseline when the dialog opens, before a second client edits.
    baseline = widget.turn?.baseline;
  }

  @override
  void dispose() {
    if (playing && tts?.currentMessageId == preview) unawaited(tts?.stop());
    super.dispose();
  }

  List<String> get available => tts?.activeVoices.map((v) => v.id).toList() ?? const [];
  ScenarioCast get draft => ScenarioCast(mode: mode, roles: roles, opening: inChat ? const {} : picks);
  ScenarioSpeech get plan =>
      widget.turn?.plan(available, draft: draft, choices: picks, tts: tts) ??
      planScenarioSpeech(
        widget.text,
        draft,
        available: available,
        narrator: castNarration(tts, draft, widget.narrator),
        ignoreAsterisks: tts?.ignoreAsterisks ?? false,
        effectiveNarrator: mode == 'auto' ? tts?.castNarrator(widget.narrator) : null,
        picks: picks,
        editing: true,
      );

  void change(VoidCallback edit) {
    setState(() {
      error = null;
      edit();
    });
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is FormatException
              ? e.message
              : e is StateError
              ? e.message
              : 'Could not save. Check the voice library and retry.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> accept({bool reset = false}) => run(() async {
    if (!inChat && mode != 'narrator') {
      final live = plan.dialogue.map((d) => d.key).toSet();
      picks.removeWhere((key, _) => !live.contains(key));
    }
    final result = reset ? null : ScenarioCast.parse(draft.toJson());
    if (widget.turn case final turn?) {
      if (widget.chat!.isTurnBusy) throw StateError('Wait for the reply to finish.');
      await turn.apply(baseline!, result, picks, available, tts: tts);
    }
    if (mounted) Navigator.pop(context, result);
  });

  Future<void> audition(ScenarioSpeech speech) async {
    final service = tts!;
    if (playing) {
      await service.stop();
      return;
    }
    setState(() => playing = true);
    try {
      await service.speakCast(
        speech.parts,
        messageId: preview,
        narrator: widget.narrator,
        accent: widget.turn?.host?.zonosAccent ?? widget.accent,
        isCurrent: () => mounted && (widget.turn?.current ?? true),
      );
      if (mounted && service.lastError != null) setState(() => error = service.lastError);
    } finally {
      if (mounted) setState(() => playing = false);
    }
  }

  void add([String name = '']) => change(() {
    final id = const Uuid().v4();
    expanded = id;
    roles.add(VoiceRole(id, name, '', ''));
  });

  void update(VoiceRole r, {String? name, String? aliases, String? voice}) {
    final index = roles.indexWhere((e) => e.id == r.id);
    if (index < 0) return;
    final current = roles[index];
    change(() => roles[index] = VoiceRole(r.id, name ?? current.name, aliases ?? current.aliases, voice ?? current.voice));
  }

  Future<bool> confirm(String title, String message, String action) async =>
      await showWarmDialog<bool>(
        context,
        title: title,
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(action)),
        ],
      ) ??
      false;

  Future<void> saveVoice(VoiceRole role, DesktopVoiceSelection take) async {
    if (!await confirm(
      'Save voice to library?',
      'This uses one of 64 shared voice slots. The voice stays in the library even if you cancel the cast edit.',
      'Save voice',
    )) {
      take.discard();
      return;
    }
    if (!mounted) return;
    await run(() async {
      final id = await take.tts.voiceCreation.saveCastVoice('desktop', take.choice);
      if (mounted) update(role, voice: id);
    });
  }

  Future<void> invite(VoiceRole role) async {
    if (!await confirm(
          'Invite ${role.name}?',
          'The matching library character will join as a guest and take a turn. Use Promote on their avatar for full membership.',
          'Invite guest',
        ) ||
        !mounted) {
      return;
    }
    await run(() async {
      if (baseline != widget.turn!.baseline) throw StateError('Reopen Cast voices to see the current cast.');
      await inviteCastRole(widget.chat!, widget.turn!, role);
      if (mounted) Navigator.pop(context);
    });
  }

  Widget roleEditor(VoiceRole r, List<String> suggestions) {
    final voices = tts?.characterVoices ?? [];
    final known = voices.where((v) => v.id == r.voice).firstOrNull;
    final title = r.name.trim().isEmpty ? 'New speaker' : r.name;
    final open = r.id == expanded;
    return Card(
      key: ValueKey(r.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            title: Text(title),
            subtitle: Text(r.voice.isEmpty ? 'Narrator' : known?.name ?? 'Unavailable · choose a replacement'),
            trailing: Icon(open ? Icons.expand_less : Icons.expand_more),
            onTap: () => change(() => expanded = open ? null : r.id),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    initialValue: r.name,
                    autofocus: r.name.isEmpty,
                    maxLength: 64,
                    decoration: const InputDecoration(labelText: 'Speaker', counterText: ''),
                    onChanged: (s) => update(r, name: s),
                  ),
                  TextFormField(
                    key: ValueKey((r.id, aliasVersion)),
                    initialValue: r.aliases,
                    maxLength: 256,
                    decoration: const InputDecoration(labelText: 'Aliases (comma-separated)', counterText: ''),
                    onChanged: (s) => update(r, aliases: s),
                  ),
                  const SizedBox(height: 12),
                  if (suggestions.isNotEmpty)
                    Wrap(
                      children: [
                        for (final alias in suggestions.take(8))
                          TextButton(
                            onPressed: () {
                              aliasVersion++;
                              update(r, aliases: [if (r.aliases.isNotEmpty) r.aliases, alias].join(', '));
                            },
                            child: Text('Use $alias as an alias'),
                          ),
                      ],
                    ),
                  CharacterVoicePicker(
                    value: r.voice,
                    forCast: true,
                    globalOverride: 'Narrator',
                    onChanged: (voice) => update(r, voice: voice),
                  ),
                  CreateVoiceButton(
                    characterName: title,
                    voiceFor: title,
                    accent: null,
                    saveAction: 'Save voice',
                    onSelected: (take) => saveVoice(r, take),
                  ),
                  Wrap(
                    children: [
                      if (inChat && widget.initial.roles.any((e) => e.id == r.id && e.name == r.name && e.aliases == r.aliases))
                        TextButton(onPressed: () => invite(r), child: const Text('Invite guest')),
                      TextButton(
                        onPressed: () => change(() {
                          roles.remove(r);
                          picks.removeWhere((_, v) => v == r.id);
                        }),
                        child: const Text('Remove speaker'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    tts = context.watch<TtsService?>();
    final speech = plan;
    final enabled = context.watch<StorageService?>()?.ttsSettings.ttsEnabled == true && tts != null;
    return PopScope(
      canPop: !busy,
      child: WarmDialog(
        title: 'Cast voices',
        icon: Icons.record_voice_over_outlined,
        width: 510,
        content: SingleChildScrollView(
          child: AbsorbPointer(
            absorbing: busy,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  inChat
                      ? 'Changes apply to this chat. Assigning a voice leaves the story unchanged.'
                      : 'New chats start with these voices. The narrator reads unassigned lines.',
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: mode,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Playback'),
                  items: [for (final e in castModes.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                  onChanged: (v) => change(() => mode = v!),
                ),
                if (mode == 'auto') const Text('New speakers borrow an available voice. No voices will be created.'),
                const SizedBox(height: 8),
                for (final r in roles) roleEditor(r, speech.suggestions),
                if (roles.length < maxCastRoles)
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(icon: const Icon(Icons.add, size: 16), onPressed: () => add(), label: const Text('Add speaker')),
                      for (final name in speech.suggestions.take(8)) ActionChip(label: Text('Add $name'), onPressed: () => add(name)),
                    ],
                  ),
                const Divider(height: 28),
                Text(inChat ? 'This reply' : 'Opening message', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 6),
                Text(widget.text.isEmpty ? 'Write the opening in Dialogue to preview it here.' : widget.text),
                if (!enabled) const Text('Enable text-to-speech in Voice & Media to listen.'),
                OutlinedButton.icon(
                  icon: Icon(playing ? Icons.stop : Icons.play_arrow),
                  onPressed: enabled && widget.text.isNotEmpty ? () => audition(speech) : null,
                  label: Text(
                    playing
                        ? 'Stop'
                        : inChat
                        ? 'Preview reply'
                        : 'Preview opening',
                  ),
                ),
                for (final d in speech.dialogue) ...[
                  const SizedBox(height: 10),
                  Text(d.text, style: Theme.of(context).textTheme.bodyMedium),
                  DropdownButtonFormField<String>(
                    key: ValueKey((d.key, picks[d.key], d.role)),
                    initialValue: picks[d.key] ?? '?',
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Assign speaker'),
                    items: [
                      DropdownMenuItem(
                        value: '?',
                        child: Text('Automatic · ${d.automatic ?? 'Narrator'}', overflow: TextOverflow.ellipsis),
                      ),
                      const DropdownMenuItem(value: '', child: Text('Narrator')),
                      for (final r in roles)
                        DropdownMenuItem(
                          value: r.id,
                          child: Text(r.name.isEmpty ? 'New speaker' : r.name, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) => change(() {
                      if (v == '?') {
                        picks.remove(d.key);
                      } else {
                        picks[d.key] = v!;
                      }
                    }),
                  ),
                ],
                if (inChat) TextButton(onPressed: () => accept(reset: true), child: const Text('Reset cast and this reply')),
              ],
            ),
          ),
        ),
        actions: [
          if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          TextButton(onPressed: busy ? null : () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: busy ? null : () => accept(), child: Text(inChat ? 'Save for chat' : 'Apply voices')),
        ],
      ),
    );
  }
}
