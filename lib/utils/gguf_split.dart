// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:path/path.dart' as p;

class GgufSplit {
  GgufSplit._();

  static final RegExp _part = RegExp(r'-(\d{5})-of-(\d{5})\.gguf$', caseSensitive: false);

  static bool isLaterPart(String path) {
    final m = _part.firstMatch(p.basename(path));
    return m != null && int.parse(m.group(1)!) > 1;
  }

  static bool isProjector(String path) => p.basename(path).toLowerCase().contains('mmproj');

  static bool isListedModel(String path) => !isLaterPart(path) && !isProjector(path);

  static int totalBytes(String firstPart, {int? plainSize}) {
    final m = _part.firstMatch(p.basename(firstPart));
    if (m == null) return plainSize ?? File(firstPart).lengthSync();
    final count = int.parse(m.group(2)!);
    final stem = firstPart.substring(0, firstPart.length - m.group(0)!.length);
    var total = 0;
    for (var i = 1; i <= count; i++) {
      final n = '$i'.padLeft(5, '0');
      final part = File('$stem-$n-of-${m.group(2)}.gguf');
      if (part.existsSync()) total += part.lengthSync();
    }
    return total;
  }
}
