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

import 'dart:async';

import 'package:front_porch_ai/services/story/story_audio.dart';
import 'package:front_porch_ai/services/story/story_output.dart';
import 'package:front_porch_ai/ui/theme/studio_colors.dart';

import 'book_page.dart';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/story_narration_service.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';

Future<void> showVoiceOffDialog(BuildContext context) {
  return showWarmDialog<void>(
    context,
    title: 'Voice is off',
    icon: Icons.volume_off_outlined,
    content: const Text(
      'Reading aloud needs the voice engine. Turn it on under '
      'Settings → Voice & Media → Text-to-Speech, then tap Read to me '
      'again.',
    ),
    actions: [warmDialogCancel(context, label: 'OK')],
  );
}

typedef ReadingSection = ({BookPage page, String text, Map<int, StoryDialogue> directions});
typedef SpokenWord = ({int act, int scene, int start, int end});

class StoryReadAlong {
  bool isReading = false;
  bool preparing = false;
  bool paused = false;
  bool stopped = false;
  AudioPlayer? _player;
  StoryOutput? _output;
  bool _switching = false;

  Future<void> togglePause(VoidCallback changed, {bool stopOnly = false}) async {
    final output = _output;
    if (output != null) {
      paused = stopOnly || !paused;
      stopped = stopOnly;
      output.pause(paused);
      changed();
      return;
    }
    final player = _player;
    if (player == null || _switching) return;
    _switching = true;
    try {
      if (!paused) {
        await player.pause();
      } else if (!stopOnly) {
        await player.resume();
      }
      if (!identical(player, _player)) return;
      paused = stopOnly || !paused;
      stopped = stopOnly;
      changed();
    } finally {
      _switching = false;
    }
  }

  int _session = 0;
  final word = ValueNotifier<SpokenWord?>(null);
  Completer<void>? _end;

  Future<void> run({
    required TtsService tts,
    required List<StoryCastMember> cast,
    required List<ReadingSection> sections,
    required VoidCallback changed,
    required void Function(SpokenWord?) bookmark,
    int? resumeOffset,
    required void Function(BookPage page, int offset) follow,
  }) async {
    final id = ++_session;
    bool active() => id == _session;
    isReading = true;
    preparing = true;
    changed();
    Object? failure;
    Future<StoryAudio?> prepare(ReadingSection s, int offset) async {
      try {
        final audio = await StoryNarrationService.render(
          s.text,
          s.page.type == BookPageType.prose ? cast : const [],
          tts,
          isCancelled: () => !active(),
          from: offset,
          incremental: true,
          directions: s.directions,
        );
        if (!active() && audio != null) {
          await discardStoryAudio(audio.file);
          return null;
        }
        return audio;
      } catch (error) {
        failure = error;
        return null;
      }
    }

    Future<StoryAudio?>? pending;
    final zonos = tts.usesZonos;
    StoryOutput? output;
    try {
      var i = 0;
      var offset = resumeOffset ?? (sections.isEmpty ? 0 : sections.first.page.sceneOffset);
      while (active() && i < sections.length) {
        final s = sections[i];
        final audio = await (pending ?? prepare(s, offset));
        pending = null;
        if (audio == null) {
          if (!active()) break;
          if (failure != null) throw failure!;
          if (!tts.castSettings.ttsNarrateQuotedOnly) throw StateError('No audio was generated for this passage.');
          i++;
          if (i < sections.length) offset = sections[i].page.sceneOffset;
          continue;
        }
        try {
          if (!active()) break;
          final start = offset;
          if (audio.next != null) {
            offset = audio.next!;
          } else {
            i++;
            if (i < sections.length) offset = sections[i].page.sceneOffset;
          }
          if (i < sections.length) pending = prepare(sections[i], offset);
          if (zonos != tts.usesZonos) throw StateError('Speech settings changed. Restart narration.');
          if (zonos) output ??= StoryOutput.open(tts.zonosRate);
          if (output != null) {
            _output = output;
            await output.append(audio, active, (cue) {
              if (!active()) return;
              if (cue == null) {
                if (preparing) {
                  preparing = false;
                  changed();
                }
                word.value = null;
                if (start == 0 || s.page.type != BookPageType.prose) follow(s.page, start);
              } else if (s.page.type == BookPageType.prose) {
                final next = (act: s.page.actIndex!, scene: s.page.sceneIndex!, start: cue.start, end: cue.end);
                follow(s.page, cue.start);
                word.value = next;
                bookmark(next);
              }
            });
            continue;
          }
          final player = await AudioPlayback.create();
          if (player == null) throw StateError(AudioPlayback.missingMessage);
          if (!active()) {
            await player.dispose();
            break;
          }
          if (s.page.type != BookPageType.prose || word.value?.act != s.page.actIndex || word.value?.scene != s.page.sceneIndex) {
            follow(s.page, start);
          }
          final done = _end = Completer<void>();
          final complete = player.onPlayerComplete.listen((_) {
            if (!done.isCompleted) done.complete();
          });
          final position = player.onPositionChanged.listen((time) {
            if (!active() || s.page.type != BookPageType.prose) return;
            final cue = audio.at(time.inMilliseconds);
            if (cue == null) return;
            final next = (act: s.page.actIndex!, scene: s.page.sceneIndex!, start: cue.start, end: cue.end);
            if (word.value == next) return;
            follow(s.page, cue.start);
            word.value = next;
            bookmark(next);
          });
          try {
            await player.play(DeviceFileSource(audio.file.path));
            if (!active()) break;
            _player = player;
            preparing = false;
            changed();
            await done.future;
          } finally {
            if (active()) {
              _player = null;
              paused = stopped = false;
              preparing = true;
              changed();
            }
            await position.cancel();
            await complete.cancel();
            if (identical(_end, done)) _end = null;
            await player.dispose();
            if (active()) word.value = null;
          }
        } finally {
          await discardStoryAudio(audio.file);
        }
      }
      await output?.drain(active);
      if (active()) bookmark(null);
    } finally {
      if (active()) {
        stop();
        changed();
      }
      output?.close();
      final unused = await pending;
      if (unused != null) await discardStoryAudio(unused.file);
    }
  }

  void stop() {
    _session++;
    _output?.pause(true);
    _output = null;
    isReading = false;
    preparing = paused = stopped = false;
    _player = null;
    word.value = null;
    if (_end?.isCompleted == false) _end!.complete();
    _end = null;
  }

  void dispose() {
    stop();
    word.dispose();
  }
}

class StorySpeechScope extends InheritedNotifier<ValueNotifier<SpokenWord?>> {
  const StorySpeechScope({super.key, required super.notifier, required super.child});
}

class NarratedText extends StatelessWidget {
  const NarratedText(this.text, {super.key, required this.act, required this.scene, required this.offset, required this.style, this.selectable = false});
  final String text;
  final int act, scene, offset;
  final TextStyle style;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    final word = context.dependOnInheritedWidgetOfExactType<StorySpeechScope>()?.notifier?.value;
    if (word == null || word.act != act || word.scene != scene || word.start >= offset + text.length || word.end <= offset) {
      return selectable ? SelectableText(text, style: style) : Text(text, style: style);
    }
    final start = (word.start - offset).clamp(0, text.length);
    final end = (word.end - offset).clamp(start, text.length);
    final span = TextSpan(
      style: style,
      children: [
        TextSpan(text: text.substring(0, start)),
        TextSpan(
          text: text.substring(start, end),
          style: TextStyle(color: StudioColors.amberInkOf(context), backgroundColor: StudioColors.amberOf(context)),
        ),
        TextSpan(text: text.substring(end)),
      ],
    );
    if (selectable) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        final box = context.findRenderObject();
        if (box is! RenderBox || !box.attached) return;
        final y = box.localToGlobal(Offset.zero).dy;
        if (y < 0 || y + box.size.height > MediaQuery.sizeOf(context).height - 80) {
          Scrollable.ensureVisible(context, alignment: .2, duration: const Duration(milliseconds: 180));
        }
      });
      return SelectableText.rich(span);
    }
    return Text.rich(span);
  }
}
