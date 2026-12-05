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

import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';

/// How many REAL cores the machine has, and whether the OS actually said so.
///
/// Everything CPU-bound (KoboldCpp threads, ONNX intra-op threads, sherpa
/// transcription and speech workers) asks this one question here, because
/// `Platform.numberOfProcessors` counts *threads*, and a thread count used as
/// a core count books every hyper-threaded core twice. An 8-core machine with
/// 16 threads was offered 15 worker threads: seven cores double-booked and no
/// core left for the app — the one thing the rule existed to keep free.
///
/// Two consequences the rest of the app must honour:
///  * [physical] is nullable on purpose. A guess may never wear a
///    measurement's clothes; `int` here was the original bug's hiding place.
///  * [cores] assumes hyper-threading when the OS would not say, so the
///    worst case is a slightly slower generation, never a starved window.
@immutable
class CpuTopology {
  const CpuTopology({
    required this.logical,
    this.physical,
    this.performance,
  });

  /// Logical processors (threads) — `Platform.numberOfProcessors`.
  final int logical;

  /// Real cores, or null when no probe answered.
  final int? physical;

  /// The fast cores on a chip with two kinds (Apple Silicon's P-cores);
  /// null where there is no such split.
  final int? performance;

  /// True only when the OS named the cores.
  bool get measured => physical != null;

  /// Cores a CPU-bound worker may spread across. When the OS would not say,
  /// this is half the threads — the pessimistic read, never the greedy one.
  int get cores => physical ?? (logical > 1 ? logical ~/ 2 : logical);

  /// The cores worth running maths on: the fast ones where the chip sorts
  /// its own cores into fast and slow.
  int get fastCores => performance ?? cores;

  @override
  String toString() =>
      'CpuTopology(logical: $logical, physical: $physical, '
      'performance: $performance)';
}

CpuTopology? _cached;

/// The machine's cores, probed once and kept. Cheap to call from anywhere,
/// including a field initializer or an isolate's cold path: the Linux probe
/// reads `/sys` and the Windows probe is one kernel call, so no child process
/// is started on either.
CpuTopology cpuTopology() {
  final known = _cached;
  if (known != null) return known;
  final probed = probeCpuTopology();
  _cached = probed;
  if (!probed.measured) {
    // A silent guess is how this stayed hidden since October.
    debugPrint(
      '[cpu] core count unknown; assuming ${probed.cores} cores of '
      '${probed.logical} threads',
    );
  }
  return probed;
}

/// Threads for ONE CPU-bound worker: never more cores than the machine has.
///
/// A chip whose threads outnumber its cores has second threads to absorb the
/// app's own work, so the worker gets every core. A chip without them keeps
/// one core free — the reason this rule was written after an 18-core preset
/// starved the app window mid-prompt.
int cpuWorkerThreads() =>
    workerThreadsFor(topology: cpuTopology());

/// The law, on the counts it is given. Kept apart from the probing so every
/// branch is testable without a machine shaped like the bug.
int workerThreadsFor({required CpuTopology topology}) {
  final performance = topology.performance;
  if (performance != null && performance > 0) {
    // Two fast cores stay with the app and the engine's own housekeeping;
    // a small chip keeps at least four (or all it has).
    final spare = performance - 2;
    final floor = performance < 4 ? performance : 4;
    return spare > floor ? spare : floor;
  }
  final cores = topology.cores;
  final free = topology.logical > cores ? 0 : 1;
  return (cores - free).clamp(1, topology.logical);
}

/// How many local speech workers to run at once by default. Each one
/// parallelises inside itself (see [cpuWorkerThreads]), so the default is a
/// fraction of the cores rather than a count of every thread on the box.
int ttsWorkerDefault() {
  final cores = cpuTopology().cores;
  final half = cores ~/ 2;
  return (half < 1 ? 1 : half).clamp(1, 8);
}

/// Runs the probes. Split from [cpuTopology] (which caches) so a test can
/// check the probes themselves, and so a failed probe is visible in the
/// returned value rather than thrown at a caller.
@visibleForTesting
CpuTopology probeCpuTopology() {
  final logical = Platform.numberOfProcessors;
  var physical = probePhysicalCores();
  if (physical != null && physical > logical) {
    // A probe that claims more cores than threads has been read wrong;
    // trust the thread count and treat it as no answer at all.
    debugPrint('[cpu] core probe said $physical cores of $logical threads');
    physical = null;
  }
  return CpuTopology(
    logical: logical,
    physical: physical,
    performance: Platform.isMacOS ? probeMacPerformanceCores() : null,
  );
}

/// Real cores by whatever means this OS offers, or null when none answered.
@visibleForTesting
int? probePhysicalCores() {
  try {
    if (Platform.isWindows) {
      return windowsPhysicalCores() ?? coresFromCimOutput(runCimCores());
    }
    if (Platform.isMacOS) return macPhysicalCores();
    if (Platform.isLinux || Platform.isAndroid) {
      final fromSysfs = linuxPhysicalCoresFromSysfs();
      if (fromSysfs != null) return fromSysfs;
      // `lscpu` may be absent (a slim container has no util-linux), and an
      // absent tool is no answer rather than a zero.
      final listing = runLscpuSocketCore();
      return listing == null ? null : coresFromLscpu(listing);
    }
  } catch (e) {
    debugPrint('[cpu] physical core detection failed: $e');
  }
  return null;
}

// -- parsers (pure, so the bug's shape is testable anywhere) --------------

/// The distinct cores in the output of `lscpu -p=socket,core`, whose comment
/// lines start with `#` and whose remaining lines are one per logical
/// processor. A core running two threads appears twice, and core numbers
/// restart at 0 on every socket, so a core is only counted once when the
/// socket is part of its identity: two 8-core sockets print `0..7` twice and
/// are 16 cores, not 8.
///
/// Single-column `lscpu -p=core` output still parses (the socket is then
/// taken to be one), which is what the old reader accepted — and on a
/// multi-socket machine the old reader silently reported half the cores.
/// Null when the text names no core.
@visibleForTesting
int? coresFromLscpu(String output) {
  final cores = <String>{};
  for (final line in output.split('\n')) {
    final trimmed = line.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
    final fields = trimmed.split(',').map((f) => f.trim()).toList();
    final core = fields.last;
    if (core.isEmpty) continue;
    // `socket,core` is the two-column form; a lone column is the core.
    final socket = fields.length > 1 ? fields.first : '0';
    cores.add('$socket:$core');
  }
  return cores.isEmpty ? null : cores.length;
}

/// The sum of the core numbers in `Get-CimInstance Win32_Processor` output,
/// so a machine with two CPUs counts both. Null when none is there.
@visibleForTesting
int? coresFromCimOutput(String? output) {
  if (output == null) return null;
  var total = 0;
  for (final line in output.split('\n')) {
    final value = int.tryParse(line.trim());
    if (value != null && value > 0) total += value;
  }
  return total > 0 ? total : null;
}

/// The records in a `GetLogicalProcessorInformationEx` buffer whose
/// `Relationship` is `RelationProcessorCore` — one per physical core, so the
/// count is the answer. Each record carries its own length at offset 4, so
/// unknown record types (Windows 11 added a module relationship) are stepped
/// over rather than misread.
@visibleForTesting
int countProcessorCoreRecords(Uint8List bytes) {
  const relationProcessorCore = 0;
  final view = ByteData.sublistView(bytes);
  var offset = 0;
  var cores = 0;
  while (offset + 8 <= bytes.length) {
    final relationship = view.getUint32(offset, Endian.little);
    final size = view.getUint32(offset + 4, Endian.little);
    // A record shorter than its own header means the walk has gone wrong;
    // stop on the cores counted rather than read past the buffer.
    if (size < 8) break;
    if (relationship == relationProcessorCore) cores++;
    offset += size;
  }
  return cores;
}

// -- probes ---------------------------------------------------------------

/// Windows, without `wmic` — which Microsoft removed from Windows 11 24H2 and
/// 25H2 in the August 2026 preview update, no longer offered as an optional
/// feature. Asking the kernel needs no tool on disk to be there tomorrow.
int? windowsPhysicalCores() {
  try {
    final kernel32 = DynamicLibrary.open('kernel32.dll');
    final getInformation = kernel32.lookupFunction<
        Int32 Function(
            Int32 relationship, Pointer<Void> buffer, Pointer<Uint32> length),
        int Function(
            int relationship, Pointer<Void> buffer, Pointer<Uint32> length)>(
      'GetLogicalProcessorInformationEx',
    );
    const relationAll = 0xFFFF;
    final length = calloc<Uint32>();
    try {
      length.value = 0;
      // The first call is expected to fail while it reports the size needed.
      getInformation(relationAll, nullptr, length);
      final wanted = length.value;
      if (wanted < 8) return null;
      final buffer = calloc<Uint8>(wanted);
      try {
        length.value = wanted;
        if (getInformation(relationAll, buffer.cast(), length) == 0) {
          return null;
        }
        final got = length.value < wanted ? length.value : wanted;
        final bytes = Uint8List.fromList(buffer.asTypedList(got));
        final cores = countProcessorCoreRecords(bytes);
        return cores > 0 ? cores : null;
      } finally {
        calloc.free(buffer);
      }
    } finally {
      calloc.free(length);
    }
  } catch (e) {
    debugPrint('[cpu] GetLogicalProcessorInformationEx failed: $e');
    return null;
  }
}

/// PowerShell's replacement for the removed `wmic cpu get NumberOfCores`,
/// summed across every CPU. Null when PowerShell is missing or answers
/// nothing usable — a machine can have no PowerShell, it cannot have no
/// kernel32.
String? runCimCores() {
  try {
    final r = Process.runSync('powershell', [
      '-NoProfile',
      '-NonInteractive',
      '-Command',
      '(Get-CimInstance Win32_Processor '
          '-Property NumberOfCores | '
          'Measure-Object -Property NumberOfCores -Sum).Sum',
    ]);
    if (r.exitCode != 0) return null;
    return r.stdout.toString();
  } catch (e) {
    debugPrint('[cpu] CIM core query failed: $e');
    return null;
  }
}

/// Linux and Android: `physical_package_id` with `core_id`, read straight
/// out of sysfs. No `lscpu`, so no util-linux dependency and no subprocess
/// in an isolate's cold path.
int? linuxPhysicalCoresFromSysfs() {
  try {
    final root = Directory('/sys/devices/system/cpu');
    if (!root.existsSync()) return null;
    final cores = <String>{};
    for (final entry in root.listSync(followLinks: false)) {
      final name = entry.uri.pathSegments.last;
      if (!RegExp(r'^cpu\d+$').hasMatch(name)) continue;
      final topology = '${entry.path}/topology/';
      final coreFile = File('${topology}core_id');
      if (!coreFile.existsSync()) continue;
      final core = coreFile.readAsStringSync().trim();
      if (core.isEmpty) continue;
      final packageFile = File('${topology}physical_package_id');
      final package = packageFile.existsSync()
          ? packageFile.readAsStringSync().trim()
          : '0';
      cores.add('$package:$core');
    }
    return cores.isEmpty ? null : cores.length;
  } catch (e) {
    debugPrint('[cpu] sysfs core read failed: $e');
    return null;
  }
}

String? runLscpuSocketCore() {
  try {
    final r = Process.runSync('lscpu', ['-p=socket,core']);
    if (r.exitCode != 0) return null;
    return r.stdout.toString();
  } catch (e) {
    debugPrint('[cpu] lscpu failed: $e');
    return null;
  }
}

/// macOS: `sysctl` is part of the system and is going nowhere, so the
/// existing question stays; only the answer's honesty changed (null instead
/// of the thread count when it does not reply).
int? macPhysicalCores() {
  try {
    final r = Process.runSync('sysctl', ['-n', 'hw.physicalcpu']);
    if (r.exitCode != 0) return null;
    final cores = int.tryParse(r.stdout.toString().trim());
    return cores != null && cores > 0 ? cores : null;
  } catch (e) {
    debugPrint('[cpu] sysctl hw.physicalcpu failed: $e');
    return null;
  }
}

/// Apple Silicon's fast cores: every `hw.perflevelN` cluster that is not the
/// Efficiency one (an M5 Max reports a 6-core "Super" cluster and a 12-core
/// "Performance" cluster; a base chip "Performance" and "Efficiency"). Null
/// on an Intel Mac, which has no such keys, or when the tool cannot be run.
int? probeMacPerformanceCores() {
  try {
    var fast = 0;
    for (var level = 0; level < 4; level++) {
      final name = Process.runSync('sysctl', ['-n', 'hw.perflevel$level.name']);
      if (name.exitCode != 0) break;
      final count = Process.runSync('sysctl', [
        '-n',
        'hw.perflevel$level.physicalcpu',
      ]);
      final cores = int.tryParse(count.stdout.toString().trim()) ?? 0;
      if (name.stdout.toString().trim().toLowerCase() != 'efficiency') {
        fast += cores;
      }
    }
    return fast > 0 ? fast : null;
  } catch (e) {
    debugPrint('[cpu] performance core detection failed: $e');
    return null;
  }
}

/// Puts the cache in a known state. Tests use it to stand in for a machine
/// shaped like the bug without needing one.
@visibleForTesting
void setCachedCpuTopology(CpuTopology? topology) => _cached = topology;
