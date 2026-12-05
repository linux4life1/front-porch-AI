// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

// The thread count the preset editor suggests for KoboldCpp. Two stories
// live here.
//
// The Mac one: a preset made on an 18-core machine asked for 17 threads —
// every core but one, the twelve efficiency cores included — so reading a
// long prompt starved the app's window (the engine printed "Reported frame
// time is older than the last one" for every frame it missed) and ran the
// maths on the slow cores. Hence: performance cores only, two kept back.
//
// The Windows one, which is why `physical` is nullable now. The rule used to
// take a plain `int`, and the probe answered with the LOGICAL thread count
// whenever it could not ask the OS — and on Windows the only way it asked
// was `wmic`, which Microsoft removed from Windows 11 24H2 and 25H2 in the
// August 2026 preview update. So a 16-thread machine presented itself as
// "16 cores, evidently without hyper-threading" and was handed 15 threads:
// seven of eight cores double-booked and no core left free for the app, which
// is the exact opposite of the promise this file was written to keep.

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/cpu_topology.dart';

void main() {
  test(
    'Apple Silicon gets its performance cores, never the efficiency ones',
    () {
      // An M5 Max: 6 "Super" + 12 "Performance" cores, no efficiency ones;
      // two fast cores stay with the app.
      expect(
        workerThreadsFor(
          topology: const CpuTopology(
            logical: 18,
            physical: 18,
            performance: 18,
          ),
        ),
        16,
      );
      // An M4 Pro: 10 performance + 4 efficiency.
      expect(
        workerThreadsFor(
          topology: const CpuTopology(
            logical: 14,
            physical: 14,
            performance: 10,
          ),
        ),
        8,
      );
      // A base chip with 4 performance + 6 efficiency keeps its four.
      expect(
        workerThreadsFor(
          topology: const CpuTopology(
            logical: 10,
            physical: 10,
            performance: 4,
          ),
        ),
        4,
      );
    },
  );

  test('with hyper-threading the physical cores are used; the second threads '
      'keep the app responsive', () {
    expect(
      workerThreadsFor(topology: const CpuTopology(logical: 16, physical: 8)),
      8,
    );
    expect(
      workerThreadsFor(topology: const CpuTopology(logical: 32, physical: 16)),
      16,
    );
  });

  test('without hyper-threading one core stays free for the app', () {
    // Threads equal cores AND the OS said so: there are no second threads to
    // absorb the window's work, so a whole core is kept back.
    expect(
      workerThreadsFor(topology: const CpuTopology(logical: 8, physical: 8)),
      7,
    );
    expect(
      workerThreadsFor(topology: const CpuTopology(logical: 16, physical: 16)),
      15,
    );
  });

  test('cores unknown: half the threads are assumed, never every thread '
      'but one', () {
    // The bug in report form — an 8-core/16-thread machine whose probes came
    // back empty. It was offered 15 threads; it gets 8 now.
    expect(workerThreadsFor(topology: const CpuTopology(logical: 16)), 8);
    expect(workerThreadsFor(topology: const CpuTopology(logical: 32)), 16);
    expect(workerThreadsFor(topology: const CpuTopology(logical: 12)), 6);
  });

  test('a small machine never goes below one thread', () {
    expect(
      workerThreadsFor(topology: const CpuTopology(logical: 1, physical: 1)),
      1,
    );
    expect(
      workerThreadsFor(topology: const CpuTopology(logical: 2, physical: 2)),
      1,
    );
    expect(
      workerThreadsFor(
        topology: const CpuTopology(logical: 2, physical: 2, performance: 0),
      ),
      1,
    );
    expect(workerThreadsFor(topology: const CpuTopology(logical: 1)), 1);
    expect(workerThreadsFor(topology: const CpuTopology(logical: 2)), 1);
  });

  // The invariant the whole file exists for, checked over every shape rather
  // than the handful of machines someone happened to own.
  test('a worker is never booked onto more threads than the machine has', () {
    for (final logical in [1, 2, 3, 4, 6, 8, 12, 16, 24, 32, 64]) {
      for (final physical in [null, 1, 2, 4, 8, logical]) {
        final topology = CpuTopology(logical: logical, physical: physical);
        final threads = workerThreadsFor(topology: topology);
        final reason = '$logical threads / $physical cores';
        expect(threads, greaterThanOrEqualTo(1), reason: reason);
        expect(
          threads,
          lessThanOrEqualTo(logical),
          reason: '$reason oversubscribed the box',
        );
        if (physical != null) {
          // Cores are known: never more threads than cores.
          expect(
            threads,
            lessThanOrEqualTo(physical),
            reason: '$reason double-booked a core',
          );
          // Known and not hyper-threaded: one core stays free.
          if (physical == logical && logical > 1) {
            expect(
              threads,
              lessThanOrEqualTo(physical - 1),
              reason: '$reason left no core for the app',
            );
          }
        } else {
          // Provenance unknown: assume two threads per core.
          expect(
            threads,
            lessThanOrEqualTo((logical + 1) ~/ 2),
            reason: '$reason assumed no hyper-threading',
          );
        }
      }
    }
  });

  test('the cores a worker may use are the real ones, or half the threads',
      () {
    expect(const CpuTopology(logical: 16, physical: 8).cores, 8);
    expect(const CpuTopology(logical: 16, physical: 16).cores, 16);
    expect(const CpuTopology(logical: 16).cores, 8);
    expect(const CpuTopology(logical: 3).cores, 1);
    expect(const CpuTopology(logical: 1).cores, 1);
    expect(const CpuTopology(logical: 16, physical: 8).measured, isTrue);
    expect(const CpuTopology(logical: 16).measured, isFalse);
    // The fast cores are what the maths should run on where they are known.
    expect(
      const CpuTopology(logical: 14, physical: 14, performance: 10).fastCores,
      10,
    );
    expect(const CpuTopology(logical: 16, physical: 8).fastCores, 8);
  });
}
