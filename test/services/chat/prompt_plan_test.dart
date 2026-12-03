// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Tests for PromptPlan (docs/design/prompt-state-injection.md §7) — the
// single ordered section list that renders the system message, user message,
// fixed-count text, and Context Viewer budget map. The load-bearing test is
// BYTE-IDENTICAL parity with the legacy hand-built string concatenations that
// the plan replaced in _generateResponse.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/chat/prompt_plan.dart';
import 'package:front_porch_ai/ui/theme/legend_colors.dart';

PromptPlan buildGenerationShapedPlan({
  String systemPrompt = 'SYS',
  String loreBefore = '[LB]\n',
  String personaBlock = "Alice's Persona: kind",
  String loreAfter = '[LA]\n',
  String userPersonaBlock = 'Sam is the human.\n\n',
  String scenario = 'a porch at dusk',
  String loreExTop = '[LXT]\n',
  String mesExampleBlock = '<START>\nAlice: hi\n',
  String loreExBottom = '[LXB]\n',
  String summaryBlock = '\n[The story so far: things happened]\n',
  String journalBlock = '\n[journal]\n',
  String postHistoryBlock = 'PHI\n',
  String loreAnTop = '[ANT]\n',
  String authorNoteBlock = "[Author's Note: be cozy]\n",
  String loreAnBottom = '[ANB]\n',
  String loreDepthJoined = '[depth lore]',
  String objectiveBlock = '[Current Primary Objective: find the key]\n',
  String realismBlock = '[How Alice is right now: ...]\n',
  String needsCatastropheBlock = '',
  String suffix = '\nAlice:',
  String chanceTimeBlock = '',
}) {
  final plan = PromptPlan();
  plan.add(id: 'system', label: 'System Prompt', inSystem: true, text: '$systemPrompt\n');
  plan.add(id: 'persona', label: 'Persona', inSystem: true, text: '$personaBlock\n');
  plan.add(id: 'lore.after', label: 'Lorebook', inSystem: true, text: loreAfter);
  plan.add(id: 'user_persona', inSystem: true, text: userPersonaBlock);
  plan.add(id: 'scenario', label: 'Scenario', inSystem: true, text: 'Scenario: $scenario\n');
  plan.add(id: 'lore.ex_top', label: 'Lorebook', inSystem: true, text: loreExTop);
  plan.add(id: 'examples', label: 'Examples', inSystem: true, text: mesExampleBlock);
  plan.add(id: 'lore.ex_bottom', label: 'Lorebook', inSystem: true, text: loreExBottom);
  plan.add(id: 'start', text: '<START>\n');
  plan.add(id: 'history', label: 'Chat History', text: '', counted: false);
  plan.add(id: 'lore.before', label: 'Lorebook', text: loreBefore);
  plan.add(id: 'memories', label: 'Retrieved Memories', text: '', counted: false);
  plan.add(id: 'summary', label: 'Summary', text: summaryBlock);
  plan.add(id: 'journal', label: 'Journal', text: journalBlock);
  plan.add(id: 'post_history', label: 'Post-History', text: postHistoryBlock);
  plan.add(id: 'lore.an_top', label: 'Lorebook', text: loreAnTop);
  plan.add(id: 'author_note', label: 'Author\'s Note', text: authorNoteBlock);
  plan.add(id: 'lore.an_bottom', label: 'Lorebook', text: loreAnBottom);
  plan.add(id: 'lore.depth', label: 'Lorebook', text: loreDepthJoined, rendered: false);
  plan.add(id: 'objectives', label: 'Objectives', text: objectiveBlock);
  plan.add(id: 'realism', label: 'Realism Engine', text: realismBlock);
  plan.add(id: 'catastrophe', label: 'Needs Catastrophe', text: needsCatastropheBlock);
  plan.add(id: 'idle_cue', text: '', counted: false);
  plan.add(id: 'suffix', text: suffix);
  plan.add(id: 'chance_time', text: chanceTimeBlock);
  return plan;
}

void main() {
  test('BYTE PARITY: plan renders exactly the legacy hand-built strings', () {
    final plan = buildGenerationShapedPlan();
    plan.section('history').text = 'Sam: hello\nAlice: hey there';
    plan.section('memories').text = '\n[Exact earlier lines: - x]\n';
    plan.section('idle_cue').text = '\n*idle*';

    const legacySystem =
        "SYS\nAlice's Persona: kind\n[LA]\nSam is the human.\n\n"
        "Scenario: a porch at dusk\n[LXT]\n<START>\nAlice: hi\n[LXB]\n";
    expect(plan.systemText, legacySystem);

    const legacyPrompt =
        "<START>\n"
        "Sam: hello\nAlice: hey there"
        "[LB]\n"
        "\n[Exact earlier lines: - x]\n"
        "\n[The story so far: things happened]\n"
        "\n[journal]\n"
        "PHI\n"
        "[ANT]\n"
        "[Author's Note: be cozy]\n"
        "[ANB]\n"
        "[Current Primary Objective: find the key]\n"
        "[How Alice is right now: ...]\n"
        "\n*idle*"
        "\nAlice:";
    expect(plan.userText, legacyPrompt);
    expect(plan.fullText, '$legacySystem\n$legacyPrompt');

    const legacyFixed =
        "$legacySystem"
        "<START>\n"
        "[LB]\n"
        "\n[The story so far: things happened]\n"
        "\n[journal]\n"
        "PHI\n"
        "[ANT]\n"
        "[Author's Note: be cozy]\n"
        "[ANB]\n"
        "[depth lore]"
        "[Current Primary Objective: find the key]\n"
        "[How Alice is right now: ...]\n"
        "\nAlice:";
    expect(plan.fixedCountText, legacyFixed);
  });

  test('fixed count includes count-only depth lore, excludes budget-fitted '
      'sections', () {
    final plan = buildGenerationShapedPlan();
    plan.section('history').text = 'HUGE HISTORY';
    plan.section('memories').text = 'HUGE MEMORIES';
    plan.section('idle_cue').text = '\n*idle*';
    final fixed = plan.fixedCountText;
    expect(fixed, contains('[depth lore]')); // counted though not rendered
    expect(fixed, isNot(contains('HUGE HISTORY')));
    expect(fixed, isNot(contains('HUGE MEMORIES')));
    expect(fixed, isNot(contains('*idle*')));
    expect(plan.userText, isNot(contains('[depth lore]')));
    expect(plan.userText, contains('HUGE HISTORY'));
  });

  test('budget map groups labels, sums lorebook buckets, drops zero/unlabeled', () {
    final plan = buildGenerationShapedPlan(
      needsCatastropheBlock: '', // zero row must vanish
    );
    plan.section('history').text = 'x' * 400; // 100 est tokens
    final map = plan.budgetEstimates();
    expect(map['Chat History'], 100);
    expect(map['Lorebook'], 12);
    expect(map.containsKey('Needs Catastrophe'), isFalse);
    expect(map.containsKey('Retrieved Memories'), isFalse); // empty
    expect(map.keys.any((k) => k.isEmpty), isFalse);
  });

  test('section() mutation is what renders (continue-mode zeroing path)', () {
    final plan = buildGenerationShapedPlan();
    expect(plan.userText, contains('[How Alice is right now'));
    plan.section('realism').text = '';
    plan.section('objectives').text = '';
    expect(plan.userText, isNot(contains('[How Alice is right now')));
    expect(plan.userText, isNot(contains('Primary Objective')));
  });

  test('duplicate section ids throw in ALL build modes (StateError)', () {
    final plan = PromptPlan();
    plan.add(id: 'a', text: 'x');
    expect(() => plan.add(id: 'a', text: 'y'), throwsStateError);
  });

  test('KV-cache prefix stability: per-turn-volatile blocks (recap, journal, '
      'memories) never touch the prompt before the transcript', () {
    const historyText = 'Sam: hello\nAlice: hey there';
    String prefixThroughHistory(PromptPlan plan) {
      final user = plan.userText;
      final end = user.indexOf(historyText);
      expect(end, isNot(-1));
      return '${plan.systemText}\n${user.substring(0, end + historyText.length)}';
    }

    final turnA = buildGenerationShapedPlan(
      summaryBlock: '\n[The story so far: chapter one]\n',
      journalBlock: '\n[journal: sad memories first]\n',
    );
    turnA.section('history').text = historyText;
    turnA.section('memories').text = '\n[Exact earlier lines: - x]\n';

    final turnB = buildGenerationShapedPlan(
      summaryBlock: '\n[The story so far: chapter two, much longer now]\n',
      journalBlock: '\n[journal: joyful memories first, resurfaced card]\n',
    );
    turnB.section('history').text = historyText;
    turnB.section('memories').text = '\n[Exact earlier lines: - y - z]\n';

    expect(prefixThroughHistory(turnA), prefixThroughHistory(turnB));
  });

  test('the Realism section is the Realism Engine, in its colour', () {
    final source = File('lib/services/chat/doors/turn/plan_register.dart').readAsStringSync();
    final label = RegExp(r"id: 'realism',\s*label: '([^']+)'").firstMatch(source)?.group(1);
    expect(label, 'Realism Engine');
    expect(LegendColors.contextSections[label], const Color(0xFFEC4899));
  });
}
