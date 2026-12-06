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

@Tags(['golden'])
@TestOn('linux')
library;

// T2 batch B, row 6 — the chat's transient overlays: the inline generation
// status bar and the two full-screen evaluation cards (test/golden/COVERAGE.md).
// The pre-#788 version of this file is in git history; this one runs on the
// REBUILT harness (real production theme, committed Inter TTFs, fixed surface)
// and adds the direct matchers the quality guard requires per body.
//
// Every widget here owns a perpetual ticker — GenerationStatusBar runs a
// 250 ms elapsed Timer.periodic, both overlays run repeating AnimationControllers
// — so every body uses settle: false: a bounded 2x50 ms pump captures the first
// rendered frame instead of hanging pumpAndSettle.
//
// The two overlays return Positioned.fill, so they need a Stack ancestor; the
// bodies wrap each in SizedBox > Stack over a solid backdrop, exactly the shape
// the chat page gives them.
//
// FROZEN BACKDROP: both overlays sit inside FrozenBackdropBlur, which rasterizes
// the backdrop through the engine and only reveals it once that round trip lands
// (`Opacity(opacity: _captured ? 1 : 0)` plus a RawImage keyed
// FrozenBackdropBlur.stillKey). A bounded settle cannot say when it lands, so
// the overlay bodies run a FIXED number of real-async turns before capture
// ([_settleFrozenBackdrops]): the still is then present in every pass and the
// fake clock never moves (every pump is zero-duration), so the pulse/rotate
// phase behind it is identical too. A run where the raster round trip never
// lands fails the direct matcher below instead of quietly writing different
// pixels — nondeterminism becomes a loud failure, not a flaky diff.
//
// The overlay bodies also pass `childBuilder`, not `child`: the captured still
// lives in the overlay's State, and a plain `child` would reuse that State
// across the light and dark passes, painting the dark pass with the light
// pass's backdrop. A fresh widget per pass means a fresh capture per pass.
//
// Quality guard: every body carries its own direct matcher(s) proving the
// surface rendered — `expectThemedGoldens` lives in the harness file and the
// census cannot resolve it cross-file (test/quality/ rule Z).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:front_porch_ai/models/models.dart' show GenerationPhase;
import 'package:front_porch_ai/ui/chat_components/chat_components.dart'
    show
        FrozenBackdropBlur,
        GenerationStatusBar,
        ObjectiveCheckOverlay,
        RealismProcessingOverlay;

import '../support/creator_test_support.dart';
import '../support/fakes.dart';
import '../support/golden_app.dart';

/// The overlay card the two evaluation overlays share. Kept as one helper so
/// the pump shape (bounded box, Stack, solid backdrop) cannot drift between
/// bodies.
Widget _overlayHost(Widget overlay) => SizedBox(
  width: 680,
  height: 560,
  child: Stack(
    children: [
      Positioned.fill(child: Container(color: const Color(0xFF0A0A1A))),
      overlay,
    ],
  ),
);

/// Drive [FrozenBackdropBlur]'s engine round trip to completion with a fixed
/// number of real-async turns. See the header note: fixed iteration count and
/// zero-duration pumps keep both the presence of the still and the animation
/// phase behind it identical on every run.
Future<void> _settleFrozenBackdrops(WidgetTester tester) async {
  for (var i = 0; i < 25; i++) {
    if (find.byKey(FrozenBackdropBlur.stillKey).evaluate().isNotEmpty) break;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
}

/// The still is mounted once the blur landed. Asserting it turns a missed
/// raster round trip into a clear failure instead of a pixel diff.
void _expectBackdropRevealed() {
  expect(find.byKey(FrozenBackdropBlur.stillKey), findsOneWidget);
}

void main() {
  setupPathProviderMock();

  // ── GenerationStatusBar ────────────────────────────────────────────────────

  testWidgets('GenerationStatusBar — idle', (tester) async {
    final chat = FakeChatService();
    addTearDown(chat.dispose);

    await expectThemedGoldens(
      tester,
      child: GenerationStatusBar(chatService: chat),
      group: 'overlays',
      name: 'status_bar_idle',
      surface: const Size(800, 90),
      settle: false,
    );
    // Direct matchers (quality-guard rule Z): the bar rendered the idle phase,
    // not an error box, and shows no throughput metrics in that phase.
    expect(find.byType(GenerationStatusBar), findsOneWidget);
    expect(find.text('Idle'), findsOneWidget);
    expect(find.textContaining('t/s'), findsNothing);
  });

  testWidgets('GenerationStatusBar — generating (50 % progress, 32 t/s)', (
    tester,
  ) async {
    final chat = FakeChatService(
      generationPhase: GenerationPhase.generating,
      generationProgress: 0.50,
      tokensGenerated: 128,
      maxTokens: 256,
      tokensPerSecond: 32.4,
    );
    addTearDown(chat.dispose);

    await expectThemedGoldens(
      tester,
      child: GenerationStatusBar(chatService: chat),
      group: 'overlays',
      name: 'status_bar_generating',
      surface: const Size(800, 90),
      settle: false,
    );
    // The generating phase is the only one that shows the metric trio, so the
    // three seeded numbers prove the bar read the service rather than defaults.
    expect(find.byType(GenerationStatusBar), findsOneWidget);
    expect(find.text('Generating response...'), findsOneWidget);
    expect(find.text('32.4 t/s'), findsOneWidget);
    expect(find.text('128 / 256'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
  });

  testWidgets('GenerationStatusBar — prefilling (large prompt)', (
    tester,
  ) async {
    final chat = FakeChatService(
      generationPhase: GenerationPhase.prefilling,
      prefillElapsedSeconds: 3.0,
      prefillPromptTokens: 4200,
    );
    addTearDown(chat.dispose);

    await expectThemedGoldens(
      tester,
      child: GenerationStatusBar(chatService: chat),
      group: 'overlays',
      name: 'status_bar_prefilling',
      surface: const Size(800, 90),
      settle: false,
    );
    // Measured prefill metrics render the elapsed seconds and the abbreviated
    // prompt-token count (4200 -> ~4.2K).
    expect(find.byType(GenerationStatusBar), findsOneWidget);
    expect(find.textContaining('Processing prompt'), findsOneWidget);
    expect(find.textContaining('~4.2K tokens'), findsOneWidget);
  });

  // ── ObjectiveCheckOverlay ──────────────────────────────────────────────────

  testWidgets('ObjectiveCheckOverlay — checking completion', (tester) async {
    final chat = FakeChatService();
    addTearDown(chat.dispose);

    await expectThemedGoldens(
      tester,
      childBuilder: () =>
          _overlayHost(ObjectiveCheckOverlay(chatService: chat)),
      group: 'overlays',
      name: 'objective_check',
      surface: const Size(720, 620),
      settle: false,
      afterPump: _settleFrozenBackdrops,
    );
    expect(find.byType(ObjectiveCheckOverlay), findsOneWidget);
    expect(find.text('Objective Engine'), findsOneWidget);
    expect(find.text('Evaluating objective & task completion'), findsOneWidget);
    // The three evaluation pills and the skip affordance are the card's body.
    expect(find.text('Completion'), findsOneWidget);
    expect(find.text('Skip goal check'), findsOneWidget);
    _expectBackdropRevealed();
  });

  // ── RealismProcessingOverlay ───────────────────────────────────────────────

  testWidgets('RealismProcessingOverlay — realism eval (initializing)', (
    tester,
  ) async {
    final chat = FakeChatService(isEvaluatingRealism: true);
    addTearDown(chat.dispose);

    await expectThemedGoldens(
      tester,
      childBuilder: () => _overlayHost(
        RealismProcessingOverlay(chatService: chat, isGreeting: false),
      ),
      group: 'overlays',
      name: 'realism_eval',
      surface: const Size(720, 620),
      settle: false,
      afterPump: _settleFrozenBackdrops,
    );
    expect(find.byType(RealismProcessingOverlay), findsOneWidget);
    expect(find.text('Realism Engine'), findsOneWidget);
    expect(
      find.text('Evaluating relationship, mood & scene state'),
      findsOneWidget,
    );
    // The non-greeting pill row is the five-axis one.
    expect(find.text('Relationship'), findsOneWidget);
    expect(find.text('Scene'), findsOneWidget);
    _expectBackdropRevealed();
  });

  testWidgets('RealismProcessingOverlay — greeting baseline capture', (
    tester,
  ) async {
    final chat = FakeChatService(isProcessingGreeting: true);
    addTearDown(chat.dispose);

    await expectThemedGoldens(
      tester,
      childBuilder: () => _overlayHost(
        RealismProcessingOverlay(chatService: chat, isGreeting: true),
      ),
      group: 'overlays',
      name: 'realism_greeting',
      surface: const Size(720, 620),
      settle: false,
      afterPump: _settleFrozenBackdrops,
    );
    expect(find.byType(RealismProcessingOverlay), findsOneWidget);
    expect(find.text('Reading the room...'), findsOneWidget);
    expect(
      find.text('Capturing emotional baseline from opening message'),
      findsOneWidget,
    );
    // The greeting branch swaps the pill row to the three bonding axes.
    expect(find.text('Bond'), findsOneWidget);
    expect(find.text('Trust'), findsOneWidget);
    _expectBackdropRevealed();
  });

  testWidgets('RealismProcessingOverlay — verifying (pass 1/2)', (
    tester,
  ) async {
    final chat = FakeChatService(
      isVerifyingRealism: true,
      verificationPass: 1,
      verificationMaxPasses: 2,
    );
    addTearDown(chat.dispose);

    await expectThemedGoldens(
      tester,
      childBuilder: () => _overlayHost(
        RealismProcessingOverlay(chatService: chat, isGreeting: false),
      ),
      group: 'overlays',
      name: 'realism_verifying',
      surface: const Size(720, 620),
      settle: false,
      afterPump: _settleFrozenBackdrops,
    );
    expect(find.byType(RealismProcessingOverlay), findsOneWidget);
    // The verifying branch titles the card with the director pass counter.
    expect(find.textContaining('Verifying Realism output'), findsOneWidget);
    expect(find.textContaining('pass 1/2'), findsOneWidget);
    expect(
      find.textContaining('Director thread checking deltas'),
      findsOneWidget,
    );
    _expectBackdropRevealed();
  });
}
