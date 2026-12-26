// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/services/waifu/waifu_review.dart';
import 'package:front_porch_ai/ui/dialogs/model_settings_dialog.dart';
import 'package:front_porch_ai/ui/waifu/waifu_member_model_body.dart';

import '../../helpers/double_tap.dart';

void main() {
  WaifuSession team([String project = "project"]) =>
      WaifuSession(
          folderRoot: project,
          coworker: CharacterCard(name: 'Clover'),
        )
        ..addMember(CharacterCard(name: 'Luna'))
        ..addMember(CharacterCard(name: 'Violet'));
  test(
    'archived speakers keep task history and rejoin with their own slot',
    () async {
      final root = await Directory.systemTemp.createTemp('studio-roster');
      addTearDown(() => root.delete(recursive: true));
      final store = WaifuStore(root.path);
      final s = team(root.path);
      s.configure(1, StudioRole.architect, 'models/one.gguf');
      s.transcript.add(const WaifuMessage.assistant('Reported'));
      s.addTask('Review')
        ..reviewer = 2
        ..lane = WaifuLane.review
        ..turns.add(
          const WaifuTaskTurn(start: 0, end: 1, speaker: 0, review: true),
        );
      s.running = true;
      expect(s.removeMember(0, 1), isFalse);
      s.running = false;
      expect(s.removeMember(0, 1), isTrue);
      await store.saveLast(s);
      final saved = (await store.loadLast())!;
      expect(saved.activeMember, 1);
      expect(saved.roster, [1, 2]);
      expect(saved.model(1), 'models/one.gguf');
      expect(saved.role(1), StudioRole.architect);
      expect(saved.feelings.feelings.single.memberId, '2');
      final task = saved.tasks.single;
      expect(task.owner, 1);
      expect(task.reviewer, isNull);
      expect(saved.member(task.turns.single.speaker).name, 'Clover');
      saved.selectMember(0);
      expect(saved.activeMember, 1);
      expect(saved.invite(CharacterCard(name: 'Clover')), 0);
      expect(saved.memberCount, 3);
      expect(saved.roster, [0, 1, 2]);
    },
  );
  testWidgets('assign role and transfer the active member’s cards once', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1440, 900);
    addTearDown(t.view.reset);
    final s = team();
    final task = s.addTask('Make coffee');
    // The per-member gear is gone; role, model and removal now live in the
    // shared Model Settings dialog's teammate tab. Open it scoped to the active
    // member — provider-light, so no backend rig is needed here.
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => ModelSettingsDialog(
                  team: WaifuTeamScope(session: s, initialSlot: s.activeMember),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    Future<void> openTeam() async {
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
    }

    Future<void> tap(Finder f) async {
      await t.tap(f);
      await t.pumpAndSettle();
    }

    s.configure(
      1,
      StudioRole.architect,
      const WaifuMemberModel.remote(
        'https://example.org/v1',
        'project-model',
      ).encode(),
    );
    await openTeam();
    await tap(find.widgetWithText(ChoiceChip, 'Luna'));
    expect(find.text('project-model'), findsOneWidget);
    expect(find.textContaining('route to example.org.'), findsOneWidget);
    await doubleTapNoFrame(t, find.text('Apply'));
    await t.pumpAndSettle();
    expect(s.role(1), StudioRole.architect);
    expect(s.modelChoice(1).modelId, 'project-model');
    await openTeam();
    await tap(find.text('Generalist'));
    await tap(find.text('Reviewer').last);
    await doubleTapNoFrame(t, find.text('Apply'));
    await t.pumpAndSettle();
    expect(waifuTurnVoice(s), contains('role is Reviewer'));

    await openTeam();
    await tap(find.text('Remove from team…'));
    await doubleTapNoFrame(t, find.text('Transfer and remove'));
    expect(s.activeMember, 1);
    expect(task.owner, 1);
    expect(s.roster, [1, 2]);
  });
}
