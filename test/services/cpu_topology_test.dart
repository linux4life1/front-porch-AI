// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

// Reading the real core count out of what an operating system offers.
//
// Linux: `lscpu -p=core` prints ONE column, the core number of each logical
// processor, so a core that runs two threads is listed twice. The first text
// below is the real output of util-linux 2.38.1 on an 18-core machine; the
// others are the same format for hyper-threaded machines, whose threads sit
// either apart (Intel numbers them 0..5, then 0..5 again) or side by side
// (AMD). An earlier reader asked for a second column this output does not
// have, so it never found a core and fell back to the logical count.
//
// The two-column form is where the second bug was: core numbers RESTART at 0
// on every socket, so counting distinct core numbers alone reports one
// socket's worth on a two-socket box — 8 cores on a machine with 16. The
// socket has to be part of a core's identity, which is why the probe now asks
// for `lscpu -p=socket,core` and reads `/sys` first.
//
// Windows: `wmic` is gone from Windows 11 24H2/25H2 (August 2026 preview
// update, no longer a Feature on Demand), so the core count comes from
// `GetLogicalProcessorInformationEx` — a kernel call, nothing on disk to
// remove — with the CIM query as the fallback. Both are exercised here on
// synthetic bytes, because the CI that catches a wrong walk is the one that
// does not have the machine that broke.

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/cpu_topology.dart';

const _header =
    '''# The following is the parsable format, which can be fed to other
# programs. Each different item in every column has an unique ID
# starting usually from zero.
# Core
''';

const _socketCoreHeader =
    '''# The following is the parsable format, which can be fed to other
# programs. Each different item in every column has an unique ID
# starting usually from zero.
# Socket,Core
''';

String _lscpu(Iterable<Object> lines) => '$_header${lines.join('\n')}\n';

String _lscpuSocketCore(Iterable<String> pairs) =>
    '$_socketCoreHeader${pairs.join('\n')}\n';

/// A `SYSTEM_LOGICAL_PROCESSOR_INFORMATION_EX` buffer: every record is its
/// `Relationship` then its own `Size`, both 32-bit little-endian, followed by
/// that record's body. A test may claim a size smaller than the header (that
/// is the lie worth testing), so each record gets room for its own 8 bytes
/// regardless: the lie lives in the size field, not in the buffer's length.
Uint8List _infoBuffer(List<(int, int)> records) {
  final total = records.fold<int>(0, (sum, r) => sum + (r.$2 < 8 ? 8 : r.$2));
  final bytes = Uint8List(total);
  final view = ByteData.sublistView(bytes);
  var offset = 0;
  for (final record in records) {
    view.setUint32(offset, record.$1, Endian.little);
    view.setUint32(offset + 4, record.$2, Endian.little);
    offset += record.$2;
  }
  return bytes;
}

const _core = 0; // RelationProcessorCore
const _cache = 1; // RelationCache
const _module = 8; // RelationProcessorModule, added in Windows 11

void main() {
  group('lscpu', () {
    test('every core of a machine with one thread each is counted', () {
      expect(coresFromLscpu(_lscpu(List.generate(18, (i) => i))), 18);
    });

    test('a core that runs two threads is counted once, whichever way its '
        'threads are numbered', () {
      final apart = [
        ...List.generate(6, (i) => i),
        ...List.generate(6, (i) => i),
      ];
      final together = [
        for (var i = 0; i < 6; i++) ...[i, i],
      ];
      expect(coresFromLscpu(_lscpu(apart)), 6);
      expect(coresFromLscpu(_lscpu(together)), 6);
    });

    test('text with no core in it says so, so the caller falls back', () {
      expect(coresFromLscpu(''), isNull);
      expect(coresFromLscpu(_header), isNull);
      expect(coresFromLscpu('\n\n'), isNull);
    });

    test('two sockets whose core numbers restart are counted as both sockets',
        () {
      // 2 x 8 cores, hyper-threaded: each socket numbers its cores 0..7, so
      // eight distinct core numbers hide sixteen cores.
      final pairs = <String>[
        for (final socket in ['0', '1'])
          for (final core in List.generate(8, (i) => '$i')) ...[
            '$socket,$core',
            '$socket,$core',
          ],
      ];
      expect(pairs.length, 32);
      expect(coresFromLscpu(_lscpuSocketCore(pairs)), 16);
    });

    test('a lone column is still read, so old fixtures and single-socket '
        'machines keep working', () {
      expect(coresFromLscpu(_lscpu(['0', '0', '1', '1'])), 2);
    });

    test('stray spaces and blank fields are forgiven', () {
      expect(coresFromLscpu(_lscpuSocketCore([' 0, 1 ', '0,1', '1, 1'])), 2);
      expect(coresFromLscpu(_lscpuSocketCore(['0,'])), isNull);
    });
  });

  group('CIM (the wmic replacement)', () {
    test('one CPU reports its cores', () {
      expect(coresFromCimOutput('8\n'), 8);
      expect(coresFromCimOutput('\r\n8\r\n'), 8);
    });

    test('two CPUs are summed, not first-of', () {
      expect(coresFromCimOutput('8\n8\n'), 16);
      expect(coresFromCimOutput('16\n8\n'), 24);
    });

    test('no answer is no answer', () {
      expect(coresFromCimOutput(null), isNull);
      expect(coresFromCimOutput(''), isNull);
      expect(coresFromCimOutput('\n'), isNull);
      // A zero sum is not a machine; treat it as no answer and fall through.
      expect(coresFromCimOutput('0\n'), isNull);
      expect(coresFromCimOutput('Measure-Object : no such property'), isNull);
    });
  });

  group('GetLogicalProcessorInformationEx', () {
    test('one record per physical core is counted', () {
      expect(
        countProcessorCoreRecords(
          _infoBuffer(List.generate(8, (_) => (_core, 24))),
        ),
        8,
      );
    });

    test('other relationship kinds are stepped over by their own length', () {
      final bytes = _infoBuffer(const [
        (_core, 24),
        (_cache, 40),
        (_core, 24),
        (_cache, 40),
        (_cache, 40),
        (_core, 24),
      ]);
      expect(countProcessorCoreRecords(bytes), 3);
    });

    test('a record type this SDK does not know does not derail the walk', () {
      // Windows 11 added RelationProcessorModule; honouring each record's own
      // size is what keeps a future OS from being read as garbage.
      final bytes = _infoBuffer(const [
        (_core, 24),
        (_module, 16),
        (_module, 16),
        (_core, 24),
        (_cache, 40),
      ]);
      expect(countProcessorCoreRecords(bytes), 2);
    });

    test('a truncated tail stops the walk on the cores counted', () {
      final bytes = _infoBuffer(const [(_core, 24), (_core, 24)]);
      // Cut into the second record's 8-byte header: the walk cannot read its
      // size, so it stops on the one core it fully saw.
      final short = Uint8List(bytes.length - 20);
      short.setRange(0, short.length, bytes);
      expect(countProcessorCoreRecords(short), 1);
      // A cut that leaves the header whole still counts that record.
      final almost = Uint8List(bytes.length - 6);
      almost.setRange(0, almost.length, bytes);
      expect(countProcessorCoreRecords(almost), 2);
    });

    test('an empty buffer is zero cores, which the caller treats as no answer',
        () {
      expect(countProcessorCoreRecords(Uint8List(0)), 0);
    });

    test('a lying size does not run off the end of the buffer', () {
      // size smaller than the header: stop rather than advance backwards.
      final bytes = _infoBuffer(const [(_core, 24), (_core, 4)]);
      expect(countProcessorCoreRecords(bytes), 1);
    });
  });

  group('local speech workers', () {
    test('the default comes from cores, and stays inside the slider', () {
      void seed(CpuTopology t) => setCachedCpuTopology(t);
      addTearDown(() => setCachedCpuTopology(null));

      seed(const CpuTopology(logical: 16, physical: 8));
      expect(ttsWorkerDefault(), 4);

      // A box whose cores are unknown is assumed hyper-threaded: half the
      // threads, not every thread.
      seed(const CpuTopology(logical: 16));
      expect(ttsWorkerDefault(), 4);

      seed(const CpuTopology(logical: 64, physical: 32));
      expect(ttsWorkerDefault(), 8); // the slider's ceiling

      seed(const CpuTopology(logical: 4, physical: 2));
      expect(ttsWorkerDefault(), 1);

      seed(const CpuTopology(logical: 1, physical: 1));
      expect(ttsWorkerDefault(), 1);
    });
  });

}
