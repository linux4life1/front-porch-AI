// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

String vendorFromPciId(String id) {
  final hex = id.trim().toLowerCase().replaceFirst('0x', '');
  return switch (hex) {
    '1002' => 'AMD',
    '10de' => 'Nvidia',
    '8086' => 'Intel',
    _ => 'Unknown',
  };
}

const _vendorRank = {'Nvidia': 3, 'AMD': 2, 'Intel': 1};

int gpuVendorRank(String vendor) => _vendorRank[vendor] ?? 0;

final _lspciClass = RegExp(
  r'(VGA compatible controller|3D controller|Display controller)'
  r'(?: \[[0-9a-f]{4}\])?:\s*',
);

({String name, String vendor})? lspciGpu(String output) {
  ({String name, String vendor, bool threeD})? best;
  for (final line in output.split('\n')) {
    final m = _lspciClass.firstMatch(line);
    if (m == null) continue;
    final card = _lspciCard(line.substring(m.end));
    final threeD = m.group(1) == '3D controller';
    if (best == null ||
        gpuVendorRank(card.vendor) > gpuVendorRank(best.vendor) ||
        (gpuVendorRank(card.vendor) == gpuVendorRank(best.vendor) && threeD && !best.threeD)) {
      best = (name: card.name, vendor: card.vendor, threeD: threeD);
    }
  }
  return best == null ? null : (name: best.name, vendor: best.vendor);
}

({String name, String vendor}) _lspciCard(String text) {
  final ids = RegExp(r'\[([0-9a-f]{4}):[0-9a-f]{4}\]').firstMatch(text);
  var rest = text
      .replaceAll(RegExp(r'\s*\(rev [0-9a-f]+\)\s*$'), '')
      .replaceAll(RegExp(r'\s*\[[0-9a-f]{4}:[0-9a-f]{4}\]'), '')
      .trim();
  final lower = rest.toLowerCase();
  var vendor = ids == null ? 'Unknown' : vendorFromPciId(ids.group(1)!);
  if (vendor == 'Unknown') {
    vendor = lower.contains('nvidia')
        ? 'Nvidia'
        : lower.contains('advanced micro devices') || lower.contains('amd/ati') || lower.startsWith('ati ')
        ? 'AMD'
        : lower.contains('intel')
        ? 'Intel'
        : 'Unknown';
  }
  rest = rest
      .replaceFirst(
        RegExp(
          r'^(NVIDIA Corporation|Advanced Micro Devices, Inc\. \[AMD/ATI\]|'
          r'Advanced Micro Devices, Inc\. \[AMD\]|Advanced Micro Devices, '
          r'Inc\.|Intel Corporation|ATI Technologies Inc)\s*',
        ),
        '',
      )
      .trim();
  final brackets = RegExp(r'\[([^\]]+)\]').allMatches(rest).toList();
  final model = brackets.isEmpty ? rest : brackets.last.group(1)!.trim();
  final short = switch (vendor) {
    'Nvidia' => 'NVIDIA',
    'Unknown' => '',
    _ => vendor,
  };
  final name = short.isEmpty || model.toLowerCase().startsWith(short.toLowerCase()) ? model : '$short $model';
  return (name: name.isEmpty ? text.trim() : name, vendor: vendor);
}

String? amdgpuIdsName(String ids, {required String device, String? revision}) {
  String norm(String s) => s.trim().toLowerCase().replaceFirst('0x', '');
  final dev = norm(device);
  final rev = revision == null ? null : norm(revision);
  String? anyRevision;
  for (final line in ids.split('\n')) {
    if (line.startsWith('#')) continue;
    final parts = line.split(',');
    if (parts.length < 3 || norm(parts[0]) != dev) continue;
    final name = parts.sublist(2).join(',').trim();
    if (name.isEmpty) continue;
    if (rev != null && int.tryParse(norm(parts[1]), radix: 16) == int.tryParse(rev, radix: 16)) {
      return name;
    }
    anyRevision ??= name;
  }
  return anyRevision;
}

int? kfdGfxTargetVersion(String properties) {
  final m = RegExp(r'^gfx_target_version\s+(\d+)\s*$', multiLine: true).firstMatch(properties);
  final v = int.tryParse(m?.group(1) ?? '');
  return v == null || v <= 0 ? null : v;
}

String? gfxFromKfdTargetVersion(int version) {
  if (version <= 0) return null;
  final major = (version ~/ 10000) % 100;
  final minor = (version ~/ 100) % 100;
  final step = version % 100;
  if (major == 0 || minor > 15 || step > 15) return null;
  return 'gfx$major${minor.toRadixString(16)}${step.toRadixString(16)}';
}
