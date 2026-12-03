// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/cpu_topology.dart';

const _header = '''# The following is the parsable format, which can be fed to other
# programs. Each different item in every column has an unique ID
# starting usually from zero.
# Core
''';

const _socketCoreHeader = '''# The following is the parsable format, which can be fed to other
# programs. Each different item in every column has an unique ID
# starting usually from zero.
# Socket,Core
''';

String _lscpu(Iterable<Object> lines) => '$_header${lines.join('\n')}\n';

String _lscpuSocketCore(Iterable<String> pairs) => '$_socketCoreHeader${pairs.join('\n')}\n';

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
      final apart = [...List.generate(6, (i) => i), ...List.generate(6, (i) => i)];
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

    test('two sockets whose core numbers restart are counted as both sockets', () {
      final pairs = <String>[
        for (final socket in ['0', '1'])
          for (final core in List.generate(8, (i) => '$i')) ...['$socket,$core', '$socket,$core'],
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
      expect(coresFromCimOutput('0\n'), isNull);
      expect(coresFromCimOutput('Measure-Object : no such property'), isNull);
    });
  });

  group('GetLogicalProcessorInformationEx', () {
    test('one record per physical core is counted', () {
      expect(countProcessorCoreRecords(_infoBuffer(List.generate(8, (_) => (_core, 24)))), 8);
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
      final bytes = _infoBuffer(const [(_core, 24), (_module, 16), (_module, 16), (_core, 24), (_cache, 40)]);
      expect(countProcessorCoreRecords(bytes), 2);
    });

    test('a truncated tail stops the walk on the cores counted', () {
      final bytes = _infoBuffer(const [(_core, 24), (_core, 24)]);
      final short = Uint8List(bytes.length - 20);
      short.setRange(0, short.length, bytes);
      expect(countProcessorCoreRecords(short), 1);
      final almost = Uint8List(bytes.length - 6);
      almost.setRange(0, almost.length, bytes);
      expect(countProcessorCoreRecords(almost), 2);
    });

    test('an empty buffer is zero cores, which the caller treats as no answer', () {
      expect(countProcessorCoreRecords(Uint8List(0)), 0);
    });

    test('a lying size does not run off the end of the buffer', () {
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
