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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/turn/prompt_assembler.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/prompt_injection.dart';

import 'scenario_prompt.dart';

class PlanRegister {
  PlanRegister(this._a, this._d);

  final PromptAssembler _a;
  final PromptDeps _d;

  ChatSessionState get _session => _d.session;

  void register(
    GenTurn t, {
    required String loreDepthJoined,
    required String objectiveBlock,
    required String worldBlock,
    required String realismBlock,
    required String needsCatastropheBlock,
    required String chanceTimeBlock,
    required String porchNightBlock,
    required String itemIntroBlock,
  }) {
    final plan = t.plan = PromptPlan();
    plan.add(id: 'system', label: 'System Prompt', inSystem: true, text: '${t.systemPrompt}\n');
    plan.add(id: 'persona', label: 'Persona', inSystem: true, text: '${t.personaBlock}\n');
    plan.add(id: 'user_persona', inSystem: true, text: t.userPersonaBlock);
    plan.add(id: 'examples', label: 'Examples', inSystem: true, text: t.mesExampleBlock);
    plan.add(id: 'start', text: '<START>\n');
    plan.add(
      id: 'history',
      label: 'Chat History',
      text: '',
      counted: false, // budget-fitted against fixedCountText
    );
    final afterHistory = openOwnLines([
      t.loreBefore,
      t.growthBlock,
      t.loreAfter,
      t.facilitatesScenario && t.scenario.trim().isNotEmpty
          ? '[Setting] ${t.scenario}\n'
          : ScenarioFade.wrapForChat(t.scenario, _session.messages),
      t.loreExTop,
      t.loreExBottom,
    ]);
    plan.add(id: 'lore.before', label: 'Lorebook', text: afterHistory[0]);
    plan.add(id: 'growth', label: 'Character Growth', text: afterHistory[1]);
    plan.add(id: 'lore.after', label: 'Lorebook', text: afterHistory[2]);
    plan.add(id: 'scenario', label: 'Scenario', text: afterHistory[3]);
    plan.add(id: 'lore.ex_top', label: 'Lorebook', text: afterHistory[4]);
    plan.add(id: 'lore.ex_bottom', label: 'Lorebook', text: afterHistory[5]);
    plan.add(
      id: 'memories',
      label: 'Retrieved Memories',
      text: '',
      counted: false, // budget-fitted by the RAG joint cap below
    );
    plan.add(id: 'tool_rules', label: 'System Prompt', text: t.toolRulesBlock);
    plan.add(id: 'speaker_card', label: 'Speaker Card', text: t.speakerCardBlock);
    plan.add(id: 'state_frame', label: 'State Frame', text: '');
    plan.add(id: 'summary', label: 'Summary', text: t.summaryBlock);
    plan.add(id: 'journal', label: 'Journal', text: t.journalBlock);
    if (t.mode != GenerationMode.continue_ && t.awayExperienceBlock.isNotEmpty) {
      plan.add(id: 'away_experiences', label: 'Private Away Experiences', text: t.awayExperienceBlock);
    }
    plan.add(id: 'post_history', label: 'Post-History', text: t.postHistoryBlock);
    plan.add(id: 'lore.an_top', label: 'Lorebook', text: t.loreAnTop);
    plan.add(id: 'author_note', label: 'Author\'s Note', text: t.authorNoteBlock);
    plan.add(id: 'lore.an_bottom', label: 'Lorebook', text: t.loreAnBottom);
    plan.add(
      id: 'lore.depth',
      label: 'Lorebook',
      text: loreDepthJoined,
      rendered: false, // spliced into the history lines, paid for here
    );
    plan.add(id: 'objectives', label: 'Objectives', text: objectiveBlock);
    plan.add(id: 'world', label: 'World / Place', text: worldBlock);
    plan.add(id: 'realism', label: 'Realism Engine', text: realismBlock);
    plan.add(id: 'catastrophe', label: 'Needs Catastrophe', text: needsCatastropheBlock);
    plan.add(id: 'time_skip', label: 'Time Skip', text: _a.blocks.timeSkipAnchorBlock());
    // A staged choice belongs only to the character's reply. Keep it out
    // of personality macros, Continue and drafts written as the user.
    if (t.mode == GenerationMode.normal &&
        !t.facilitatesScenario &&
        t.guestSpeaker == null &&
        chanceTimeBlock.isEmpty &&
        _d.services.storage.memorySettings.bogeyRollsLive) {
      final nudge = _d.doors.graph().growthService.bogeyNudgeFor(
        t.speakingCharacter,
        citationsVisible: t.speakerHistory?.citationsVisible,
      );
      if (nudge != null) {
        t.bogeyReceipt = nudge.receiptId;
        plan.add(id: 'bogey', label: 'Character Growth', text: nudge.cue);
      }
    }
    plan.add(
      id: 'latest_turn',
      label: 'Chat History',
      text: '',
      counted: false, // paid for inside the history budget walk
    );
    plan.add(
      id: 'idle_cue',
      text: '',
      counted: false, // set after budgeting; rides the +50 reserve margin
    );
    plan.add(id: 'web_search', text: '');
    plan.add(id: 'regen_critique', label: 'Regen Critique', text: t.regenCritique);
    plan.add(id: 'suffix', text: t.suffix);
    if (t.scenarioContinueSeed case final seed?) {
      plan.add(
        id: 'scenario_continued_reply',
        label: 'Scenario reply being continued',
        text: seed,
        rendered: false,
      );
      plan.add(
        id: 'scenario_continue_request',
        label: 'Continue request',
        text: scenarioContinueRequest,
        rendered: false,
      );
    }
    plan.add(id: 'chance_time', text: chanceTimeBlock);
    plan.add(id: 'porch_night', text: porchNightBlock);
    plan.add(id: 'item_intro', text: itemIntroBlock);

    if (kStateZoneSectionIds.any((id) => plan.section(id).text.isNotEmpty)) {
      plan.section('state_frame').text = buildStateZoneFrame(userName: t.userName, characterName: t.speakingCharacter.name);
    }
  }

  void stripContinue(GenTurn t) {
    if (t.mode != GenerationMode.continue_) return;
    final plan = t.plan;
    for (final id in kStateZoneSectionIds) {
      plan.section(id).text = '';
    }
    plan.section('chance_time').text = '';
    plan.section('state_frame').text = '';
    plan.section('time_skip').text = '';
    plan.section('porch_night').text = '';
    plan.section('item_intro').text = '';
    plan.section('web_search').text = '';
    plan.section('regen_critique').text = '';
    t.droppedMessages = 0;
  }
}
