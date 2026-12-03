import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

class KoboldBinaryVersion {
  static const String fileName = '.koboldcpp_version';

  static const String minimum = '1.112';

  static String? tooOldProblem(String? version) {
    final have = _numbers(version);
    if (have == null) return null;
    final need = _numbers(minimum)!;
    for (var i = 0; i < need.length; i++) {
      if (have[i] != need[i]) {
        return have[i] > need[i]
            ? null
            : 'This KoboldCpp ($version) is too old for the app. Update '
                  'KoboldCpp to $minimum or newer, then start it again.';
      }
    }
    return null;
  }

  static const String splitBatchFrom = '1.122';

  static bool splitsBatch(String? version) {
    final have = _numbers(version);
    if (have == null) return false;
    final need = _numbers(splitBatchFrom)!;
    for (var i = 0; i < need.length; i++) {
      if (have[i] != need[i]) return have[i] > need[i];
    }
    return true;
  }

  static List<int>? _numbers(String? version) {
    final found = RegExp(r'(\d+)\.(\d+)(?:\.(\d+))?').firstMatch(version ?? '');
    if (found == null) return null;
    return [for (var i = 1; i <= 3; i++) int.parse(found.group(i) ?? '0')];
  }

  static Future<({String? version, int? size})> read(String binDir) async {
    final file = File(p.join(binDir, fileName));
    try {
      if (!await file.exists()) return (version: null, size: null);
      final json = jsonDecode(await file.readAsString());
      return (version: json['version'] as String?, size: json['size'] as int?);
    } catch (_) {
      return (version: null, size: null);
    }
  }

  static Future<List<({String version, int size})>> _builds(String binDir) async {
    final file = File(p.join(binDir, fileName));
    try {
      if (!await file.exists()) return const [];
      final json = jsonDecode(await file.readAsString());
      final list = json['builds'] is List ? json['builds'] as List : [json];
      return [
        for (final b in list)
          if (b is Map && b['version'] is String && b['size'] is int)
            (version: b['version'] as String, size: b['size'] as int),
      ];
    } catch (e) {
      debugPrint('[Kobold] the engine version record could not be read: $e');
      return const [];
    }
  }

  static Future<String?> versionFor(String executablePath) async {
    final builds = await _builds(p.dirname(executablePath));
    if (builds.isEmpty) return null;
    final int length;
    try {
      final f = File(executablePath);
      if (!await f.exists()) return null;
      length = await f.length();
    } on FileSystemException catch (e) {
      debugPrint('[Kobold] the engine file could not be read: $e');
      return null;
    }
    for (final b in builds.reversed) {
      if (b.size == length) return b.version;
    }
    return null;
  }

  static Future<void> write(String binDir, {required String version, required int size}) async {
    final file = File(p.join(binDir, fileName));
    final builds = [
      for (final b in await _builds(binDir))
        if (b.size != size) {'version': b.version, 'size': b.size},
      {'version': version, 'size': size},
    ];
    try {
      await file.writeAsString(jsonEncode({'version': version, 'size': size, 'builds': builds}));
    } catch (e) {
      debugPrint('[Kobold] the engine version record was not written: $e');
    }
  }
}
