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
import 'package:front_porch_ai/services/macro_resolver.dart';

import 'call_model_swap.dart';
import 'context_budget.dart';
import 'gen_turn.dart';
import 'history_window.dart';
import 'plan_register.dart';
import 'prompt_blocks.dart';
import 'prompt_deps.dart';
import 'prompt_source.dart';
import 'rag_sources.dart';
import 'turn_blocks.dart';
import 'turn_plan.dart';
import 'turn_rag.dart';
import 'turn_request.dart';
import 'turn_token_alts.dart';

export 'call_model_swap.dart';
export 'context_budget.dart';
export 'gen_turn.dart';
export 'history_window.dart';
export 'plan_register.dart';
export 'prompt_blocks.dart';
export 'prompt_deps.dart';
export 'prompt_source.dart';
export 'rag_sources.dart';
export 'turn_blocks.dart';
export 'turn_plan.dart';
export 'turn_rag.dart';
export 'turn_request.dart';
export 'turn_token_alts.dart';

class PromptAssembler {
  PromptAssembler(this._d);

  final PromptDeps _d;

  final MacroResolver macros = MacroResolver();

  DateTime? lastUserMessageAt;

  List<String> lastLoreOverflow = const [];
  int lastLoreTokens = 0;
  int lastLoreBudget = 0;

  late final PromptSource source = PromptSource(_d);
  late final PromptBlocks blocks = PromptBlocks(this, _d);
  late final PromptHistory history = PromptHistory(_d);
  late final ContextBudget budget = ContextBudget(this, _d);
  late final PlanRegister register = PlanRegister(this, _d);
  late final RagSources ragSources = RagSources(_d);
  late final CallModelSwap callSwap = CallModelSwap(_d);
  late final TurnTokenAlts tokenAlts = TurnTokenAlts(_d);
  late final TurnBlocks _blocksPhase = TurnBlocks(this, _d);
  late final TurnPlan _planPhase = TurnPlan(this, _d);
  late final TurnRag _ragPhase = TurnRag(this, _d);
  late final TurnRequest _requestPhase = TurnRequest(this, _d);

  int get contextSize => _d.doors.sessions().genSettings.resolveContextSize(_d.services.storage);

  bool isLiteTurn(GenTurn t) => t.facilitatesScenario ||
      t.guestSpeaker != null || _d.doors.cast().roster.speakerIsSoft(t.speakingCharacter);

  ScenarioCardSnapshot? scenarioFor(CharacterCard? speaker) =>
      _d.doors.sessions().scenarioFor(speaker);

  Future<void> assembleBlocks(GenTurn t) => _blocksPhase.assemble(t);

  Future<void> buildPlan(GenTurn t) => _planPhase.build(t);

  Future<void> retrieveMemories(GenTurn t) => _ragPhase.retrieve(t);

  Future<void> dispatch(GenTurn t) {
    _planPhase.addInnerCue(t);
    return _requestPhase.dispatch(t);
  }

  MacroContext macroContext(CharacterCard speaking, {String? scenario}) => blocks.macroContext(speaking, scenario: scenario);

  Future<int> countTokens(String text) => history.countTokens(text);

  Future<String> historyWithin(int budget, List<LoreDepthEntry> depthLore) async =>
      (await history.buildChatHistoryWithBudget(budget, depthLore: depthLore)).history;
}
