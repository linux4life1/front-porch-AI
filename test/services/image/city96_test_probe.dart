// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:front_porch_ai/services/image/comfy_process_probe.dart';

Object city96LinkSkip() {
  if (!Platform.isWindows) return false;
  final probe = Directory.systemTemp.createTempSync('fpai-symlink-probe');
  try {
    Link(p.join(probe.path, 'l')).createSync(probe.path);
    return false;
  } on FileSystemException {
    return 'this runner cannot create symbolic links (needs developer mode)';
  } finally {
    probe.deleteSync(recursive: true);
  }
}

class FakeProbe implements ComfyProcessProbe {
  const FakeProbe({
    this.byPort = const {},
    this.me = 1000,
    this.owners = const {},
    this.permissions = const {},
    this.unknownOwners = const {},
    this.portsUnknown = false,
    this.permissionsUnknown = false,
    this.starts = const {},
    this.problems = const {},
    this.processOwners = const {},
    this.linkedAnywhere = false,
  });

  final Map<int, int> byPort;

  final int? me;

  final Map<String, int> owners;

  final Map<String, int> permissions;

  final Set<String> unknownOwners;

  final bool portsUnknown;

  final bool permissionsUnknown;

  final Map<int, DateTime> starts;

  final Map<String, String> problems;

  final Map<int, int> processOwners;

  final bool linkedAnywhere;

  @override
  Future<Set<int>?> listeningPids(int port) async => portsUnknown ? null : {if (byPort[port] != null) byPort[port]!};

  @override
  bool get tools => true;

  @override
  Future<int?> currentUid() async => me;

  @override
  Future<String?> currentPrincipal() async => me?.toString();

  @override
  Future<bool?> processIsMine(int pid) async {
    final owner = processOwners[pid];
    return owner == null || me == null ? null : owner == me;
  }

  @override
  Future<PathFacts?> pathFacts(String path, {required bool folder}) async {
    final owner = await fileOwner(path);
    final mode = await filePermissions(path);
    String? problem;
    for (final e in problems.entries) {
      if (path.endsWith(e.key)) problem = e.value;
    }
    return PathFacts(
      owner: owner?.toString(),
      ownerIsAdmin: owner == 0,
      isLink: linkedAnywhere || ComfyProcessProbe.linkedPath(path, folder: folder),
      othersCanWrite: mode == null ? null : mode & 0x12 != 0,
      problem: problem,
    );
  }

  @override
  Future<int?> fileOwner(String path) async {
    for (final unknown in unknownOwners) {
      if (path.endsWith(unknown)) return null;
    }
    for (final e in owners.entries) {
      if (path.endsWith(e.key)) return e.value;
    }
    return me;
  }

  @override
  Future<int?> filePermissions(String path) async {
    if (permissionsUnknown) return null;
    for (final e in permissions.entries) {
      if (path.endsWith(e.key)) return e.value;
    }
    return 493; // 0755
  }

  @override
  Future<DateTime?> processStart(int pid) async => starts[pid];
}
