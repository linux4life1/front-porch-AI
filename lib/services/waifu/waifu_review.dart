// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

/// A completed Board turn references the append-only local transcript.
class WaifuTaskTurn {
  const WaifuTaskTurn({required this.start, required this.end, required this.speaker, required this.review, this.patches = const []});
  final int start, end, speaker;
  final bool review;
  final List<WaifuPatch> patches;

  Map<String, Object> toJson() => {'start': start, 'end': end, 'speaker': speaker, 'review': review, 'patches': patches.map((p) => p.toJson()).toList()};

  static WaifuTaskTurn? restore(Object? raw, int messages, int members) {
    if (raw case {'start': final int start, 'end': final int end, 'speaker': final int speaker, 'review': final bool review}
        when start >= 0 && end > start && end <= messages && speaker >= 0 && speaker < members) {
      return WaifuTaskTurn(start: start, end: end, speaker: speaker, review: review, patches: WaifuPatch.restore((raw as Map)['patches']));
    }
    return null;
  }
}

/// Keep patches whole. An oversized or binary file can be listed without a text patch.
class WaifuPatch {
  const WaifuPatch(this.path, this.text, {required this.snapshot});
  final String path, text;
  final bool snapshot;

  Map<String, Object> toJson() => {'path': path, 'text': text, 'snapshot': snapshot};

  static List<WaifuPatch> restore(Object? raw) => [
    if (raw is List)
      for (final entry in raw)
        if (entry case {'path': final String path, 'text': final String text, 'snapshot': final bool snapshot}) WaifuPatch(path, text, snapshot: snapshot),
  ];

  static List<WaifuPatch> fromSnapshots(List<Object?> raw) => [
    for (final entry in raw)
      if (entry case final Map file when file['file'] is String && (file['file'] as String).isNotEmpty)
        WaifuPatch(file['file'] as String, file['patch'] is String ? file['patch'] as String : '', snapshot: true),
  ];
}

List<WaifuPatch> waifuBoundPatches(Iterable<WaifuPatch> patches) {
  var remaining = 512 * 1024;
  final out = <WaifuPatch>[];
  for (final patch in patches.take(100)) {
    if (patch.text.length <= remaining) {
      remaining -= patch.text.length;
      out.add(patch);
    } else {
      out.add(WaifuPatch(patch.path, '', snapshot: patch.snapshot));
    }
  }
  return out;
}
