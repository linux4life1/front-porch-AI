// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/chat/milestone_proposal.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/doors/turn/speaker_history.dart';
import 'package:front_porch_ai/services/chat/journal_prompt.dart';
import 'package:front_porch_ai/services/chat/journal_ops.dart';
import 'package:front_porch_ai/services/chat/journal_maintenance/journal_exchange.dart';
import 'package:front_porch_ai/services/chat/growth_prompt.dart';

import 'package:front_porch_ai/services/chat/group_member_realism.dart';
import 'package:front_porch_ai/services/chat/doors/turn/pov_pass.dart';

void main() {
  test('a pending recap cannot overwrite a replacement member or a changed audience', () {
    final row = ChatMessage(text: 'story', sender: 'A', isUser: true);
    final original = GroupMemberRealism();
    SpeakerHistory view(GroupMemberRealism owner, bool present) =>
        SpeakerHistory(speakerId: 'a', member: owner, messages: [row], visible: [present]);
    var live = view(original, true);
    final pass = PovPass(live, 'journal', 0, 1, () => live)..recap = 'story';
    live = view(original, false);
    expect(pass.valid, isFalse);
    live = view(GroupMemberRealism(), true);
    pass.finish();
    expect(original.povMemory, isEmpty);
    expect(live.recap, isEmpty);
  });

  test('a revision invalidates both evidence and a persisted personal recap', () {
    final row = ChatMessage(text: 'Copper', sender: 'A', isUser: true);
    final member = GroupMemberRealism();
    SpeakerHistory project(String id, GroupMemberRealism member) =>
        SpeakerHistory(sessionId: 's', speakerId: id, messages: [row], visible: [true], member: member);
    final view = project('a', member);
    final pass = PovPass(view, 'journal', 0, 1, () => view)..recap = 'Copper';
    final stamp = pass.metadata(null, [0]);
    final proposal = MilestoneProposal(text: 'Copper', category: 'skill', sourcePositions: [0], povSources: pass.proof);
    expect(MilestoneProposal.decode(proposal.encode())!.povSources, pass.proof);
    pass.finish();
    final loaded = project('a', GroupMemberRealism.fromJson(member.toJson()));
    expect(loaded.recap, 'Copper');
    expect(loaded.citationsVisible('[0]', stamp), isTrue);
    expect(project('b', member).citationsVisible('[0]', stamp), isFalse);
    expect(loaded.citationsVisible('[]', stamp), isFalse);
    expect(pass.revisionPositions('[0]'), [0]);
    row.text = 'Tin';
    expect(loaded.recap, isEmpty);
    expect(loaded.citationsVisible('[0]', stamp), isFalse);
    expect(pass.valid, isFalse);
  });

  test('POV rejects missing ranges, stale indices and malformed evidence', () {
    final rows = [ChatMessage(text: 'hello', sender: 'A', isUser: true)];
    final view = SpeakerHistory(speakerId: 'b', messages: rows, visible: [true]);
    expect(view.rangeVisible(-1, 0), isFalse);
    expect(view.rangeVisible(1, 0), isFalse);
    expect(view.rangeVisible(0, 1), isFalse);
    expect(view.citationsVisible('[0,1]'), isFalse);
    expect(view.citationsVisible('broken'), isFalse);
    expect(view.citationsVisible('["0"]'), isFalse);
    expect(view.citationsVisible('[0]'), isTrue);
    expect(view.citationsVisible(null), isTrue);
  });

  test('memory writers retain real positions while unseen rows cannot become evidence', () {
    final messages = [
      ChatMessage(text: 'Opening scene', sender: 'User', isUser: true),
      ChatMessage(text: 'Private code COBALT-7291', sender: 'Ada', isUser: false),
      ChatMessage(text: 'Clair returns', sender: 'User', isUser: true),
    ];
    final view = SpeakerHistory(speakerId: 'clair', messages: messages, visible: [true, false, true]);
    final journal = buildJournalPrompt(
      ownerName: 'Clair',
      userName: 'User',
      recap: '',
      cards: [],
      window: messages,
      windowStart: 0,
      includeRecap: false,
      toolsMode: false,
      visiblePosition: view.canCite,
    );
    expect(journal, contains('#2 User: Clair returns'));
    expect(journal, isNot(contains('COBALT-7291')));
    final growth = buildGrowthPrompt(
      ownerName: 'Clair',
      userName: 'User',
      basePersonality: '',
      recap: '',
      activeRings: [],
      journalCards: [],
      window: messages,
      windowStart: 0,
      legacyBlob: '',
      toolsMode: false,
      visiblePosition: view.canCite,
    );
    expect(growth, contains('#2 User: Clair returns'));
    expect(growth, isNot(contains('COBALT-7291')));
    final ops = resolveJournalOps(
      [
        const JournalOp(action: JournalOpAction.add, text: 'Forged memory', sourcePositions: [1]),
        const JournalOp(action: JournalOpAction.add, text: 'Uncited', sourcePositions: []),
        const JournalOp(action: JournalOpAction.add, text: 'I returned', sourcePositions: [2]),
      ],
      [],
      messages,
      0,
      getCurrentStoryDay: () => 1,
      getCurrentStoryClockIso: () => '',
      speakerHistory: view,
    );
    expect(ops.single.sourcePositions, [2]);
    expect(view.validPassReceipts([999], 0, 3), isFalse);
  });
}
