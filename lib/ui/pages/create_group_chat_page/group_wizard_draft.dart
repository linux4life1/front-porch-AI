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

import 'dart:convert';

import 'package:flutter/widgets.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/models/zonos_accent.dart';
import 'package:front_porch_ai/services/world_store/world_store.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';
import 'package:front_porch_ai/services/group_opening_generator.dart';
import 'package:front_porch_ai/utils/utils.dart';

import 'group_wizard_steps.dart';

class GroupWizardDraft extends ChangeNotifier {
  GroupWizardDraft() {
    nameController.addListener(updateEstimates);
    scenarioController.addListener(updateEstimates);
    firstMessageController.addListener(updateEstimates);
    _blank = fingerprint();
  }

  bool _disposed = false;
  late final String _blank;

  bool get hasContent => fingerprint() != _blank;

  String fingerprint() => jsonEncode([
    [for (final m in members) stableId(m)],
    nameController.text,
    turnOrder.name,
    autoAdvance,
    directorMode,
    scenarioController.text,
    firstMessageController.text,
    altGreetings,
    [for (final s in altGreetingSeeds) s?.toJson()],
    {
      for (final e in characterSystemPrompts.entries)
        if (e.value.text.isNotEmpty) e.key: e.value.text,
    },
    characterVoices,
    characterAccents.map((id, accent) => MapEntry(id, encodeZonosAccent(accent))),
    characterStartsAway,
    [for (final e in groupLoreEntries) e.toJson()],
    worldChoice.settingId,
    worldChoice.loreIds,
    inheritCharacterLorebooks,
    realismEnabled,
    memberRealismSeeds,
    chaosModeEnabled,
    chaosNsfwEnabled,
    needsSimEnabled,
    afterglowEnabled,
    pocketsEnabled,
    memberNeedsBaselines,
    globalTimeOfDay,
    globalDayCount,
    globalStoryStartDate,
    globalStoryStartTime,
  ], toEncodable: (o) => o.toString());

  int currentStep = GroupWizardSteps.members;

  final List<CharacterCard> members = [];

  final nameController = TextEditingController();

  String _autoGroupName = '';

  TurnOrder turnOrder = TurnOrder.roundRobin;
  bool autoAdvance = false;
  bool directorMode = false;

  final scenarioController = StyledTextController(preset: StyledTextPreset.prose);
  final firstMessageController = StyledTextController(preset: StyledTextPreset.prose);
  List<String> altGreetings = [];
  List<GreetingRealismSeed?> altGreetingSeeds = [];
  bool isGeneratingScenario = false;
  bool isGeneratingFirst = false;

  final Map<String, TextEditingController> characterSystemPrompts = {}; // charId -> prompt

  final Map<String, String> characterVoices = {};
  final Map<String, ZonosAccent?> characterAccents = {};

  final Map<String, bool> characterStartsAway = {};

  final List<LorebookEntry> groupLoreEntries = [];

  GroupWorldChoice worldChoice = const GroupWorldChoice();
  bool inheritCharacterLorebooks = false;

  bool realismEnabled = true; // Master group toggle — this is the only realism on/off control
  final Map<String, Map<String, dynamic>> memberRealismSeeds = {};
  bool chaosModeEnabled = false;
  bool chaosNsfwEnabled = false;
  bool needsSimEnabled = true;

  bool afterglowEnabled = true;

  bool pocketsEnabled = true;

  final Map<String, Map<String, int>> memberNeedsBaselines = {};

  String globalTimeOfDay = 'morning';
  int globalDayCount = 1;
  String? globalStoryStartDate;
  String? globalStoryStartTime;

  int contentTokenEstimate = 0;

  @override
  void dispose() {
    _disposed = true;
    nameController.dispose();
    scenarioController.dispose();
    firstMessageController.dispose();
    for (final ctrl in characterSystemPrompts.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  void update(VoidCallback fn) {
    fn();
    notifyListeners();
  }

  void updateEstimates() {
    int total = 0;
    total += (nameController.text.length / 4).ceil();
    total += (scenarioController.text.length / 4).ceil();
    total += (firstMessageController.text.length / 4).ceil();
    for (final ctrl in characterSystemPrompts.values) {
      total += (ctrl.text.length / 4).ceil();
    }
    for (final e in groupLoreEntries) {
      total += ((e.name.length + e.key.length + e.content.length) / 4).ceil();
    }
    if (!_disposed && total != contentTokenEstimate) {
      update(() => contentTokenEstimate = total);
    }
  }

  String stableId(CharacterCard c) => c.stableGroupId;

  bool get canLeaveMembersStep => members.length >= 2;

  int? effectiveNextStep(int current) => GroupWizardSteps.next(current);

  void goToStep(int step) => update(() => currentStep = step);

  void goToPreviousStep(int current) => goToStep(GroupWizardSteps.previous(current));

  void setWorldChoice(GroupWorldChoice choice) => update(() => worldChoice = choice);

  bool canAdvanceFromStep(int step) {
    if (step == GroupWizardSteps.members) return canLeaveMembersStep;
    if (step == GroupWizardSteps.opening) {
      return members.length >= 2 && nameController.text.trim().isNotEmpty;
    }
    return true;
  }

  List<CharacterCard> availableFrom(List<CharacterCard> all) {
    final memberIds = members.map(stableId).toSet();
    return all.where((c) => !memberIds.contains(stableId(c))).toList();
  }

  void addMember(CharacterCard card) {
    final id = stableId(card);
    if (members.any((m) => stableId(m) == id)) return;
    update(() {
      members.add(card);
      if (!memberRealismSeeds.containsKey(id)) {
        memberRealismSeeds[id] = defaultRealismSeedFor(card);
      }
      _syncNeedsBaselines(id);

      if (members.length <= 4) {
        final seed = memberRealismSeeds[id]!;
        seed['relationships'] ??= <String, int>{};
      }

      _followRosterInGroupName();
      updateEstimates();
    });
  }

  void removeMember(String id) {
    update(() {
      members.removeWhere((c) => stableId(c) == id);
      characterVoices.remove(id);
      characterAccents.remove(id);
      characterStartsAway.remove(id);
      characterSystemPrompts.remove(id);
      memberRealismSeeds.remove(id);

      for (final seed in memberRealismSeeds.values) {
        final rels = seed['relationships'];
        if (rels is Map) {
          rels.remove(id);
        }
      }

      _followRosterInGroupName();
    });
  }

  void reorderMembers(int oldIndex, int newIndex) {
    update(() {
      final moved = members.removeAt(oldIndex);
      members.insert(newIndex, moved);
      _followRosterInGroupName();
    });
  }

  void _followRosterInGroupName() {
    final current = nameController.text.trim();
    if (current.isNotEmpty && current != _autoGroupName) return;
    _autoGroupName = defaultGroupName([for (final c in members) c.name]);
    nameController.text = _autoGroupName;
  }

  void setVoice(String charId, String? voiceId) {
    update(() {
      characterVoices[charId] = voiceId ?? '';
    });
  }

  void setAccent(String charId, ZonosAccent? accent) => update(() => characterAccents[charId] = accent);

  void setStartsAway(String charId, bool away) {
    update(() {
      characterStartsAway[charId] = away;
    });
  }

  Map<String, dynamic> defaultRealismSeedFor(CharacterCard c) => groupMemberSeedFromCard(c);

  void seedRealismFromCard(String charId) {
    final card = members.firstWhere((c) => stableId(c) == charId, orElse: () => members.first);
    update(() {
      memberRealismSeeds[charId] = defaultRealismSeedFor(card);
      _syncNeedsBaselines(charId);
    });
  }

  void bulkSeedRealism(String mode) {
    final preset = switch (mode) {
      'neutral' => const {'affection': 35, 'longTermScore': 35, 'trust': 40, 'emotion': 'neutral', 'emotionIntensity': 'mild'},
      'highBond' => const {'affection': 75, 'longTermScore': 75, 'trust': 70, 'emotion': 'affection', 'emotionIntensity': 'moderate'},
      _ => null,
    };
    if (preset == null) return;
    update(() {
      for (final c in members) {
        final id = stableId(c);
        memberRealismSeeds[id] = defaultRealismSeedFor(c)..addAll(preset);
        _syncNeedsBaselines(id);
      }
    });
  }

  void _syncNeedsBaselines(String id) {
    final s = memberRealismSeeds[id] ?? const <String, dynamic>{};
    memberNeedsBaselines[id] = {
      for (final need in groupSeedNeeds) need: s[groupSeedBaselineKey(need)] as int? ?? 80,
      'enjoysLowHygiene': s['enjoysLowHygiene'] == true ? 1 : 0,
    };
  }

  void updateMemberRealism(String charId, Map<String, dynamic> values) {
    update(() {
      memberRealismSeeds[charId] = {...(memberRealismSeeds[charId] ?? defaultRealismSeedFor(members.firstWhere((c) => stableId(c) == charId))), ...values};
    });
  }

  void updateRelationship(String fromId, String toId, int value) {
    update(() {
      final seed = memberRealismSeeds[fromId] ??= defaultRealismSeedFor(members.firstWhere((c) => stableId(c) == fromId));

      final rels = (seed['relationships'] as Map<String, int>?)?.cast<String, int>() ?? {};
      rels[toId] = value;
      seed['relationships'] = rels;
    });
  }

  void putLoreEntry(LorebookEntry result, int? index) {
    update(() {
      if (index != null && index >= 0 && index < groupLoreEntries.length) {
        groupLoreEntries[index] = result;
      } else {
        groupLoreEntries.add(result);
      }
      updateEstimates();
    });
  }

  void deleteLoreEntry(int index) {
    update(() => groupLoreEntries.removeAt(index));
  }

  String buildDynamicsContextForGeneration() {
    if (!realismEnabled) return '';
    return groupDynamicsContext(
      [for (final m in members) (id: stableId(m), name: m.name)],
      {for (final m in members) stableId(m): (memberRealismSeeds[stableId(m)]?['relationships'] as Map?)?.cast<String, int>() ?? const {}},
    );
  }
}
