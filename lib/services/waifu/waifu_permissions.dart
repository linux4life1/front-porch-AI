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

enum WaifuAskDecision { allowOnce, remember, deny }

enum WaifuPermissionVerdict { allow, ask, deny }

const kWaifuQuietPermissions = {'read', 'glob', 'grep', 'list', 'todowrite', 'skill'};

WaifuPermissionVerdict classifyWaifuPermission({required String permission, required List<String> patterns, required bool folderJail}) {
  if (permission == 'external_directory' && folderJail) return WaifuPermissionVerdict.deny;
  if (kWaifuQuietPermissions.contains(permission)) {
    if (folderJail && patterns.any((s) => !_relative(s))) return WaifuPermissionVerdict.ask;
    return WaifuPermissionVerdict.allow;
  }
  if (permission == 'bash' && patterns.isNotEmpty && patterns.every(isSafeWaifuCommand)) {
    return WaifuPermissionVerdict.allow;
  }
  return WaifuPermissionVerdict.ask;
}

bool _relative(String value) =>
    value.isNotEmpty && !value.startsWith('/') && !value.contains('\\') && !value.contains(':') && !value.split('/').contains('..');

// A small grammar, not a general shell parser. Reject unfamiliar syntax before
// inspecting individual commands. Never infer safety from a command prefix.
List<String>? _segments(String command) {
  if (command.contains(RegExp(r'[\x00-\x08\x0a-\x1f\x7f]'))) return null;
  final pieces = command.split(RegExp(r'&&|\|\||[;|]'));
  final result = <String>[];
  for (final piece in pieces) {
    final text = piece.trim();
    if (text.isEmpty) return null;
    // Accept one plain quoted search term as an argument, without
    // interpreting escapes, expansion or fragments joined to options.
    final search = RegExp(r'''^(rg|grep)( [a-zA-Z-]+)* (["'])([\w.][\w. +,-]*)\3( |$)''');
    final literal = text
        .replaceFirstMapped(search, (match) => match[0]!.replaceFirst('${match[3]}${match[4]}${match[3]}', 'term'))
        .replaceFirstMapped(RegExp(r'''^(find [\w.][\w./-]*(?: -type [fd])? -name )(["'])[\w.*-]+\2$'''), (match) => '${match[1]}name');
    final segment = literal.replaceAll(RegExp(r'[ \t]+(?:2>&1|2>/dev/null)$'), '').replaceAll(RegExp(r'[ \t]+'), ' ');
    if (!RegExp(r'^[a-zA-Z0-9_., =/*+-]+$').hasMatch(segment)) return null;
    if (segment.split(' ').any((s) => !_relative(s) || s.contains('=/'))) return null;
    result.add(segment);
  }
  return result;
}

bool isSafeWaifuCommand(String command) => _segments(command)?.every(_inspection) ?? false;

bool _inspection(String segment) {
  final tokens = segment.split(' ');
  final args = tokens.skip(1);
  switch (tokens.first) {
    case 'pwd':
    case 'true':
    case 'false':
      return args.isEmpty;
    case 'ls':
    case 'cat':
    case 'head':
    case 'tail':
    case 'wc':
    case 'grep':
    case 'rg':
    case 'echo':
    case 'du':
    case 'stat':
      // In particular exclude rg --pre, tail -f and option-bearing globs.
      final flags = switch (tokens.first) {
        'ls' => r'^-[alFRthdrS1]+$',
        'grep' || 'rg' => r'^-[rinwlvFHEsoI]+$',
        'head' || 'tail' => r'^-(n|\d+)$',
        'wc' => r'^-[lcwm]+$',
        'du' => r'^-[ahs]+$',
        'cat' => r'^-[nb]+$',
        _ => r'^$',
      };
      return args.every((a) {
        if (tokens.first == 'rg' && const {'--files', '--line-number', '--hidden', '--no-heading'}.contains(a)) return true;
        return a.startsWith('-') ? RegExp(flags).hasMatch(a) : !a.startsWith('*');
      });
    case 'find':
      return RegExp(r'^find [\w.][\w./-]*( -type [fd])?( -name [\w.]+)?$').hasMatch(segment);
    case 'sed':
      return RegExp(r'^sed -n \d+(,\d+)?p [\w.][\w./-]*$').hasMatch(segment);
    case 'git':
      if (tokens.length < 2) return false;
      final options = switch (tokens[1]) {
        'status' => {'--short', '--branch', '--porcelain', '-s', '-sb'},
        'diff' => {'--stat', '--cached', '--staged', '--name-only', '--name-status', '--check', '--no-color', '--'},
        'log' || 'show' => {'--oneline', '--stat', '--name-only', '--no-color'},
        'branch' => {'--list', '--show-current', '-a', '-r', '-v', '-vv'},
        'rev-parse' => {'HEAD', '--show-toplevel', '--abbrev-ref'},
        'ls-files' => {'--cached', '--modified', '--others', '--exclude-standard'},
        _ => null,
      };
      if (options == null) return false;
      return tokens
          .skip(2)
          .every(
            (a) =>
                options.contains(a) ||
                (tokens[1] == 'log' && RegExp(r'^-\d+$').hasMatch(a)) ||
                (const {'diff', 'show', 'ls-files'}.contains(tokens[1]) && RegExp(r'^[\w.][\w./-]*$').hasMatch(a)),
          );
    default:
      return false;
  }
}

// Only these operations may outlive the workspace. Arguments outside the
// grammar (including update-goldens, custom scripts and output paths) ask.
String? _job(String segment) {
  if (RegExp(r'^(dart|flutter) test( (test/[\w./-]+\.dart|--reporter (compact|expanded)))?$').hasMatch(segment)) {
    return segment.split(' ').take(2).join(' ');
  }
  if (RegExp(r'^pytest( (tests/)?test_\w+\.py)?$').hasMatch(segment)) return segment;
  if (RegExp(
    r'^(flutter build (linux|macos|windows|web|apk)|dart analyze|flutter analyze|npm test|npm run build|cargo test|cargo build|cargo check|go test \./\.\.\.)$',
  ).hasMatch(segment)) {
    return segment;
  }
  return null;
}

typedef WaifuGrant = ({String label, bool project});

WaifuGrant? waifuGrantFor(String permission, List<String> patterns) {
  if (patterns.isEmpty) return null;
  if (permission == 'edit' && patterns.length == 1) {
    final file = patterns.single;
    if (_relative(file) && RegExp(r'^[\w.][\w./ -]*$').hasMatch(file) && file != '.' && !file.endsWith('/')) {
      return (label: 'Edit $file', project: false);
    }
  }
  if (permission != 'bash') return null;
  String? job;
  for (final pattern in patterns) {
    final segments = _segments(pattern);
    if (segments == null) return null;
    for (final segment in segments) {
      if (_inspection(segment)) continue;
      final next = _job(segment);
      if (next == null || (job != null && job != next)) return null;
      job = next;
    }
  }
  return job == null ? null : (label: job, project: true);
}

class WaifuApprovals {
  final _allowed = <WaifuGrant>{};
  final _recent = <String>[];
  Iterable<WaifuGrant> get allowed => _allowed.toList();
  Iterable<String> get recent => _recent.reversed;
  bool has(WaifuGrant grant) => _allowed.contains(grant);
  void remember(WaifuGrant grant) => _allowed.add(grant);
  void revoke(WaifuGrant grant) => _allowed.remove(grant);
  void endSession() {
    _allowed.removeWhere((grant) => !grant.project);
    _recent.clear();
  }

  void record(String entry) {
    if (_recent.length >= 30) _recent.removeAt(0);
    _recent.add(entry);
  }

  List<String> save() => [
    for (final g in _allowed)
      if (g.project) g.label,
  ];
  void restore(Object? raw) {
    if (raw is! List) return;
    for (final label in raw.whereType<String>()) {
      if (_job(label) == label) remember((label: label, project: true));
    }
  }
}

class WaifuAskRequest {
  const WaifuAskRequest({required this.toolName, required this.summary, this.grant, this.why = '', this.doomLoop = false});

  final String toolName;
  final String summary;
  final String why;
  final WaifuGrant? grant;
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
