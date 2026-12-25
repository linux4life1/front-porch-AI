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

enum WaifuAskDecision { allowOnce, allowAlways, deny }

/// Outcome of the safety classifier for one OpenCode permission request.
enum WaifuPermissionVerdict {
  /// No side effects the user needs to approve; answer without a dialog.
  allow,

  /// Can change or damage something; ask the user.
  ask,

  /// Refused outright (e.g. leaving the project folder while jailed).
  deny,
}

/// Permission names that never change the project or the machine.
const kWaifuQuietPermissions = {'read', 'glob', 'grep', 'list', 'todowrite', 'skill'};

/// Classifies an OpenCode permission request so prompts appear only for real
/// safety concerns: reads and harmless commands pass silently, writes and
/// unknown commands ask, and leaving a jailed folder is refused.
WaifuPermissionVerdict classifyWaifuPermission({
  required String permission,
  required List<String> patterns,
  required bool folderJail,
}) {
  final name = permission.trim().toLowerCase();
  if (kWaifuQuietPermissions.contains(name)) {
    if (folderJail && patterns.any(_looksOutsideFolder)) return WaifuPermissionVerdict.ask;
    return WaifuPermissionVerdict.allow;
  }
  switch (name) {
    case 'edit':
    case 'write':
    case 'patch':
    case 'multiedit':
      return WaifuPermissionVerdict.ask;
    case 'bash':
      if (patterns.isEmpty) return WaifuPermissionVerdict.ask;
      return patterns.every(isSafeWaifuCommand) ? WaifuPermissionVerdict.allow : WaifuPermissionVerdict.ask;
    case 'external_directory':
      return folderJail ? WaifuPermissionVerdict.deny : WaifuPermissionVerdict.ask;
    default:
      return WaifuPermissionVerdict.ask;
  }
}

bool _looksOutsideFolder(String pattern) {
  final t = pattern.trim();
  return t == '..' || t.startsWith('../') || t.startsWith(r'..\');
}

const _safeBashVerbs = {
  'ls',
  'cat',
  'head',
  'tail',
  'grep',
  'rg',
  'egrep',
  'fgrep',
  'pwd',
  'wc',
  'echo',
  'which',
  'basename',
  'dirname',
  'stat',
  'file',
  'du',
  'df',
  'sort',
  'uniq',
  'cut',
  'tr',
  'diff',
  'true',
  'false',
  'test',
  'expr',
  'date',
  'uname',
  'whoami',
  'id',
  'printenv',
};

const _safeGitReads = {'status', 'diff', 'log', 'show', 'rev-parse', 'ls-files', 'blame', 'describe', 'grep', 'shortlog'};
const _safeBranchFlags = {'-a', '-r', '-v', '-vv', '--list', '--show-current', '--all', '--remotes'};

/// True when [command] can run without asking: only read-only verbs, and no
/// shell feature (chains, redirection, substitution) that could hide a write.
bool isSafeWaifuCommand(String command) {
  final cmd = command.trim();
  if (cmd.isEmpty) return false;
  if (cmd.contains('`') || cmd.contains(r'$(') || cmd.contains(r'${') || cmd.contains('(') || cmd.contains(')')) {
    return false;
  }
  if (_hasFileRedirection(cmd)) return false;
  final segments = cmd.split(RegExp(r'&&|\|\||[;|\n]'));
  var sawOne = false;
  for (final raw in segments) {
    final seg = raw.trim();
    if (seg.isEmpty) continue;
    sawOne = true;
    if (!_safeBashSegment(seg)) return false;
  }
  return sawOne;
}

bool _hasFileRedirection(String cmd) {
  final cleaned = cmd
      .replaceAll(RegExp(r'\d*>&\d+'), ' ')
      .replaceAll(RegExp(r'\d*>\s*/dev/null'), ' ')
      .replaceAll(RegExp(r'<\s*/dev/null'), ' ');
  return cleaned.contains('>') || cleaned.contains('<');
}

bool _safeBashSegment(String seg) {
  final tokens = seg.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
  if (tokens.isEmpty) return false;
  final first = tokens[0];
  if (first.contains('=')) return false; // env assignment can change behaviour
  final args = tokens.sublist(1);
  if (first == 'dart' || first == 'flutter') return _safeDart(args);
  if (first == 'git') return _safeGit(args);
  if (first == 'sed') {
    if (args.isEmpty || !args.first.startsWith('-n')) return false;
    return !args.any((a) => a == '-i' || a.startsWith('-i') || a.startsWith('--in-place'));
  }
  if (first == 'find') {
    const writes = {'-delete', '-exec', '-execdir', '-ok', '-okdir', '-fprint', '-fprintf', '-fls'};
    return !args.any(writes.contains);
  }
  if (first == 'tail') {
    return !args.any((a) => a == '-f' || a == '-F' || a.startsWith('--follow') || a.startsWith('-f'));
  }
  if (first == 'sort') {
    return !args.any((a) => a == '-o' || a.startsWith('--output'));
  }
  if (first == 'uniq') {
    final positional = args.where((a) => !a.startsWith('-')).length;
    return positional <= 1; // a second path is an output file
  }
  return _safeBashVerbs.contains(first);
}

bool _safeDart(List<String> args) {
  if (args.isEmpty) return false;
  final sub = args[0];
  if (sub == '--version') return args.length == 1;
  if (sub != 'test' && sub != 'analyze') return false;
  return !args.any((a) => a == '--update-goldens');
}

bool _safeGit(List<String> args) {
  if (args.isEmpty) return false;
  if (args.length == 1 && args[0] == '--version') return true;
  final sub = args[0];
  if (sub.startsWith('-')) return false;
  if (_safeGitReads.contains(sub)) return true;
  if (sub == 'branch') return args.sublist(1).every(_safeBranchFlags.contains);
  if (sub == 'stash') return args.length >= 2 && (args[1] == 'list' || args[1] == 'show');
  return false;
}

class WaifuAskRequest {
  const WaifuAskRequest({required this.toolName, required this.summary, this.why = '', this.doomLoop = false});

  final String toolName;
  final String summary;
  final String why;
  final bool doomLoop;
}

typedef WaifuAskFn = Future<WaifuAskDecision> Function(WaifuAskRequest request);

String waifuAskHeadline(String name, WaifuAskRequest request) {
  final tool = request.toolName.trim();
  if (request.doomLoop) return '$name keeps reaching for $tool';
  return switch (tool.toLowerCase()) {
    'bash' => '$name wants to run a command',
    'edit' || 'write' || 'patch' || 'multiedit' => '$name wants to change files',
    'read' => '$name wants to read a file',
    'external_directory' => '$name wants to work outside the project folder',
    'webfetch' || 'websearch' => '$name wants to look something up online',
    'task' => '$name wants to hand off a side task',
    _ => '$name wants to use $tool',
  };
}
