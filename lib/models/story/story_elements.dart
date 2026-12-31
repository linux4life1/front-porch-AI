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

import 'dart:math';

import 'package:front_porch_ai/models/story/story_studio.dart';

final _idRandom = Random();

String newStoryId([String prefix = 's']) =>
    '$prefix${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
    '${_idRandom.nextInt(1 << 20).toRadixString(36)}';

enum PromptTier {
  frontier, // Cloud APIs — full complex JSON
  largLocal, // 70B+ local — simplified JSON
  smallLocal, // 7-13B local — minimal JSON, quality warning
}

class StoryThread {
  String id;
  String name;
  String description;

  StoryThread({required this.id, required this.name, required this.description});

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'description': description};

  factory StoryThread.fromJson(Map<String, dynamic> json) =>
      StoryThread(id: json['id'] ?? '', name: json['name'] ?? '', description: json['description'] ?? '');
}

class StoryCastMember {
  String name;
  String role;
  String description;
  String? voiceSample;
  String? voiceModel; // TTS voice model ID for read-along narration
  Map<String, String> details; // history, story_events, goals, evolution, deep_profile

  String flaw;
  String desire;

  String interview;

  String? portrait;

  StoryCastMember({
    required this.name,
    this.role = '',
    this.description = '',
    this.voiceSample,
    this.voiceModel,
    Map<String, String>? details,
    this.flaw = '',
    this.desire = '',
    this.interview = '',
    this.portrait,
  }) : details = details ?? {};

  Map<String, dynamic> toJson() => {
    'name': name,
    'role': role,
    'description': description,
    if (voiceSample != null) 'voice_sample': voiceSample,
    if (voiceModel != null) 'voice_model': voiceModel,
    'details': details,
    if (flaw.isNotEmpty) 'flaw': flaw,
    if (desire.isNotEmpty) 'desire': desire,
    if (interview.isNotEmpty) 'interview': interview,
    if (portrait != null) 'portrait': portrait,
  };

  factory StoryCastMember.fromJson(Map<String, dynamic> json) => StoryCastMember(
    name: json['name'] ?? '',
    role: json['role'] ?? '',
    description: json['description'] ?? '',
    voiceSample: json['voice_sample'],
    voiceModel: json['voice_model'],
    details: (json['details'] as Map<String, dynamic>?)?.map((k, v) => MapEntry(k, v.toString())) ?? {},
    flaw: json['flaw']?.toString() ?? '',
    desire: json['desire']?.toString() ?? '',
    interview: json['interview']?.toString() ?? '',
    portrait: json['portrait']?.toString(),
  );
}

class StoryLoreEntry {
  String topic;
  String detail;
  List<String> relatedTo;
  int validFromAct;
  int validFromScene;

  StoryLoreEntry({required this.topic, required this.detail, this.relatedTo = const [], this.validFromAct = 1, this.validFromScene = 1});

  Map<String, dynamic> toJson() => {
    'topic': topic,
    'detail': detail,
    'related_to': relatedTo,
    'valid_from_act': validFromAct,
    'valid_from_scene': validFromScene,
  };

  factory StoryLoreEntry.fromJson(Map<String, dynamic> json) => StoryLoreEntry(
    topic: json['topic'] ?? '',
    detail: json['detail'] ?? '',
    relatedTo: (json['related_to'] as List?)?.map((e) => e.toString()).toList() ?? [],
    validFromAct: (json['valid_from_act'] as num?)?.toInt() ?? 1,
    validFromScene: (json['valid_from_scene'] as num?)?.toInt() ?? 1,
  );
}

class StoryStyle {
  String genre;
  String mood;
  String writingGuide;

  String genreBrief;
  String toneBrief;

  StoryStyle({this.genre = '', this.mood = '', this.writingGuide = '', this.genreBrief = '', this.toneBrief = ''});

  Map<String, dynamic> toJson() => {
    'genre': genre,
    'mood': mood,
    'writing_guide': writingGuide,
    if (genreBrief.isNotEmpty) 'genre_brief': genreBrief,
    if (toneBrief.isNotEmpty) 'tone_brief': toneBrief,
  };

  factory StoryStyle.fromJson(Map<String, dynamic> json) => StoryStyle(
    genre: json['genre'] ?? '',
    mood: json['mood'] ?? '',
    writingGuide: json['writing_guide'] ?? '',
    genreBrief: json['genre_brief']?.toString() ?? '',
    toneBrief: json['tone_brief']?.toString() ?? '',
  );
}

class StoryKnot {
  String description;
  String interaction;

  StoryKnot({required this.description, required this.interaction});

  Map<String, dynamic> toJson() => {'description': description, 'interaction': interaction};

  factory StoryKnot.fromJson(Map<String, dynamic> json) => StoryKnot(description: json['description'] ?? '', interaction: json['interaction'] ?? '');
}

class StoryAct {
  int number;
  String title;
  String description;
  List<String> focusThreadIds;
  List<StoryKnot> knots;

  StoryAct({required this.number, this.title = '', this.description = '', this.focusThreadIds = const [], this.knots = const []});

  Map<String, dynamic> toJson() => {
    'number': number,
    'title': title,
    'description': description,
    'focus_thread_ids': focusThreadIds,
    'knots': knots.map((k) => k.toJson()).toList(),
  };

  factory StoryAct.fromJson(Map<String, dynamic> json) => StoryAct(
    number: (json['number'] as num?)?.toInt() ?? 1,
    title: json['title'] ?? '',
    description: json['description'] ?? '',
    focusThreadIds: (json['focus_thread_ids'] as List?)?.map((e) => e.toString()).toList() ?? [],
    knots: (json['knots'] as List?)?.map((e) => StoryKnot.fromJson(e)).toList() ?? [],
  );
}

class SceneCausality {
  String interactionType; // Isolation, Collision, Resonance
  String description;

  SceneCausality({this.interactionType = 'Isolation', this.description = ''});

  Map<String, dynamic> toJson() => {'interaction_type': interactionType, 'description': description};

  factory SceneCausality.fromJson(Map<String, dynamic> json) =>
      SceneCausality(interactionType: json['interaction_type'] ?? 'Isolation', description: json['description'] ?? '');
}

class StoryScene {
  int number;
  String title;
  String description;
  List<String> activeThreadIds;
  String location;
  List<String> castNames;
  int valence; // -10 to +10
  SceneCausality causality;

  String id;

  int sequence;

  String sceneType;

  String lens;

  int tension;
  String valueFrom;
  String valueTo;
  String objective;
  String pov;

  String commitments;
  String entry;
  String exit;

  String summary;

  String placeId;

  StoryScene({
    required this.number,
    this.title = '',
    this.description = '',
    this.activeThreadIds = const [],
    this.location = '',
    this.castNames = const [],
    this.valence = 0,
    SceneCausality? causality,
    this.id = '',
    this.sequence = 0,
    this.sceneType = '',
    this.lens = '',
    this.tension = 0,
    this.valueFrom = '',
    this.valueTo = '',
    this.objective = '',
    this.pov = '',
    this.commitments = '',
    this.entry = '',
    this.exit = '',
    this.summary = '',
    this.placeId = '',
  }) : causality = causality ?? SceneCausality();

  Map<String, dynamic> toJson() => {
    'number': number,
    'title': title,
    'description': description,
    'active_thread_ids': activeThreadIds,
    'location': location,
    'cast_names': castNames,
    'valence': valence,
    'causality': causality.toJson(),
    'id': id,
    'sequence': sequence,
    if (sceneType.isNotEmpty) 'scene_type': sceneType,
    if (lens.isNotEmpty) 'lens': lens,
    if (tension != 0) 'tension': tension,
    if (valueFrom.isNotEmpty) 'value_from': valueFrom,
    if (valueTo.isNotEmpty) 'value_to': valueTo,
    if (objective.isNotEmpty) 'objective': objective,
    if (pov.isNotEmpty) 'pov': pov,
    if (commitments.isNotEmpty) 'commitments': commitments,
    if (entry.isNotEmpty) 'entry': entry,
    if (exit.isNotEmpty) 'exit': exit,
    if (summary.isNotEmpty) 'summary': summary,
    if (placeId.isNotEmpty) 'place_id': placeId,
  };

  factory StoryScene.fromJson(Map<String, dynamic> json) => StoryScene(
    number: (json['number'] as num?)?.toInt() ?? 1,
    title: json['title'] ?? '',
    description: json['description'] ?? '',
    activeThreadIds: (json['active_thread_ids'] as List?)?.map((e) => e.toString()).toList() ?? [],
    location: json['location'] ?? '',
    castNames: (json['cast_names'] as List?)?.map((e) => e.toString()).toList() ?? [],
    valence: (json['valence'] as num?)?.toInt() ?? 0,
    causality: json['causality'] != null ? SceneCausality.fromJson(json['causality']) : SceneCausality(),
    id: json['id']?.toString() ?? '',
    sequence: (json['sequence'] as num?)?.toInt() ?? 0,
    sceneType: json['scene_type']?.toString() ?? '',
    lens: json['lens']?.toString() ?? '',
    tension: ((json['tension'] as num?)?.toInt() ?? 0).clamp(-2, 2),
    valueFrom: json['value_from']?.toString() ?? '',
    valueTo: json['value_to']?.toString() ?? '',
    objective: json['objective']?.toString() ?? '',
    pov: json['pov']?.toString() ?? '',
    commitments: json['commitments']?.toString() ?? '',
    entry: json['entry']?.toString() ?? '',
    exit: json['exit']?.toString() ?? '',
    summary: json['summary']?.toString() ?? '',
    placeId: json['place_id']?.toString() ?? '',
  );
}

class StoryBeat {
  int number;
  String type; // Action, Reaction, Dialogue, Revelation, Resolution
  String description;
  String emotionalShift;
  int valence; // -10 to +10
  int pacing; // 0=Slow, 1=Balanced, 2=Fast

  String initiator;
  String reactor;
  String subtext;
  String anchor;

  StoryBeat({
    required this.number,
    this.type = 'Action',
    this.description = '',
    this.emotionalShift = '',
    this.valence = 0,
    this.pacing = 1,
    this.initiator = '',
    this.reactor = '',
    this.subtext = '',
    this.anchor = '',
  });

  Map<String, dynamic> toJson() => {
    'number': number,
    'type': type,
    'description': description,
    'emotional_shift': emotionalShift,
    'valence': valence,
    'pacing': pacing,
    if (initiator.isNotEmpty) 'initiator': initiator,
    if (reactor.isNotEmpty) 'reactor': reactor,
    if (subtext.isNotEmpty) 'subtext': subtext,
    if (anchor.isNotEmpty) 'anchor': anchor,
  };

  factory StoryBeat.fromJson(Map<String, dynamic> json) => StoryBeat(
    number: (json['number'] as num?)?.toInt() ?? 1,
    type: json['type'] ?? 'Action',
    description: json['description'] ?? '',
    emotionalShift: json['emotional_shift'] ?? '',
    valence: (json['valence'] as num?)?.toInt() ?? 0,
    pacing: (json['pacing'] as num?)?.toInt() ?? 1,
    initiator: json['initiator']?.toString() ?? '',
    reactor: json['reactor']?.toString() ?? '',
    subtext: json['subtext']?.toString() ?? '',
    anchor: json['anchor']?.toString() ?? '',
  );
}

/// A direction belongs to a quotation, never to the next speaker. Persist names,
/// not the temporary numbers used in the prompt or engine-specific voice IDs.
class StoryDialogue {
  const StoryDialogue(this.speaker, this.style);
  final String speaker;
  final String? style;
  static const styles = {'neutral', 'whisper', 'loud', 'slow', 'fast', 'happy', 'sad', 'angry', 'scared', 'confused', 'surprised', 'calm'};
  static final quotes = RegExp(r'["“]([^"“”]+)["”]');
  static final scriptLines = RegExp(r"^([A-Z][A-Z .'\-]{0,48}):[ \t]*(.*)$", multiLine: true);
  static final _marker = RegExp(r'\[\[\s*voice\s*:\s*([^\]\n"“”]*)\]\]?[ \t]*', caseSensitive: false);
  static final _partial = RegExp(r'\[\[(?:v(?:o(?:i(?:c(?:e(?:\s*:[^\]\n"“”]*)?)?)?)?)?)?\]?$', caseSensitive: false);
  static String visible(String raw) => raw.contains('[[') ? raw.replaceAll(_marker, '').replaceFirst(_partial, '') : raw;

  static String prompt(List<StoryCastMember> cast, {bool script = false}) {
    if (cast.isEmpty) return '';
    if (script) {
      return '\nKeep the uppercase speaker labels. Immediately after each character label insert one private delivery code, '
          'for example MARA: [[voice:0:whisper]]Stay close. Use 0 for every script line because the label identifies the speaker. '
          'Choose one of ${styles.join(", ")}. Prefer neutral. Leave NARRATOR lines unmarked.';
    }
    final roster = [for (var i = 0; i < cast.length; i++) '${i + 1}=${cast[i].name}'].join(', ');
    return '\nInside the prose prefix each spoken double-quoted passage with [[voice:ID:delivery]], directly before the opening quote. '
        'Example: [[voice:1:whisper]]“Stay close.” Use the actual speaker even when unnamed in the sentence. '
        'IDs: 0=other, $roster. Pick one delivery from ${styles.join(", ")}. Prefer neutral unless the scene calls for more. '
        'Leave narration and non-speech unmarked. Keep the requested output format.';
  }

  static BeatProse decode(String raw, List<StoryCastMember> cast, {bool script = false}) {
    final buffer = StringBuffer();
    final cues = <int, StoryDialogue>{};
    var cursor = 0;
    final input = raw.trim().replaceFirst(_partial, '');
    for (final m in _marker.allMatches(input)) {
      buffer.write(input.substring(cursor, m.start));
      cursor = m.end;
      final fields = m[1]!.split(':');
      final id = int.tryParse(fields.first.trim());
      if (id == null || id < 0 || id > cast.length) continue;
      final style = fields.length == 2 ? fields.last.trim().toLowerCase() : null;
      cues[buffer.length] = StoryDialogue(id == 0 ? '' : cast[id - 1].name, styles.contains(style) ? style : null);
    }
    buffer.write(input.substring(cursor));
    final text = buffer.toString().trimRight();
    if (script) {
      final lines = scriptLines.allMatches(text).toList();
      return BeatProse(draft: text, script: true, dialogue: {for (var i = 0; i < lines.length; i++) i: ?cues[lines[i].end - lines[i][2]!.length]});
    }
    final lines = quotes.allMatches(text).toList();
    return BeatProse(draft: text, dialogue: {for (var i = 0; i < lines.length; i++) i: ?cues[lines[i].start]});
  }

  static Map<int, StoryDialogue> read(dynamic data) {
    final result = <int, StoryDialogue>{};
    if (data is Map<String, dynamic>) {
      for (final e in data.entries) {
        final i = int.tryParse(e.key);
        if (i == null || i < 0) continue;
        if (e.value case {'speaker': final String who, 'style': final style}) {
          result[i] = StoryDialogue(who, style is String && styles.contains(style) ? style : null);
        }
      }
    }
    return result;
  }
}

class BeatProse {
  String? draft;
  String? _final;
  String? get final_ => _final;
  final bool script;
  RegExp get utterances => script ? StoryDialogue.scriptLines : StoryDialogue.quotes;
  Map<int, StoryDialogue> dialogue;
  set final_(String? value) {
    if (dialogue.isNotEmpty) {
      List<String> lines(String? s) => utterances.allMatches(s ?? '').map((m) => m[0]!).toList();
      final old = lines(_final ?? draft), next = lines(value ?? draft);
      // Insertions/deletions invalidate ordinal alignment, including repeated lines.
      dialogue = {
        if (old.length == next.length)
          for (final e in dialogue.entries)
            if (e.key >= 0 && e.key < old.length && old[e.key] == next[e.key]) e.key: e.value,
      };
    }
    _final = value;
  }

  ContinuityFix? fix;

  BeatProse({this.draft, String? final_, this.fix, this.script = false, this.dialogue = const {}}) : _final = final_;

  Map<String, dynamic> toJson() => {
    if (draft != null) 'draft': draft,
    if (final_ != null) 'final': final_,
    if (fix != null) 'fix': fix!.toJson(),
    if (script) 'script': true,
    if (dialogue.isNotEmpty)
      'dialogue': {
        for (final e in dialogue.entries) '${e.key}': {'speaker': e.value.speaker, 'style': e.value.style},
      },
  };

  factory BeatProse.fromJson(Map<String, dynamic> json) => BeatProse(
    draft: json['draft'],
    final_: json['final'],
    script: json['script'] == true,
    dialogue: StoryDialogue.read(json['dialogue']),
    fix: json['fix'] is Map<String, dynamic> ? ContinuityFix.fromJson(json['fix']) : null,
  );
}
