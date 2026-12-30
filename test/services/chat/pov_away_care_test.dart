// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/doors/edits/away_replay.dart';
import 'package:front_porch_ai/services/chat/away_self_care.dart';
import 'package:front_porch_ai/services/chat/body_clock.dart';
import 'package:front_porch_ai/services/chat/group_member_realism.dart';

void main() {
  final start = DateTime.utc(2026, 12, 29, 12);
  AwayCareResult advance(
    AwayCare state,
    Map<String, int> bars,
    Map<String, double> carry,
    int minutes,
    int end, {
    List<String> enabled = const ['hunger', 'energy', 'bladder', 'hygiene'],
  }) => advanceAwayCare(
    care: state,
    current: bars,
    carry: carry,
    enabled: enabled,
    pace: BodyPace.normal,
    end: start.add(Duration(minutes: end)),
    minutes: minutes,
  );

  test('deleting a middle beat replays later care and restamps its rewind', () {
    final initial = advance(const AwayCare(), {'energy': 30}, {}, 20, 20, enabled: ['energy']);
    final middle = advance(initial.care, initial.bars, initial.carry, 20, 40, enabled: ['energy']);
    final last = advance(middle.care, middle.bars, middle.carry, 20, 60, enabled: ['energy']);
    ChatMessage beat(AwayCareResult before, AwayCareResult after, int end) => ChatMessage(
      text: 'beat',
      sender: 'A',
      isUser: false,
      metadata: {
        kNeedsPreWearByMember: {'b': before.bars},
        kNeedsPreWearCarryByMember: {'b': before.carry},
        kNeedsWornByMember: {'b': after.bars},
        kAwayCareBefore: {'b': before.care.toJson()},
        kAwayCareAfter: {
          'b': {
            ...after.care.toJson(),
            'minutes': 20,
            'enabled': ['energy'],
            'end': start.add(Duration(minutes: end)).toIso8601String(),
          },
        },
      },
    );
    final tail = beat(middle, last, 60);
    expect(replayAwayAfterDelete(beat(initial, middle, 40), [tail], 'b', live: middle.care.interrupt(start)), isNull);
    expect(replayAwayAfterDelete(tail, [], 'b')!.care.elapsed, 40);
    final next = replayAwayAfterDelete(beat(initial, middle, 40), [tail], 'b')!;
    expect(next.care.elapsed, 40);
    expect(next.care.recent, isEmpty);
    expect(next.bars, middle.bars);
    final back = replayAwayAfterDelete(tail, [], 'b')!;
    expect(back.care.elapsed, 20);
    expect(back.carry, initial.carry);
  });
  test('twenty minutes of rest recover only partial tiredness, not a full nap', () {
    final a = advance(const AwayCare(), {'energy': 30}, {}, 20, 20, enabled: ['energy']);
    expect(a.care.kind, 'energy');
    expect(a.care.elapsed, 20);
    expect(a.bars['energy'], greaterThan(30));
    expect(a.bars['energy'], lessThan(60));
    final returned = a.care.interrupt(start.add(const Duration(minutes: 20)));
    expect(returned.kind, isNull);
    expect(returned.prompt, contains('20 minutes'));
    expect(returned.prompt, isNot(contains('60 minutes')));
  });
  test('a meal interrupted before completion cannot restore hunger', () {
    final a = advance(const AwayCare(), {'hunger': 35}, {}, 10, 10, enabled: ['hunger']);
    expect(a.care.kind, 'hunger');
    expect(a.bars['hunger'], lessThanOrEqualTo(35));
    expect(a.care.interrupt(start.add(const Duration(minutes: 10))).prompt, contains('before completion'));
    final b = advance(a.care, a.bars, a.carry, 15, 25, enabled: ['hunger']);
    expect(b.bars['hunger'], greaterThan(35));
    expect(b.care.prompt, contains('ate a meal (25 minutes)'));
  });
  test('splitting story time changes neither body nor lasting experience', () {
    final bars = {'energy': 30, 'hunger': 80, 'bladder': 90, 'hygiene': 80};
    final whole = advance(const AwayCare(), bars, {}, 60, 60);
    final part = advance(const AwayCare(), bars, {}, 20, 20);
    final tail = advance(part.care, part.bars, part.carry, 40, 60);
    expect(whole.bars, tail.bars);
    expect(whole.care.toJson(), tail.care.toJson());
  });
  test('persisted member state wraps only that member and respects disabled needs', () {
    final a = advance(const AwayCare(), {'energy': 30}, {}, 20, 20, enabled: ['energy']);
    final state = GroupMemberRealism()..awayCare = a.care;
    final saved = GroupMemberRealism.fromJson(state.toJson());
    expect(saved.awayCare.toJson(), a.care.toJson());
    expect(GroupMemberRealism().awayCare.prompt, isEmpty);
    final disabled = advance(saved.awayCare, a.bars, a.carry, 10, 30, enabled: []);
    expect(disabled.bars, a.bars);
    expect(disabled.care.kind, isNull);
  });
}
