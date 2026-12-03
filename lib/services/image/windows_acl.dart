// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

const String kSidSystem = 'S-1-5-18';
const String kSidAdministrators = 'S-1-5-32-544';
const String kSidOwnerRights = 'S-1-3-4';
const String kSidTrustedInstaller = 'S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464';

const Set<String> kWindowsAdminSids = {kSidSystem, kSidAdministrators, kSidTrustedInstaller};

const int kAceAllowed = 0;
const int kAceDenied = 1;

const int kAceObjectInherit = 0x1;
const int kAceInheritOnly = 0x8;

const int kWindowsFolderWriteMask = 0x500D0046;
const int kWindowsFileWriteMask = 0x500D0006;

class WindowsAce {
  const WindowsAce({required this.type, required this.flags, required this.mask, required this.sid});

  final int type;
  final int flags;
  final int mask;
  final String sid;
}

int mapGenericFileMask(int mask) {
  const genericRead = 0x80000000;
  const genericWrite = 0x40000000;
  const genericExecute = 0x20000000;
  const genericAll = 0x10000000;
  const fileRead = 0x120089;
  const fileWrite = 0x120116;
  const fileExecute = 0x1200A0;
  const fileAll = 0x1F01FF;
  var out = mask & ~(genericRead | genericWrite | genericExecute | genericAll);
  if (mask & genericRead != 0) out |= fileRead;
  if (mask & genericWrite != 0) out |= fileWrite;
  if (mask & genericExecute != 0) out |= fileExecute;
  if (mask & genericAll != 0) out |= fileAll;
  return out;
}

bool windowsSidIsTrusted(String sid, String me) =>
    sid == me ||
    sid == kSidSystem ||
    sid == kSidAdministrators ||
    sid == kSidTrustedInstaller ||
    sid == kSidOwnerRights;

bool windowsOthersCanWrite(List<WindowsAce> aces, {required String me, required bool folder}) {
  final want = folder ? kWindowsFolderWriteMask : kWindowsFileWriteMask;
  for (final ace in aces) {
    if (ace.type != kAceAllowed) continue;
    if (windowsSidIsTrusted(ace.sid, me)) continue;
    final inheritOnly = ace.flags & kAceInheritOnly != 0;
    if (inheritOnly && !(folder && ace.flags & kAceObjectInherit != 0)) {
      continue;
    }
    if (mapGenericFileMask(ace.mask) & want != 0) return true;
  }
  return false;
}

enum WindowsOwnerVerdict { mine, administrator, someoneElse }

WindowsOwnerVerdict windowsOwnerVerdict(String owner, String me) {
  if (owner == me) return WindowsOwnerVerdict.mine;
  if (kWindowsAdminSids.contains(owner)) {
    return WindowsOwnerVerdict.administrator;
  }
  return WindowsOwnerVerdict.someoneElse;
}
