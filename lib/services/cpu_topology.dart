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

@immutable
class CpuTopology {
  const CpuTopology({required this.logical, this.physical, this.performance});

  final int logical;

  final int? physical;

  final int? performance;

  bool get measured => physical != null;

  int get cores => physical ?? (logical > 1 ? logical ~/ 2 : logical);

  int get fastCores => performance ?? cores;

  @override
  String toString() =>
      'CpuTopology(logical: $logical, physical: $physical, '
      'performance: $performance)';
}

CpuTopology? _cached;

CpuTopology cpuTopology() {
  final known = _cached;
  if (known != null) return known;
  final probed = probeCpuTopology();
  _cached = probed;
  if (!probed.measured) {
    debugPrint(
      '[cpu] core count unknown; assuming ${probed.cores} cores of '
      '${probed.logical} threads',
    );
  }
  return probed;
}

int cpuWorkerThreads() => workerThreadsFor(topology: cpuTopology());

int workerThreadsFor({required CpuTopology topology}) {
  final performance = topology.performance;
  if (performance != null && performance > 0) {
    final spare = performance - 2;
    final floor = performance < 4 ? performance : 4;
    return spare > floor ? spare : floor;
  }
  final cores = topology.cores;
  final free = topology.logical > cores ? 0 : 1;
  return (cores - free).clamp(1, topology.logical);
}

int ttsWorkerDefault() {
  final cores = cpuTopology().cores;
  final half = cores ~/ 2;
  return (half < 1 ? 1 : half).clamp(1, 8);
}

@visibleForTesting
CpuTopology probeCpuTopology() {
  final logical = Platform.numberOfProcessors;
  var physical = probePhysicalCores();
  if (physical != null && physical > logical) {
    debugPrint('[cpu] core probe said $physical cores of $logical threads');
    physical = null;
  }
  return CpuTopology(
    logical: logical,
    physical: physical,
    performance: Platform.isMacOS ? probeMacPerformanceCores() : null,
  );
}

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
      final listing = runLscpuSocketCore();
      return listing == null ? null : coresFromLscpu(listing);
    }
  } catch (e) {
    debugPrint('[cpu] physical core detection failed: $e');
  }
  return null;
}

@visibleForTesting
int? coresFromLscpu(String output) {
  final cores = <String>{};
  for (final line in output.split('\n')) {
    final trimmed = line.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
    final fields = trimmed.split(',').map((f) => f.trim()).toList();
    final core = fields.last;
    if (core.isEmpty) continue;
    final socket = fields.length > 1 ? fields.first : '0';
    cores.add('$socket:$core');
  }
  return cores.isEmpty ? null : cores.length;
}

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

@visibleForTesting
int countProcessorCoreRecords(Uint8List bytes) {
  const relationProcessorCore = 0;
  final view = ByteData.sublistView(bytes);
  var offset = 0;
  var cores = 0;
  while (offset + 8 <= bytes.length) {
    final relationship = view.getUint32(offset, Endian.little);
    final size = view.getUint32(offset + 4, Endian.little);
    if (size < 8) break;
    if (relationship == relationProcessorCore) cores++;
    offset += size;
  }
  return cores;
}

int? windowsPhysicalCores() {
  try {
    final kernel32 = DynamicLibrary.open('kernel32.dll');
    final getInformation = kernel32
        .lookupFunction<
          Int32 Function(Int32 relationship, Pointer<Void> buffer, Pointer<Uint32> length),
          int Function(int relationship, Pointer<Void> buffer, Pointer<Uint32> length)
        >('GetLogicalProcessorInformationEx');
    const relationAll = 0xFFFF;
    final length = calloc<Uint32>();
    try {
      length.value = 0;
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
      final package = packageFile.existsSync() ? packageFile.readAsStringSync().trim() : '0';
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

int? probeMacPerformanceCores() {
  try {
    var fast = 0;
    for (var level = 0; level < 4; level++) {
      final name = Process.runSync('sysctl', ['-n', 'hw.perflevel$level.name']);
      if (name.exitCode != 0) break;
      final count = Process.runSync('sysctl', ['-n', 'hw.perflevel$level.physicalcpu']);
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

@visibleForTesting
void setCachedCpuTopology(CpuTopology? topology) => _cached = topology;
