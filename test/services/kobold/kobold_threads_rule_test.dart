// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/cpu_topology.dart';

void main() {
  test('Apple Silicon gets its performance cores, never the efficiency ones', () {
    expect(workerThreadsFor(topology: const CpuTopology(logical: 18, physical: 18, performance: 18)), 16);
    expect(workerThreadsFor(topology: const CpuTopology(logical: 14, physical: 14, performance: 10)), 8);
    expect(workerThreadsFor(topology: const CpuTopology(logical: 10, physical: 10, performance: 4)), 4);
  });

  test('with hyper-threading the physical cores are used; the second threads '
      'keep the app responsive', () {
    expect(workerThreadsFor(topology: const CpuTopology(logical: 16, physical: 8)), 8);
    expect(workerThreadsFor(topology: const CpuTopology(logical: 32, physical: 16)), 16);
  });

  test('without hyper-threading one core stays free for the app', () {
    expect(workerThreadsFor(topology: const CpuTopology(logical: 8, physical: 8)), 7);
    expect(workerThreadsFor(topology: const CpuTopology(logical: 16, physical: 16)), 15);
  });

  test('cores unknown: half the threads are assumed, never every thread '
      'but one', () {
    expect(workerThreadsFor(topology: const CpuTopology(logical: 16)), 8);
    expect(workerThreadsFor(topology: const CpuTopology(logical: 32)), 16);
    expect(workerThreadsFor(topology: const CpuTopology(logical: 12)), 6);
  });

  test('a small machine never goes below one thread', () {
    expect(workerThreadsFor(topology: const CpuTopology(logical: 1, physical: 1)), 1);
    expect(workerThreadsFor(topology: const CpuTopology(logical: 2, physical: 2)), 1);
    expect(workerThreadsFor(topology: const CpuTopology(logical: 2, physical: 2, performance: 0)), 1);
    expect(workerThreadsFor(topology: const CpuTopology(logical: 1)), 1);
    expect(workerThreadsFor(topology: const CpuTopology(logical: 2)), 1);
  });

  test('a worker is never booked onto more threads than the machine has', () {
    for (final logical in [1, 2, 3, 4, 6, 8, 12, 16, 24, 32, 64]) {
      for (final physical in [null, 1, 2, 4, 8, logical]) {
        final topology = CpuTopology(logical: logical, physical: physical);
        final threads = workerThreadsFor(topology: topology);
        final reason = '$logical threads / $physical cores';
        expect(threads, greaterThanOrEqualTo(1), reason: reason);
        expect(threads, lessThanOrEqualTo(logical), reason: '$reason oversubscribed the box');
        if (physical != null) {
          expect(threads, lessThanOrEqualTo(physical), reason: '$reason double-booked a core');
          if (physical == logical && logical > 1) {
            expect(threads, lessThanOrEqualTo(physical - 1), reason: '$reason left no core for the app');
          }
        } else {
          expect(threads, lessThanOrEqualTo((logical + 1) ~/ 2), reason: '$reason assumed no hyper-threading');
        }
      }
    }
  });

  test('the cores a worker may use are the real ones, or half the threads', () {
    expect(const CpuTopology(logical: 16, physical: 8).cores, 8);
    expect(const CpuTopology(logical: 16, physical: 16).cores, 16);
    expect(const CpuTopology(logical: 16).cores, 8);
    expect(const CpuTopology(logical: 3).cores, 1);
    expect(const CpuTopology(logical: 1).cores, 1);
    expect(const CpuTopology(logical: 16, physical: 8).measured, isTrue);
    expect(const CpuTopology(logical: 16).measured, isFalse);
    expect(const CpuTopology(logical: 14, physical: 14, performance: 10).fastCores, 10);
    expect(const CpuTopology(logical: 16, physical: 8).fastCores, 8);
  });
}
