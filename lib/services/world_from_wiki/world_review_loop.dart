// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The creator's loop, the shape Porch Stories' StoryAgent.run has and the
// maintainer asked for here: generate, gate in code, review with a second
// call, feed the objection back, bounded tries, and keep the best valid
// answer so a harsh reviewer never dead-ends the run. Plain Dart.

import 'package:flutter/foundation.dart';
import 'world_progress_copy.dart';

class WorldVerdict {
  const WorldVerdict({required this.pass, this.problems = const [], this.parsed = true, this.added = ''});

  static const skipped = WorldVerdict(pass: true, parsed: false);

  final bool pass;
  final List<String> problems;
  final bool parsed;

  final String added;
}

class WorldLoopNote {
  const WorldLoopNote({required this.stage, required this.attempt, required this.verdict, required this.note});

  final String stage;
  final int attempt;

  final String verdict;
  final String note;

  @override
  String toString() => '$stage try $attempt: $verdict — $note';
}

class WorldLoopResult<T> {
  const WorldLoopResult({
    required this.best,
    required this.notes,
    required this.tries,
    required this.passed,
    required this.bestAttempt,
  });

  final T? best;
  final List<WorldLoopNote> notes;
  final int tries;
  final bool passed;

  final int bestAttempt;
}

Future<WorldLoopResult<T>> runWorldLoop<T>({
  required String stage,
  required int tries,
  required Future<T?> Function(int attempt, T? previous, List<String> feedback) generate,
  required List<String> Function(T output) gate,
  Future<WorldVerdict> Function(T output)? review,
  void Function(String status)? status,
  bool Function()? stop,
}) async {
  final notes = <WorldLoopNote>[];
  T? previous;
  var feedback = const <String>[];
  T? best;
  var bestProblems = 1 << 30;
  var bestAttempt = 0;
  final rounds = tries < 1 ? 1 : tries;
  for (var attempt = 1; attempt <= rounds; attempt++) {
    if (stop?.call() ?? false) break;
    status?.call(attempt == 1 ? stage : worldProgressRevising(stage, feedback, attempt, rounds));
    final output = await generate(attempt, previous, feedback);
    if (output == null) {
      notes.add(WorldLoopNote(stage: stage, attempt: attempt, verdict: 'NONE', note: 'no answer'));
      continue;
    }
    final problems = gate(output);
    if (problems.isNotEmpty) {
      notes.add(WorldLoopNote(stage: stage, attempt: attempt, verdict: 'INVALID', note: problems.join('; ')));
      if (problems.length < bestProblems) {
        best = output;
        bestProblems = problems.length;
        bestAttempt = attempt;
      }
      previous = output;
      feedback = problems;
      continue;
    }
    best = output;
    bestProblems = 0;
    bestAttempt = attempt;
    if (review == null) {
      notes.add(WorldLoopNote(stage: stage, attempt: attempt, verdict: 'PASS', note: 'gate passed'));
      return WorldLoopResult(best: best, notes: notes, tries: attempt, passed: true, bestAttempt: attempt);
    }
    status?.call(worldProgressReviewerReading(stage));
    final verdict = await review(output);
    if (!verdict.parsed) {
      notes.add(
        WorldLoopNote(
          stage: stage,
          attempt: attempt,
          verdict: 'PASS',
          note: 'the review could not be read, so the result was accepted',
        ),
      );
      return WorldLoopResult(best: best, notes: notes, tries: attempt, passed: true, bestAttempt: attempt);
    }
    if (verdict.pass) {
      status?.call(worldProgressStagePassed(stage));
      notes.add(WorldLoopNote(stage: stage, attempt: attempt, verdict: 'PASS', note: 'review passed'));
      return WorldLoopResult(best: best, notes: notes, tries: attempt, passed: true, bestAttempt: attempt);
    }
    notes.add(WorldLoopNote(stage: stage, attempt: attempt, verdict: 'FAIL', note: verdict.problems.join('; ')));
    previous = output;
    feedback = verdict.problems;
  }
  for (final n in notes) {
    debugPrint('[World] $n');
  }
  return WorldLoopResult(best: best, notes: notes, tries: rounds, passed: false, bestAttempt: bestAttempt);
}
