// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/services/waifu/waifu_practice_client.dart';
import 'package:front_porch_ai/services/waifu/waifu_review.dart';

import 'waifu_home_view.dart';
import 'waifu_page.dart';
import 'waifu_practice_guide.dart';
import 'waifu_wizard_page.dart';

class WaifuPractice extends StatefulWidget {
  const WaifuPractice({super.key, this.store});
  final WaifuStore? store;
  @override
  State<WaifuPractice> createState() => _WaifuPracticeState();
}

class _WaifuPracticeState extends State<WaifuPractice> {
  Key _navigation = UniqueKey();
  final _step = ValueNotifier(0);

  @override
  void dispose() {
    _step.dispose();
    super.dispose();
  }

  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final saved = await widget.store?.practiceStep() ?? 0;
    if (!mounted) return;
    setState(() {
      _loading = false;
      _step.value = saved;
    });
  }

  Future<void> _save(int step) async {
    if (_step.value == step) return;
    _step.value = step;
    try {
      await widget.store?.savePracticeStep(step);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _start(BuildContext home) {
    final navigator = Navigator.of(home);
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => WaifuWizardPage(
          initialFolder: 'Workshop',
          characters: WaifuPracticeClient.library(),
          listDirectory: WaifuPracticeClient.list,
          backendLabel: 'Offline practice',
          onSatDown: (session) {
            final client = WaifuPracticeClient(session);
            _save(client.checkpoint);
            navigator.pushReplacement(_workspace(client));
          },
        ),
      ),
    );
  }

  MaterialPageRoute<void> _workspace(WaifuPracticeClient client) {
    final s = client.session;
    final harness = WaifuHarness(session: s, client: client, sessionId: 'practice');
    return MaterialPageRoute<void>(
      builder: (_) => ScaffoldMessenger(
        child: WaifuPage(session: s, harness: harness),
      ),
    );
  }

  // Recreate a milestone from synthetic data only. Never save drafts, messages,
  // permissions or project paths. Legacy checkpoints 0–18 used the card tour.
  void _resume(BuildContext home) {
    final step = _step.value;
    final cards = WaifuPracticeClient.library();
    final progress = step >= 100
        ? step % 10
        : switch (step) {
            8 || 9 || 16 => 2,
            10 => 3,
            11 || 12 || 13 || 17 || 18 => 4,
            _ => 1,
          };
    final s = WaifuSession(folderRoot: WaifuPracticeClient.folder, coworker: cards[step >= 110 ? 1 : 0]);
    final client = WaifuPracticeClient(s)..inspected = progress > 0;
    if (progress > 0) {
      s.transcript.add(const WaifuMessage.assistant('I found the problem in duration.py. It prints the minutes even when they are zero.'));
    }
    if (progress >= 2) {
      final task = s.addTask(WaifuPracticeClient.title)..lane = WaifuLane.active;
      if (progress >= 3) {
        client
          ..edited = true
          ..tested = true
          ..triedUndo = true;
        final start = s.transcript.length;
        s.transcript.addAll([WaifuMessage.user('${s.taskPrefix(task)}${task.title}'), const WaifuMessage.assistant('Both clock examples passed.')]);
        s.latestPatches = const [WaifuPatch(WaifuPracticeClient.file, WaifuPracticeClient.patch, snapshot: false)];
        task.turns.add(WaifuTaskTurn(start: start, end: s.transcript.length, speaker: 0, review: false, patches: s.latestPatches));
        if (progress >= 4) {
          s.addMember(cards.firstWhere((c) => c.name != s.coworker.name));
          task.lane = WaifuLane.review;
        }
      }
    }
    _save(client.checkpoint);
    Navigator.of(home).push(_workspace(client));
  }

  Widget _home(BuildContext home) => Scaffold(
    body: WaifuHomeView(projects: const [], onSitDown: () => _start(home)),
    bottomNavigationBar: PracticeBar(
      'Click the outlined controls. Text is filled in for you. Choose New project to begin with a sample folder and coworkers.',
      action: ValueListenableBuilder(
        valueListenable: _step,
        builder: (_, step, _) => step == 0 ? const SizedBox.shrink() : TextButton(onPressed: () => _resume(home), child: const Text('Resume practice')),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => PracticeScope(
    exit: () => Navigator.pop(context),
    restart: () {
      _save(0);
      setState(() => _navigation = UniqueKey());
    },
    save: _save,
    finish: () {
      _save(0);
      Navigator.pop(context);
    },
    child: Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            if (_failed) const Text('Practice progress could not be saved.'),
            if (!_loading)
              Expanded(
                child: Navigator(
                  key: _navigation,
                  onGenerateRoute: (_) => MaterialPageRoute<void>(builder: _home),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
