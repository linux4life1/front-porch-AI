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

enum DirectorActionType {
  modifyStory('Story', false),
  addCharacter('Character', false),
  modifyCharacter('Character', false),
  deleteCharacter('Character', false),
  modifyRelationship('Relationship', false),
  addLore('Lore', false),
  modifyLore('Lore', false),
  addFact('Fact', false),
  modifyAct('Act', false),
  modifySequence('Sequence', false),
  addScene('Scene', false),
  modifyScene('Scene', true),
  deleteScene('Scene', true),
  moveScene('Scene', true),
  insertBeat('Beat', true),
  modifyBeat('Beat', true),
  deleteBeat('Beat', true),
  rewriteProse('Prose', true),
  editProse('Prose', true);

  const DirectorActionType(this.kind, this.touchesScene);

  final String kind;

  final bool touchesScene;

  String get wire => name.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]}').toUpperCase();

  static DirectorActionType? fromWire(String raw) {
    final wanted = raw.trim().toUpperCase().replaceAll(RegExp(r'[\s-]+'), '_');
    for (final t in values) {
      if (t.wire == wanted) return t;
    }
    return null;
  }
}

class DirectorAction {
  DirectorActionType type;

  String sceneId;

  int beat;

  int sequence;

  int act;

  String summary;
  Map<String, String> details;
  bool enabled;

  bool locked;

  String result;

  DirectorAction({
    required this.type,
    this.sceneId = '',
    this.beat = 0,
    this.sequence = 0,
    this.act = 0,
    this.summary = '',
    Map<String, String>? details,
    this.enabled = true,
    this.locked = false,
    this.result = '',
  }) : details = details ?? {};

  Map<String, dynamic> toJson() => {
    'type': type.wire,
    'scene_id': sceneId,
    'beat': beat,
    'sequence': sequence,
    'act': act,
    'summary': summary,
    'details': details,
    'enabled': enabled,
    'locked': locked,
    'result': result,
  };

  static DirectorAction? fromJson(Map<String, dynamic> json) {
    final type = DirectorActionType.fromWire(storyStr(json['type']));
    if (type == null) return null;
    return DirectorAction(
      type: type,
      sceneId: storyStr(json['scene_id']),
      beat: (json['beat'] as num?)?.toInt() ?? 0,
      sequence: (json['sequence'] as num?)?.toInt() ?? 0,
      act: (json['act'] as num?)?.toInt() ?? 0,
      summary: storyStr(json['summary']),
      details: (json['details'] as Map?)?.map((k, v) => MapEntry(k.toString(), v.toString())),
      enabled: json['enabled'] != false,
      locked: json['locked'] == true,
      result: storyStr(json['result']),
    );
  }
}

class DirectorPlan {
  String directive;
  String evaluation;

  String scope;
  String consistencyNotes;
  List<DirectorAction> actions;

  String review;
  DateTime createdAt;

  DirectorPlan({
    this.directive = '',
    this.evaluation = '',
    this.scope = 'local',
    this.consistencyNotes = '',
    List<DirectorAction>? actions,
    this.review = '',
    DateTime? createdAt,
  }) : actions = actions ?? [],
       createdAt = createdAt ?? DateTime.now();

  int get applicableCount => actions.where((a) => a.enabled && !a.locked).length;

  Map<String, dynamic> toJson() => {
    'directive': directive,
    'evaluation': evaluation,
    'scope': scope,
    'consistency_notes': consistencyNotes,
    'actions': actions.map((a) => a.toJson()).toList(),
    'review': review,
    'created_at': createdAt.toIso8601String(),
  };

  factory DirectorPlan.fromJson(Map<String, dynamic> json) => DirectorPlan(
    directive: storyStr(json['directive']),
    evaluation: storyStr(json['evaluation']),
    scope: json['scope'] == 'arc' ? 'arc' : 'local',
    consistencyNotes: storyStr(json['consistency_notes']),
    actions: (json['actions'] as List?)
        ?.map((a) => DirectorAction.fromJson(a as Map<String, dynamic>))
        .whereType<DirectorAction>()
        .toList(),
    review: storyStr(json['review']),
    createdAt: DateTime.tryParse(storyStr(json['created_at'])),
  );
}

class DirectorApplied {
  String directive;
  DateTime appliedAt;
  int changeCount;

  DirectorApplied({this.directive = '', DateTime? appliedAt, this.changeCount = 0})
    : appliedAt = appliedAt ?? DateTime.now();

  Map<String, dynamic> toJson() => {
    'directive': directive,
    'applied_at': appliedAt.toIso8601String(),
    'change_count': changeCount,
  };

  factory DirectorApplied.fromJson(Map<String, dynamic> json) => DirectorApplied(
    directive: storyStr(json['directive']),
    appliedAt: DateTime.tryParse(storyStr(json['applied_at'])),
    changeCount: (json['change_count'] as num?)?.toInt() ?? 0,
  );
}
