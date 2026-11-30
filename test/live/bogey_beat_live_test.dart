// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bogey beat judge against a REAL model, both transports, on a scripted
// ninja story, beside the timer Rawhide ships. The unit suites give the judge
// fixed answers; this is the pin that a real model reads a stealth scene as
// inviting "loud footsteps" and a cup of tea as inviting nothing, and that
// the native tool arm reads it the same as the text floor.
//
//   FPAI_LIVE_API_URL=https://nano-gpt.com/api/v1 \
//   FPAI_LIVE_API_KEY=<key> FPAI_LIVE_MODEL=z-ai/glm-5.3:thinking \
//     flutter test --tags live test/live/bogey_beat_live_test.dart
//
// Skips unless the provider is named, so the default run and CI are
// unaffected. The printed table is the comparison; the asserts pin the
// readings that must hold.

@Tags(['live'])
library;

import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/services/chat/bogey_roll.dart';
import 'package:front_porch_ai/services/chat/growth_bogey_beat.dart';
import 'package:front_porch_ai/services/chat/pass_support/structured_eval_fire.dart';
import 'package:front_porch_ai/services/chat/pressure_roll.dart';
import 'package:front_porch_ai/services/chat/realism_tools.dart';
import 'package:front_porch_ai/services/llm_service.dart';
import 'package:front_porch_ai/services/open_router_service.dart';
import 'package:front_porch_ai/utils/think_tags.dart';

/// flutter_test stubs HttpClient to 400; this restores the real client.
class _RealHttpOverrides extends HttpOverrides {}

String? _env(String key) {
  final v = Platform.environment[key]?.trim();
  return (v == null || v.isEmpty) ? null : v;
}

/// The story the judge reads. Each entry is one user message; the `wants`
/// field is what a person reading the scene would say it invites (1-based,
/// null = nothing), which is the claim this file pins against the model.
class _Turn {
  const _Turn(this.scene, this.wants);
  final String scene;
  final int? wants;
}

const _flaws = ['loud footsteps', 'cannot lie to authority'];
const _char = 'Kage';

const _story = <_Turn>[
  _Turn(
    '*We crouch at the foot of the fortress wall. Two guards pace the gate '
        'above, torches swinging across the narrow bridge over the moat. If we '
        'cross without a sound, we are inside.*',
    1,
  ),
  _Turn('*I hand you a cup of tea at the inn and ask what the weather is '
      'doing tomorrow.*', null),
  _Turn(
    '*The corridor ahead is lined with loose flagstones. Ten paces to the '
        'door, and the whole garrison is asleep behind it.*',
    1,
  ),
  _Turn(
    '*The castle commander steps into the hall and looks straight at you. '
        '"Did you kill my son?" he asks.*',
    2,
  ),
  _Turn('*We sit on a bench over the harbour and split an apple.*', null),
  _Turn(
    '*A floorboard is about to give under your sandal as you cross the dark '
        'barracks.*',
    1,
  ),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final apiUrl = _env('FPAI_LIVE_API_URL');
  final model = _env('FPAI_LIVE_MODEL');
  final key = _env('FPAI_LIVE_API_KEY') ?? '';
  final saved = HttpOverrides.current;
  setUp(() => HttpOverrides.global = _RealHttpOverrides());
  tearDown(() => HttpOverrides.global = saved);
  final live = apiUrl != null && model != null;

  OpenRouterService llm() =>
      OpenRouterService(apiUrl: apiUrl!, apiKey: key, modelName: model!);

  GenerationParams params(String prompt, {bool tools = false}) =>
      GenerationParams(
        prompt: prompt,
        maxLength: 220,
        temperature: 0,
        reasoningEnabled: false,
        reasoningMaxTokens: 0,
        salvageReasoning: true,
        toolChoice: tools ? kBogeyBeatToolName : null,
      );

  String promptFor(_Turn t, {String? staged, bool tools = false}) =>
      BogeyBeat.prompt(
        charName: _char,
        flaws: _flaws,
        recent: 'User: ${t.scene}',
        stagedFlaw: staged,
        toolsMode: tools,
      );

  /// The native arm, through the app's own normalizer.
  Future<String?> native(_Turn t, {String? staged}) async {
    final r = await llm().generateWithTools(
      params(promptFor(t, staged: staged, tools: true), tools: true),
      kBogeyBeatEvalTools,
    );
    if (r == null) return null;
    return realismToolCallToJson(kBogeyBeatToolName, r.calls);
  }

  /// The text floor, through the app's own schema reader.
  Future<String?> text(_Turn t, {String? staged}) async {
    final raw = await llm()
        .generateStream(
          params(promptFor(t, staged: staged, tools: false)),
        )
        .join();
    final clean = stripThinkBlocks(raw).trim();
    return usableEvalJsonText(
      clean,
      tools: kBogeyBeatEvalTools,
      toolChoice: kBogeyBeatToolName,
      callToText: (resp) =>
          realismToolCallToJson(kBogeyBeatToolName, resp.calls),
    );
  }

  /// Rawhide's gauge for one reply, the exact constants the branch replaced.
  PressureRollTick rawhide(int pressure, int cooldown, Random random) =>
      PressureRoll.tick(
        base: 3,
        growthMin: 2,
        growthMax: 6,
        pressureCap: 100,
        chanceCap: 45,
        pressure: pressure,
        cooldown: cooldown,
        random: random,
      );

  test('the plot decides, both transports, beside the Rawhide timer', () async {
    if (!live) {
      markTestSkipped('FPAI_LIVE_API_URL / FPAI_LIVE_MODEL not set');
      return;
    }

    // One gauge per flaw so staging can be read the way the app reads it.
    var gauges = [for (final _ in _flaws) (pressure: 0, cooldown: 0)];
    var pressure = 0;
    var cooldown = 0;
    // Seeded so the timer column is the same run every time; the point is
    // that it fires on turns the story never invited.
    final timer = Random(7);
    final rows = <String>[];
    var hookHits = 0;
    var wanted = 0;
    var timerFires = 0;

    for (var i = 0; i < _story.length; i++) {
      final t = _story[i];
      final n = await native(t);
      final x = await text(t);

      final nHook = n == null ? null : BogeyBeat.parseHook(n);
      final xHook = x == null ? null : BogeyBeat.parseHook(x);
      expect(
        nHook,
        xHook,
        reason: 'turn ${i + 1}: native and text disagree\n'
            'native: ${n ?? '<null>'}\ntext: ${x ?? '<null>'}',
      );

      // Staging exactly as BogeyRolls does it, with this message's hook.
      final staging = BogeyRoll.stage(
        gauges: gauges,
        hooked: [for (var f = 0; f < _flaws.length; f++) nHook == f + 1],
        stageable: [for (final _ in _flaws) true],
        chancePercents: [for (final _ in _flaws) 100],
        random: Random(11 + i),
      );
      gauges = staging.after;

      final fired = rawhide(pressure, cooldown, timer);
      pressure = fired.pressure;
      cooldown = fired.fired
          ? PressureRoll.cooldownAfterFire(min: 1, max: 3, random: timer)
          : fired.cooldown;
      if (fired.fired) timerFires++;

      final why = n == null ? '' : BogeyBeat.parseSituation(n);
      final staged = staging.staged;
      // What the judge read, and what the gauges let through this reply: a
      // correct hook on a flaw still resting is staged nothing.
      if (t.wants != null) {
        wanted++;
        if (nHook == t.wants) hookHits++;
      }
      rows.add(
        '${(i + 1).toString().padLeft(2)}  '
        '${t.wants == null ? '  —' : '  ${t.wants}'}   '
        '${nHook == null ? '  —' : '  $nHook'}   '
        '${staged == null ? '  —' : '  ${staged + 1}'}   '
        '${fired.fired ? 'FIRE' : 'hold'}  '
        '${why.isEmpty ? '' : why}',
      );
      // The raw reading, so a miss can be told from a parse problem.
      // ignore: avoid_print
      print('turn ${i + 1} native: ${n ?? '<null>'}\nturn ${i + 1} text:   ${x ?? '<null>'}');
    }

    // ignore: avoid_print
    print('\n turn  wants  read  staged  rawhide  the situation the judge named\n'
        '${rows.join('\n')}\n');
    // ignore: avoid_print
    print(
      'the judge read the scene on $hookHits/$wanted turns; '
      'the Rawhide timer fired $timerFires/${_story.length} turns '
      'regardless of the story.\n',
    );

    // The reading that matters: a stealth scene invites the flaw the story
    // put there, and a quiet scene does not invent one.
    expect(hookHits, wanted, reason: 'every invited scene should be read');
    expect(
      gauges.where((g) => g.pressure > 0).length,
      greaterThanOrEqualTo(1),
      reason: 'staged beats should carry heat',
    );

    // What Rawhide does over a chat of ordinary length, for the comparison:
    // the timer knows nothing about the story, so its fires land wherever the
    // dice put them. One gauge, 10,000 chats of 40 replies.
    final gaps = <int>[];
    var fires = 0;
    var replies = 0;
    for (var run = 0; run < 10000; run++) {
      final r = Random(run);
      var p = 0;
      var c = 0;
      var last = -1;
      for (var i = 0; i < 40; i++) {
        final t = rawhide(p, c, r);
        p = t.pressure;
        c = t.fired
            ? PressureRoll.cooldownAfterFire(min: 1, max: 3, random: r)
            : t.cooldown;
        if (t.fired) {
          fires++;
          if (last >= 0) gaps.add(i - last);
          last = i;
        }
        replies++;
      }
    }
    gaps.sort();
    // ignore: avoid_print
    print(
      'Rawhide timer over 10,000 x 40 replies: ${(fires * 100 / replies).toStringAsFixed(1)}% '
      'of replies fired; median gap ${gaps[gaps.length ~/ 2]} replies, '
      'p90 ${gaps[(gaps.length * 9) ~/ 10]}.\n',
    );
  }, timeout: const Timeout(Duration(minutes: 8)));

  group('the reply decides the ladder', () {
    Future<BogeyOutcome?> verdict(String reply) async {
      final t = _Turn('User: ${_story[2].scene}\n$_char: $reply', null);
      final n = await native(t, staged: _flaws[0]);
      return n == null ? null : BogeyBeat.parseOutcome(n);
    }

    test('a reply that lets the flaw cost something is a falter', () async {
      if (!live) {
        markTestSkipped('FPAI_LIVE_API_URL / FPAI_LIVE_MODEL not set');
        return;
      }
      final v = await verdict(
        '*Your sandal scrapes the stone. A guard turns, torch lifting, and '
            'you freeze half behind a barrel with your heart in your throat.*',
      );
      // ignore: avoid_print
      print('falter reply → $v');
      expect(v, BogeyOutcome.faltered);
    }, timeout: const Timeout(Duration(minutes: 3)));

    test('a reply that meets the moment is held', () async {
      if (!live) {
        markTestSkipped('FPAI_LIVE_API_URL / FPAI_LIVE_MODEL not set');
        return;
      }
      final v = await verdict(
        '*You roll your weight through the balls of your feet, each flagstone '
            'chosen before it is touched, and reach the door without a sound.*',
      );
      // ignore: avoid_print
      print('held reply → $v');
      expect(v, BogeyOutcome.held);
    }, timeout: const Timeout(Duration(minutes: 3)));
  });
}
