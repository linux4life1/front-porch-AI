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

import 'package:front_porch_ai/models/story/story_json.dart';

enum StoryEngineMode { quick, studio }

enum StoryFormat { novel, audioDrama }

enum StoryModelLane { main, worker, host }

class StoryLaneChoice {
  StoryModelLane lane;
  String backendType;
  String apiUrl;
  String model;
  String kcpps;

  StoryLaneChoice({
    this.lane = StoryModelLane.main,
    this.backendType = '',
    this.apiUrl = '',
    this.model = '',
    this.kcpps = '',
  });

  static StoryLaneChoice chat() => StoryLaneChoice();
  static StoryLaneChoice worker() => StoryLaneChoice(lane: StoryModelLane.worker);

  bool get isHost => lane == StoryModelLane.host && model.trim().isNotEmpty;

  StoryLaneChoice copy() =>
      StoryLaneChoice(lane: lane, backendType: backendType, apiUrl: apiUrl, model: model, kcpps: kcpps);

  Map<String, dynamic> toJson() => {
    'lane': lane.name,
    if (lane == StoryModelLane.host) ...{'backend': backendType, 'url': apiUrl, 'model': model, 'kcpps': kcpps},
  };

  static StoryLaneChoice fromJson(Object? raw, StoryLaneChoice fallback) {
    if (raw is String) {
      return StoryLaneChoice(lane: storyEnumByName(StoryModelLane.values, raw, fallback.lane));
    }
    if (raw is Map) {
      return StoryLaneChoice(
        lane: storyEnumByName(StoryModelLane.values, raw['lane'], fallback.lane),
        backendType: storyStr(raw['backend']),
        apiUrl: storyStr(raw['url']),
        model: storyStr(raw['model']),
        kcpps: storyStr(raw['kcpps']),
      );
    }
    return fallback.copy();
  }
}

class StorySequence {
  int number;
  int act;
  String title;
  String function;
  String dramaticQuestion;
  String description;
  String climax;
  String endingHook;
  List<String> threadIds;

  String summary;

  StorySequence({
    required this.number,
    this.act = 1,
    this.title = '',
    this.function = '',
    this.dramaticQuestion = '',
    this.description = '',
    this.climax = '',
    this.endingHook = '',
    List<String>? threadIds,
    this.summary = '',
  }) : threadIds = threadIds ?? [];

  Map<String, dynamic> toJson() => {
    'number': number,
    'act': act,
    'title': title,
    'function': function,
    'dramatic_question': dramaticQuestion,
    'description': description,
    'climax': climax,
    'ending_hook': endingHook,
    'thread_ids': threadIds,
    'summary': summary,
  };

  factory StorySequence.fromJson(Map<String, dynamic> json) => StorySequence(
    number: (json['number'] as num?)?.toInt() ?? 1,
    act: (json['act'] as num?)?.toInt() ?? 1,
    title: storyStr(json['title']),
    function: storyStr(json['function']),
    dramaticQuestion: storyStr(json['dramatic_question']),
    description: storyStr(json['description']),
    climax: storyStr(json['climax']),
    endingHook: storyStr(json['ending_hook']),
    threadIds: storyStringList(json['thread_ids']),
    summary: storyStr(json['summary']),
  );
}

class RelationshipShift {
  String sceneId;
  String from;
  String to;
  String reason;

  RelationshipShift({this.sceneId = '', this.from = '', this.to = '', this.reason = ''});

  Map<String, dynamic> toJson() => {'scene_id': sceneId, 'from': from, 'to': to, 'reason': reason};

  factory RelationshipShift.fromJson(Map<String, dynamic> json) => RelationshipShift(
    sceneId: storyStr(json['scene_id']),
    from: storyStr(json['from']),
    to: storyStr(json['to']),
    reason: storyStr(json['reason']),
  );
}

class StoryRelationship {
  String from;
  String to;

  String feeling;

  String note;

  String subtext;

  int trust;
  List<RelationshipShift> history;

  StoryRelationship({
    required this.from,
    required this.to,
    this.feeling = '',
    this.note = '',
    this.subtext = '',
    this.trust = 5,
    List<RelationshipShift>? history,
  }) : history = history ?? [];

  Map<String, dynamic> toJson() => {
    'from': from,
    'to': to,
    'feeling': feeling,
    'note': note,
    'subtext': subtext,
    'trust': trust,
    'history': history.map((h) => h.toJson()).toList(),
  };

  factory StoryRelationship.fromJson(Map<String, dynamic> json) => StoryRelationship(
    from: storyStr(json['from']),
    to: storyStr(json['to']),
    feeling: storyStr(json['feeling']),
    note: storyStr(json['note']),
    subtext: storyStr(json['subtext']),
    trust: ((json['trust'] as num?)?.toInt() ?? 5).clamp(0, 10),
    history: (json['history'] as List?)?.map((h) => RelationshipShift.fromJson(h as Map<String, dynamic>)).toList(),
  );
}

class ContinuityFact {
  String category;
  String key;
  String value;
  String entity;
  String sceneId;
  String retiredSceneId;

  ContinuityFact({
    this.category = 'Fact',
    required this.key,
    this.value = '',
    this.entity = '',
    this.sceneId = '',
    this.retiredSceneId = '',
  });

  bool get isRetired => retiredSceneId.isNotEmpty;

  Map<String, dynamic> toJson() => {
    'category': category,
    'key': key,
    'value': value,
    'entity': entity,
    'scene_id': sceneId,
    if (retiredSceneId.isNotEmpty) 'retired_scene_id': retiredSceneId,
  };

  factory ContinuityFact.fromJson(Map<String, dynamic> json) => ContinuityFact(
    category: json['category']?.toString() ?? 'Fact',
    key: storyStr(json['key']),
    value: storyStr(json['value']),
    entity: storyStr(json['entity']),
    sceneId: storyStr(json['scene_id']),
    retiredSceneId: storyStr(json['retired_scene_id']),
  );
}

class StoryLens {
  String id;
  String name;
  String context;
  String prompt;

  StoryLens({required this.id, this.name = '', this.context = '', this.prompt = ''});

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'context': context, 'prompt': prompt};

  factory StoryLens.fromJson(Map<String, dynamic> json) => StoryLens(
    id: storyStr(json['id']),
    name: storyStr(json['name']),
    context: storyStr(json['context']),
    prompt: storyStr(json['prompt']),
  );
}

class ProseEdit {
  String find;
  String replace;

  ProseEdit({this.find = '', this.replace = ''});

  Map<String, dynamic> toJson() => {'find': find, 'replace': replace};

  factory ProseEdit.fromJson(Map<String, dynamic> json) =>
      ProseEdit(find: storyStr(json['find']), replace: storyStr(json['replace']));
}

class ContinuityFix {
  String reason;

  String before;
  List<ProseEdit> edits;

  ContinuityFix({this.reason = '', this.before = '', List<ProseEdit>? edits}) : edits = edits ?? [];

  Map<String, dynamic> toJson() => {'reason': reason, 'before': before, 'edits': edits.map((e) => e.toJson()).toList()};

  factory ContinuityFix.fromJson(Map<String, dynamic> json) => ContinuityFix(
    reason: storyStr(json['reason']),
    before: storyStr(json['before']),
    edits: (json['edits'] as List?)?.map((e) => ProseEdit.fromJson(e as Map<String, dynamic>)).toList(),
  );
}
