// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/waifu/waifu_practice_client.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/ui/waifu/waifu_home_view.dart';
import 'package:front_porch_ai/ui/waifu/waifu_page.dart';
import 'package:front_porch_ai/ui/waifu/waifu_wizard_page.dart';
import 'package:front_porch_ai/ui/waifu/waifu_workspace.dart';
import 'package:front_porch_ai/ui/waifu/waifu_ask_dialog.dart';
import 'package:front_porch_ai/ui/waifu/waifu_practice_target.dart';

class _Checkpoint extends WaifuStore {
  _Checkpoint() : super('unused');
  int step = 0;
  @override
  Future<int> practiceStep() async => step;
  @override
  Future<void> savePracticeStep(int next) async {
    step = next;
  }

  @override
  Future<void> saveLast(WaifuSession session) async =>
      fail('Practice must never save a project');
}

// Exercise the normal pages with a synthetic directory and library. Only the backend
// and sample data are shared with practice. No tutorial wrapper or step logic.
Widget _ordinaryHome(BuildContext context) => WaifuHomeView(
  projects: const [],
  onSitDown: () {
    final nav = Navigator.of(context);
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => WaifuWizardPage(
          initialFolder: 'Workshop',
          listDirectory: (path) async => WaifuFolderListing(
            path: path,
            parentPath: null,
            projectHints: const [],
            directories: const [
              WaifuDirEntry(name: 'clock-workshop', path: 'clock-workshop'),
            ],
          ),
          characters: WaifuPracticeClient.library(),
          onSatDown: (s) => nav.pushReplacement(
            MaterialPageRoute<void>(
              builder: (_) => WaifuPage(
                session: s,
                harness: WaifuHarness(
                  session: s,
                  client: WaifuPracticeClient(s),
                  sessionId: 'offline',
                ),
              ),
            ),
          ),
        ),
      ),
    );
  },
);

void main() {
  for (final width in [1024.0, 1440.0]) {
    testWidgets(
      'regular and practice projects use the same wizard, board, approvals and review at $width',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(width, width == 1024 ? 720 : 900);
        addTearDown(t.view.reset);
        final store = _Checkpoint();
        Finder key(String name) => find.byKey(Key('waifu-$name'));
        var guided = false;
        void highlighted(Finder target) {
          final ring = find.ancestor(
            of: target,
            matching: find.byWidgetPredicate(
              (w) => w is PracticeTarget && w.active,
            ),
          );
          expect(
            ring,
            guided ? findsWidgets : findsNothing,
            reason: 'Next action: $target',
          );
        }

        Future<void> tap(Finder target) async {
          highlighted(target);
          await t.ensureVisible(target);
          await t.pumpAndSettle();
          await t.tap(target);
          await t.pumpAndSettle();
        }

        // A running tool animates until the permission dialog is answered.
        Future<void> untilAsk(Finder target) async {
          highlighted(target);
          await t.tap(target);
          await t.pump();
          await t.pump(const Duration(milliseconds: 300));
          for (
            var i = 0;
            i < 15 && find.byType(WaifuAskDialog).evaluate().isEmpty;
            i++
          ) {
            await t.pump(const Duration(milliseconds: 100));
          }
          await t.pump(const Duration(milliseconds: 350));
          expect(find.byType(WaifuAskDialog), findsOneWidget);
        }

        Future<void> answer(String keyName) async {
          await t.tap(key(keyName));
          await t.pumpAndSettle();
        }

        Future<void> status(String label) async {
          await tap(find.byType(DropdownButtonFormField<WaifuLane>));
          await tap(find.text(label).last);
          await tap(find.text('Save task'));
        }

        Future<void> send(String value) async {
          final box = t.widget<TextField>(key('composer'));
          expect(box.readOnly, guided);
          if (guided) {
            expect(box.controller!.text, value);
          } else {
            await t.enterText(key('composer'), value);
          }
          await tap(key('send'));
        }

        for (final practice in [false, true]) {
          await t.pumpWidget(
            MaterialApp(
              key: UniqueKey(),
              home: Scaffold(
                body: practice
                    ? WaifuHomeView(projects: const [], store: store)
                    : Builder(builder: _ordinaryHome),
              ),
            ),
          );
          await t.pumpAndSettle();
          if (practice) await tap(key('tutorial'));
          guided = practice;
          await tap(key('sit-down'));
          expect(find.byType(WaifuWizardPage), findsOneWidget);
          await tap(find.text('clock-workshop'));
          await tap(key('use-folder'));
          expect(
            t.widget<ElevatedButton>(key('wizard-next')).onPressed,
            isNull,
          );
          await tap(find.text('Clover'));
          await tap(key('wizard-next'));
          expect(
            t.widget<ElevatedButton>(key('sit-down-confirm')).onPressed,
            isNull,
          );
          await tap(key('honesty-checkbox'));
          await tap(key('sit-down-confirm'));
          final s = t.widget<WaifuPage>(find.byType(WaifuPage)).session;
          expect(s.folderRoot, 'clock-workshop');
          expect(s.roster, [0]);
          expect(s.mode, WaifuMode.build);
          expect(s.pathMode, WaifuPathMode.folderJail);
          expect(s.transcript, isEmpty);
          expect(
            t
                .widget<WaifuWorkspace>(find.byType(WaifuWorkspace))
                .controller
                .store,
            isNull,
          );
          expect(
            find.textContaining('Clock workshop · Offline practice'),
            practice ? findsOneWidget : findsNothing,
          );
          expect(find.byType(WaifuWorkspace), findsOneWidget);
          await send('Why does the clock show 1h 0m 1s?');
          expect(s.transcript.first.isUser, isTrue);
          await tap(find.text('Board'));
          await tap(find.text('Task'));
          final title = find.byType(TextFormField);
          if (practice) {
            expect(
              t
                  .widget<EditableText>(
                    find.descendant(
                      of: title,
                      matching: find.byType(EditableText),
                    ),
                  )
                  .readOnly,
              isTrue,
            );
          } else {
            await t.enterText(title, 'Hide empty minutes');
          }
          await t.pumpAndSettle();
          await status('In progress');
          expect(s.tasks.single.lane, WaifuLane.active);
          expect(s.tasks.single.title, 'Hide empty minutes');
          await tap(find.byTooltip('Draft message to Clover'));
          expect(
            t.widget<WaifuWorkspace>(find.byType(WaifuWorkspace)).board,
            width >= 1250,
          );
          expect(
            t.widget<TextField>(key('composer')).controller!.text,
            'Task #1 — Hide empty minutes',
          );
          expect(s.tasks.single.turns, isEmpty);
          expect(s.turnWrites, isEmpty);
          await untilAsk(key('send'));
          expect(
            t
                .widget<WaifuAskDialog>(find.byType(WaifuAskDialog))
                .request
                .grant
                ?.project,
            isFalse,
          );
          await answer('ask-deny');
          expect(s.turnWrites, isEmpty);
          expect(s.approvals.allowed, isEmpty);
          if (width < 1250) await tap(find.text('Board'));
          await tap(find.byTooltip('Draft message to Clover'));
          await untilAsk(key('send'));
          await untilAsk(key('ask-once'));
          expect(s.turnWrites.single.relativePath, 'duration.py');
          expect(s.approvals.allowed, isEmpty);
          expect(
            t
                .widget<WaifuAskDialog>(find.byType(WaifuAskDialog))
                .request
                .grant
                ?.project,
            isTrue,
          );
          await answer('ask-remember');
          expect(s.approvals.allowed.single.project, isTrue);
          expect(s.tasks.single.turns.last.patches, isNotEmpty);
          await tap(key('undo'));
          expect(s.turnWrites, isEmpty);
          await tap(key('redo'));
          expect(s.turnWrites, hasLength(1));
          await tap(find.byTooltip('Add team member'));
          await tap(find.text('Luna'));
          expect(s.roster, [0, 1]);
          if (width < 1250) await tap(find.text('Board'));
          await tap(find.byTooltip('Edit task'));
          await status('Review');
          await tap(find.text('Draft review'));
          await tap(find.text('Ask Luna to review'));
          expect(s.tasks.single.reviewer, isNull);
          await tap(key('send'));
          expect(s.tasks.single.reviewer, 1);
          expect(s.tasks.single.owner, 0);
          if (width < 1250) await tap(find.text('Board'));
          await tap(find.byTooltip('Edit task'));
          await status('Done');
          await tap(find.widgetWithText(TextButton, 'Team chat'));
          await send('/remember Omit zero minutes from durations.');
          await tap(find.text('Save lesson'));
          expect(s.lessons, hasLength(1));
          if (!practice) {
            expect(find.text('Finish'), findsNothing);
            continue;
          }
          await tap(find.text('Finish'));
          expect(store.step, 0);
          expect(find.byType(WaifuPage), findsNothing);
        }
      },
    );
  }

  testWidgets(
    'old review checkpoints offer an explicit resume and a fresh wizard',
    (t) async {
      final store = _Checkpoint()..step = 10;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WaifuHomeView(projects: const [], store: store),
          ),
        ),
      );
      await t.tap(find.text('Take the tour'));
      await t.pumpAndSettle();
      await t.tap(find.text('Resume practice'));
      await t.pumpAndSettle();
      expect(
        t.widget<WaifuPage>(find.byType(WaifuPage)).session.tasks.single.lane,
        WaifuLane.active,
      );
      await t.tap(find.byTooltip('Restart tour'));
      await t.pumpAndSettle();
      expect(store.step, 0);
      expect(find.text('New project'), findsOneWidget);
      expect(find.byType(WaifuWorkspace), findsNothing);
    },
  );
  testWidgets('Plan stays read-only and restarting discards practice changes', (
    t,
  ) async {
    final store = _Checkpoint();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WaifuHomeView(projects: const [], store: store),
        ),
      ),
    );
    Future<void> tap(Finder f) async {
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await tap(find.text('Take the tour'));
    await tap(find.text('New project'));
    await tap(find.text('clock-workshop'));
    await tap(find.text('Use this folder'));
    await tap(find.text('Luna'));
    await tap(find.text('Next: Start'));
    await tap(find.text('Plan'));
    await tap(find.byKey(const Key('waifu-honesty-checkbox')));
    await tap(find.byKey(const Key('waifu-sit-down-confirm')));
    final s = t.widget<WaifuPage>(find.byType(WaifuPage)).session;
    expect(s.mode, WaifuMode.plan);
    expect(s.coworker.name, 'Luna');
    expect(
      t.widget<TextField>(find.byKey(const Key('waifu-composer'))).readOnly,
      isTrue,
    );
    await tap(find.byKey(const Key('waifu-send')));
    expect(s.turnWrites, isEmpty);
    expect(s.approvals.recent, isEmpty);
    expect(
      s.transcript.any((m) => m.chips.any((chip) => chip.name == 'read')),
      isTrue,
    );
    await tap(find.byTooltip('Exit tour'));
    await tap(find.text('Take the tour'));
    await tap(find.text('Resume practice'));
    expect(
      t.widget<WaifuPage>(find.byType(WaifuPage)).session.coworker.name,
      'Luna',
    );
    await tap(find.byTooltip('Restart tour'));
    expect(store.step, 0);
    expect(find.text('Resume practice'), findsNothing);
  });
  test(
    'checkpoint never becomes a workspace or modifies the project index',
    () async {
      final dir = await Directory.systemTemp.createTemp('practice-');
      addTearDown(() => dir.delete(recursive: true));
      final store = WaifuStore(dir.path);
      expect(await store.practiceStep(), 0);
      await store.savePracticeStep(7);
      expect(await WaifuStore(dir.path).practiceStep(), 7);
      expect(await store.listProjects(), isEmpty);
      expect(await store.loadLast(), isNull);
      await store.savePracticeStep(0);
      expect(await store.practiceStep(), 0);
    },
  );
}
