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

import 'package:flutter/material.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/story/story.dart';
import 'package:front_porch_ai/ui/story_studio/story_world_lookup.dart';

class StoryChatSource {
  final String characterId;
  final String characterName;
  final String sessionId;
  final String recap;
  final String userName;
  final int messageCount;
  final DateTime? lastAt;
  bool faithful;
  final String? groupId;
  final List<StoryChatMember> members;

  StoryChatSource({
    required this.characterId,
    required this.characterName,
    required this.sessionId,
    required this.recap,
    required this.userName,
    this.messageCount = 0,
    this.lastAt,
    this.faithful = true,
    this.groupId,
    this.members = const [],
  });

  bool get isGroup => groupId != null;

  List<String> get castIds => isGroup ? [for (final m in members) m.id] : [characterId];

  String get castLine => isGroup ? joinCastNames(members.map((m) => m.name)) : characterName;
}

class StorySetupDraft {
  final titleController = TextEditingController();
  final conceptController = TextEditingController();

  StoryChatSource? chatSource;

  StoryWorldPick? world;

  final Set<String> selectedCharacterIds = {};
  final Map<String, String> characterRoles = {}; // charDbId -> role
  bool includeUserPersona = false;
  String userPersonaRole = 'Love Interest';
  bool useChatHistory = false;

  String proseLength = 'Standard';
  StoryFormat storyFormat = StoryFormat.novel;
  String pov = 'Third Person Limited';
  final Set<String> selectedGenres = {};
  final Set<String> selectedMoods = {};
  String writingStyle = '';
  String narrativePace = 'Balanced';
  String dialogueDensity = 'Balanced';
  String maturityRating = 'Mature';

  StoryEngineMode engineMode = StoryEngineMode.studio;
  int actCount = 3;
  bool reviewEnabled = true;
  bool lensesEnabled = true;
  StoryLaneChoice planningLane = StoryLaneChoice.chat();
  StoryLaneChoice proseLane = StoryLaneChoice.chat();
  StoryLaneChoice reviewLane = StoryLaneChoice.worker();
  PromptTier tier = PromptTier.frontier;

  int get targetWords => targetWordsForLength(proseLength);

  bool get toneFromChat => chatSource?.faithful ?? false;

  String? get lengthWarning => toneFromChat ? chatLengthWarning(chatSource!.messageCount, proseLength) : null;

  void dispose() {
    titleController.dispose();
    conceptController.dispose();
  }

  void loadFrom(StoryProject project, CharacterRepository charRepo, {WorldRepository? worlds}) {
    titleController.text = project.title == 'Untitled Story' ? '' : project.title;
    conceptController.text = project.concept;
    world = storyWorldPickFromProject(project, worlds);
    tier = project.promptTier;
    final fresh = project.concept.trim().isEmpty && project.acts.isEmpty;
    engineMode = fresh ? StoryEngineMode.studio : project.engineMode;
    storyFormat = project.storyFormat;
    planningLane = project.planningLane.copy();
    proseLane = project.proseLane.copy();
    reviewLane = project.reviewLane.copy();
    reviewEnabled = project.reviewEnabled;
    lensesEnabled = project.lensesEnabled;
    useChatHistory = project.useChatHistory;
    selectedCharacterIds.addAll(project.chatHistoryCharacterIds);
    includeUserPersona = project.includeUserPersona;
    if (project.userPersonaRole.isNotEmpty) {
      userPersonaRole = project.userPersonaRole;
    }
    final groupId = project.chatGroupId;
    final members = <StoryChatMember>[];
    for (final snap in project.characterCardSnapshots) {
      final name = snap['name'] ?? '';
      final role = snap['role'] ?? 'Supporting';
      final id = snap['id'];
      if (groupId != null && id != null && snap['self_insert'] != 'true' && selectedCharacterIds.contains(id)) {
        characterRoles[id] = role;
        members.add(
          StoryChatMember(
            id: id,
            name: name,
            voiceModel: snap['voice_model'],
            description: snap['description'] ?? '',
            personality: snap['personality'] ?? '',
            scenario: snap['scenario'] ?? '',
            firstMessage: snap['first_message'] ?? '',
            systemPrompt: snap['system_prompt'] ?? '',
          ),
        );
        continue;
      }
      for (final c in charRepo.characters) {
        if (c.dbId != null && c.name == name && selectedCharacterIds.contains(c.dbId)) {
          characterRoles[c.dbId!] = role;
        }
      }
    }
    if (project.chatHistorySessionIds.isNotEmpty && project.chatHistoryCharacterIds.isNotEmpty) {
      final id = project.chatHistoryCharacterIds.first;
      final name = charRepo.characters.where((c) => c.dbId == id).map((c) => c.name).firstOrNull;
      chatSource = StoryChatSource(
        characterId: id,
        characterName: groupId != null ? (project.chatGroupName.isEmpty ? 'the group' : project.chatGroupName) : name ?? 'the chat',
        sessionId: project.chatHistorySessionIds.first,
        recap: '',
        userName: '',
        faithful: project.faithfulMode,
        groupId: groupId,
        members: members,
      );
    }
    pov = project.pov;
    actCount = project.actCount;
    selectedGenres.addAll(project.selectedGenres);
    selectedMoods.addAll(project.selectedMoods);
    writingStyle = project.writingStyle;
    proseLength = project.proseLength;
    narrativePace = project.narrativePace;
    dialogueDensity = project.dialogueDensity;
    maturityRating = project.maturityRating;
  }

  void adoptChat(StoryChatSource source) {
    chatSource = source;
    useChatHistory = true;
    for (final id in source.castIds) {
      selectedCharacterIds.add(id);
      characterRoles.putIfAbsent(id, () => id == source.characterId ? 'Protagonist' : 'Supporting');
    }
    if (source.faithful && source.messageCount > 0 && proseLength == 'Standard') {
      proseLength = suggestedLengthForChat(source.messageCount);
    }
    if (conceptController.text.trim().isEmpty) {
      final which = source.isGroup ? 'group chat' : 'chat';
      conceptController.text = source.faithful
          ? 'A faithful novelization of the roleplay between '
                '${source.castLine} and ${source.userName}: the real '
                'events of their $which, retold as prose.'
                '${source.recap.trim().isEmpty ? '' : '\n\nWhere the story stands: ${source.recap}'}'
          : 'A story inspired by the roleplay between '
                '${source.castLine} and ${source.userName}.';
    }
  }

  void dropChat() {
    final source = chatSource;
    chatSource = null;
    useChatHistory = false;
    if (source != null) {
      for (final id in source.castIds) {
        selectedCharacterIds.remove(id);
        characterRoles.remove(id);
      }
    }
    if (world?.fromChat ?? false) world = null;
  }

  void applyTo(StoryProject project, CharacterRepository charRepo, UserPersonaService personaService) {
    project.title = titleController.text.trim().isEmpty ? 'Untitled Story' : titleController.text.trim();
    project.concept = conceptController.text.trim();
    project.promptTier = tier;
    project.engineMode = engineMode;
    project.targetWords = targetWords;
    project.storyFormat = storyFormat;
    project.planningLane = planningLane;
    project.proseLane = proseLane;
    project.reviewLane = reviewLane;
    project.reviewEnabled = reviewEnabled;
    project.lensesEnabled = lensesEnabled;
    project.useChatHistory = useChatHistory && selectedCharacterIds.isNotEmpty;
    project.chatHistoryCharacterIds = selectedCharacterIds.toList();
    final source = chatSource;
    project.chatHistorySessionIds = source == null ? [] : [source.sessionId];
    project.faithfulMode = source?.faithful ?? false;
    project.chatGroupId = source?.groupId;
    project.chatGroupName = source?.isGroup ?? false ? source!.characterName : '';
    project.worldId = world?.placeId;
    project.worldName = world?.worldName ?? '';
    project.includeUserPersona = includeUserPersona;
    project.userPersonaRole = userPersonaRole;

    project.pov = pov;
    project.actCount = engineMode == StoryEngineMode.studio ? StoryPacing.actCount : actCount;
    project.selectedGenres = toneFromChat ? [] : selectedGenres.toList();
    project.selectedMoods = toneFromChat ? [] : selectedMoods.toList();
    project.writingStyle = writingStyle;
    project.proseLength = proseLength;
    project.narrativePace = narrativePace;
    project.dialogueDensity = dialogueDensity;
    project.maturityRating = maturityRating;

    final snapshots = <Map<String, String>>[];
    for (final m in source?.members ?? const <StoryChatMember>[]) {
      if (!selectedCharacterIds.contains(m.id)) continue;
      snapshots.add(m.snapshot(characterRoles[m.id] ?? 'Supporting'));
    }
    for (final char in charRepo.characters) {
      if (char.dbId != null && selectedCharacterIds.contains(char.dbId)) {
        snapshots.add({
          'id': char.dbId!,
          'name': char.name,
          if (char.ttsVoice?.isNotEmpty == true) 'voice_model': char.ttsVoice!,
          'description': char.description,
          'personality': char.personality,
          'scenario': char.scenario,
          'first_message': char.firstMessage,
          'system_prompt': char.systemPrompt,
          'role': characterRoles[char.dbId!] ?? 'Supporting',
        });
      }
    }
    if (includeUserPersona) {
      final persona = personaService.persona;
      snapshots.add({
        'name': persona.name,
        'personality': persona.persona,
        'scenario': '',
        'first_message': '',
        'system_prompt': '',
        'role': userPersonaRole,
        'self_insert': 'true',
      });
    }
    project.characterCardSnapshots = snapshots;
  }
}

const storyRoleOptions = ['Protagonist', 'Antagonist', 'Supporting', 'Love Interest', 'Mentor'];

const storyPovOptions = {'First Person': 'First person', 'Third Person Limited': 'Third person, close', 'Third Person Omniscient': 'Third person, wide'};

const storyGenreOptions = [
  'Fantasy',
  'Sci-Fi',
  'Romance',
  'Thriller',
  'Horror',
  'Literary Fiction',
  'Mystery',
  'Historical',
  'Comedy',
  'Drama',
  'Adventure',
  'Dystopian',
  'Paranormal',
  'Western',
  'Slice of Life',
];

const storyMoodOptions = [
  'Dark',
  'Light',
  'Gritty',
  'Whimsical',
  'Melancholy',
  'Tense',
  'Hopeful',
  'Bittersweet',
  'Eerie',
  'Nostalgic',
  'Epic',
  'Intimate',
  'Satirical',
];

const storyWritingStyles = [
  'Minimalist',
  'Lyrical/Poetic',
  'Pulpy/Action',
  'Literary',
  'Conversational',
  'Gothic',
  'Hardboiled',
  'Philosophical',
  'Cinematic',
  'Fairy-Tale',
];

const storyLengthOptions = {'Short': 'Novella · 30k', 'Standard': 'Novel · 80k', 'Epic': 'Epic · 120k'};

const storyPaceOptions = {'Slow Burn': 'Slow', 'Balanced': 'Even', 'Fast-Paced': 'Fast'};

const storyDialogueOptions = {'Sparse': 'Sparse', 'Balanced': 'Balanced', 'Dialogue-Heavy': 'Heavy'};

const storyMaturityOptions = {'Clean': 'All ages', 'Mature': 'Mature', 'Explicit': '18+'};

const storyTierOptions = {PromptTier.frontier: 'Full detail', PromptTier.largLocal: 'Rich', PromptTier.smallLocal: 'Simplified'};
