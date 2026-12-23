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
// Plain-text and HTML chat exports. Existing JSONL / fpchat lanes stay
// unchanged. HTML escapes every user-controlled string.

import 'dart:io';

import 'package:front_porch_ai/app_version.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/generation_metadata.dart';

class ChatReadableExportInput {
  const ChatReadableExportInput({
    required this.messages,
    required this.characterName,
    required this.userName,
    required this.exportedAt,
    this.sessionStartedAt,
    this.characterVersion,
    this.characterId,
    this.systemPrompt,
    this.groupPrompt = false,
    this.liveGeneration,
    this.platformLabel,
    this.frontendVersion,
  });

  final List<ChatMessage> messages;
  final String characterName;
  final String userName;
  final DateTime exportedAt;
  final DateTime? sessionStartedAt;
  final String? characterVersion;
  final String? characterId;
  final String? systemPrompt;
  final bool groupPrompt;
  final Map<String, dynamic>? liveGeneration;
  final String? platformLabel;
  final String? frontendVersion;
}

String htmlEscape(String input) {
  return input
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&#39;');
}

String _pad2(int n) => n.toString().padLeft(2, '0');

String formatFriendlyLocal(DateTime dt) {
  final local = dt.toLocal();
  return '${local.year}-${_pad2(local.month)}-${_pad2(local.day)} ${_pad2(local.hour)}:${_pad2(local.minute)}';
}

String defaultPlatformLabel() {
  if (Platform.isWindows) return 'Desktop/Windows';
  if (Platform.isMacOS) return 'Desktop/macOS';
  if (Platform.isLinux) return 'Desktop/Linux';
  return 'Desktop';
}

String _formatContext(num value) {
  final digits = value.toInt().toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write(',');
    buf.write(digits[i]);
  }
  return buf.toString();
}

String _metaString(Map<String, dynamic> meta, String key) {
  final value = meta[key];
  return value is String ? value.trim() : '';
}

String _modelLabel(Map<String, dynamic> meta) {
  final name = _metaString(meta, 'model_name');
  final filename = _metaString(meta, 'model_filename');
  if (name.isNotEmpty && filename.isNotEmpty && name != filename) {
    return '$name ($filename)';
  }
  if (filename.isNotEmpty) return filename;
  if (name.isNotEmpty) return name;
  return 'unknown model';
}

List<String> _configLines(ChatReadableExportInput input) {
  final lines = <String>[];
  lines.add(
    'Date & Time exported: ${input.exportedAt.toUtc().toIso8601String()}, ${formatFriendlyLocal(input.exportedAt)}',
  );
  if (input.sessionStartedAt != null) {
    lines.add(
      'Session Date: ${input.sessionStartedAt!.toUtc().toIso8601String()}, ${formatFriendlyLocal(input.sessionStartedAt!)}',
    );
  }
  final version = (input.frontendVersion ?? appVersion).trim();
  final platform = (input.platformLabel ?? defaultPlatformLabel()).trim();
  lines.add('Frontend: Front Porch AI $version ($platform)');

  final recorded = _recordedPrimary(input);
  final live = input.liveGeneration;
  final primary = recorded ?? (live != null && live.isNotEmpty ? live : null);
  if (primary != null) {
    if (recorded == null) {
      lines.add('Current configuration at export (not recorded for this chat)');
    }
    lines.add('--- Primary ---');
    _appendGenerationLines(lines, primary);
  }

  final switches = modelSwitchNotes(input.messages);
  for (final note in switches) {
    lines.add(note);
  }

  final settings = primary;
  if (settings != null &&
      (settings['swa'] != null ||
          settings['kv_cache'] != null ||
          settings['sampling'] != null ||
          settings['preset'] != null)) {
    lines.add('--- Settings ---');
    if (settings['swa'] is bool) {
      lines.add('SWA: ${settings['swa'] == true ? 'On' : 'Off'}');
    }
    if (settings['kv_cache'] is String) {
      lines.add('KV Cache: ${settings['kv_cache']}');
    }
    if (settings['preset'] is String &&
        (settings['preset'] as String).trim().isNotEmpty) {
      lines.add('Preset: ${settings['preset']}');
    }
    final sampling = settings['sampling'];
    if (sampling is Map) {
      final parts = <String>[];
      sampling.forEach((k, v) {
        if (v != null) parts.add('$k=$v');
      });
      if (parts.isNotEmpty) lines.add('Sampling: ${parts.join(', ')}');
    }
  }

  final cardBits = <String>[input.characterName];
  if ((input.characterVersion ?? '').trim().isNotEmpty) {
    cardBits.add(input.characterVersion!.trim());
  }
  if ((input.characterId ?? '').trim().isNotEmpty) {
    cardBits.add(input.characterId!.trim());
  }
  lines.add('Character Card: ${cardBits.join(' · ')}');
  return lines;
}

void _appendGenerationLines(List<String> lines, Map<String, dynamic> meta) {
  if (meta['backend'] is String) {
    final version = meta['backend_version'];
    lines.add(
      version is String && version.trim().isNotEmpty
          ? 'Backend: ${meta['backend']} $version'
          : 'Backend: ${meta['backend']}',
    );
  }
  if (meta['model_name'] != null || meta['model_filename'] != null) {
    lines.add('Model: ${_modelLabel(meta)}');
  }
  if (meta['quantization'] is String) {
    lines.add('Quantization: ${meta['quantization']}');
  }
  if (meta['sha256'] is String) {
    lines.add('SHA256: ${meta['sha256']}');
  } else if (meta['header_fingerprint'] is String) {
    lines.add('Header Fingerprint: ${meta['header_fingerprint']}');
  }
  if (meta['context_size'] is num) {
    lines.add('Context: ${_formatContext(meta['context_size'] as num)}');
  }
}

Map<String, dynamic>? _recordedPrimary(ChatReadableExportInput input) {
  for (final m in input.messages) {
    if (m.isUser) continue;
    final active = generationMetaOf(m);
    if (active != null && active.isNotEmpty) return active;
  }
  return null;
}

List<String> modelSwitchNotes(List<ChatMessage> messages) {
  final notes = <String>[];
  String? lastKey;
  Map<String, dynamic>? lastMeta;
  for (var i = 0; i < messages.length; i++) {
    final m = messages[i];
    if (m.isUser || m.isStatusBanner) continue;
    final meta = generationMetaOf(m);
    final key = generationIdentityKey(meta);
    if (key == null) continue;
    if (lastKey != null && key != lastKey && lastMeta != null && meta != null) {
      notes.add('Switched to ${_switchSummary(meta)} at message ${i + 1}');
    }
    lastKey = key;
    lastMeta = meta;
  }
  return notes;
}

String _switchSummary(Map<String, dynamic> meta) {
  final bits = <String>[_modelLabel(meta)];
  if (meta['quantization'] is String) bits.add(meta['quantization'] as String);
  if (meta['sha256'] is String) {
    bits.add('SHA256 ${meta['sha256']}');
  } else if (meta['header_fingerprint'] is String) {
    bits.add('Header Fingerprint ${meta['header_fingerprint']}');
  }
  if (meta['context_size'] is num) {
    bits.add('Context ${_formatContext(meta['context_size'] as num)}');
  }
  return bits.join(', ');
}

String _visibleText(ChatMessage m) {
  final text = m.displayText.trim();
  return text.isEmpty ? m.text.trim() : text;
}

String encodeChatPlainText(ChatReadableExportInput input) {
  final buf = StringBuffer();
  buf.writeln('=== Configuration Info ===');
  for (final line in _configLines(input)) {
    buf.writeln(line);
  }
  final prompt = (input.systemPrompt ?? '').trim();
  if (prompt.isNotEmpty) {
    buf.writeln(input.groupPrompt ? 'Group Prompt:' : 'System Prompt:');
    buf.writeln(prompt);
  }
  buf.writeln('===================');
  buf.writeln();

  String? lastKey;
  for (var i = 0; i < input.messages.length; i++) {
    final m = input.messages[i];
    if (m.isStatusBanner) continue;
    final meta = generationMetaOf(m);
    final key = generationIdentityKey(meta);
    if (!m.isUser &&
        key != null &&
        lastKey != null &&
        key != lastKey &&
        meta != null) {
      buf.writeln('[Switched to ${_switchSummary(meta)} at message ${i + 1}]');
    }
    if (!m.isUser && key != null) lastKey = key;
    final speaker = m.isUser
        ? input.userName
        : (m.sender.trim().isEmpty ? input.characterName : m.sender);
    buf.writeln('$speaker: ${_visibleText(m)}');
    if (!m.isUser && meta != null) {
      buf.writeln('  (${_modelLabel(meta)})');
    }
    buf.writeln();
  }
  return buf.toString();
}

String encodeChatHtml(ChatReadableExportInput input) {
  final title = htmlEscape('${input.characterName} chat');
  final config = _configLines(input);
  final prompt = (input.systemPrompt ?? '').trim();
  final promptLabel = input.groupPrompt ? 'Group Prompt' : 'System Prompt';

  final buf = StringBuffer();
  buf.writeln('<!DOCTYPE html>');
  buf.writeln('<html lang="en"><head><meta charset="utf-8">');
  buf.writeln(
    '<meta name="viewport" content="width=device-width, initial-scale=1">',
  );
  buf.writeln('<title>$title</title>');
  buf.writeln('<style>');
  buf.writeln(_htmlCss);
  buf.writeln('</style></head><body>');
  buf.writeln('<h1>$title</h1>');
  buf.writeln(
    '<details class="config"><summary>Configuration Info</summary><dl>',
  );
  for (final line in config) {
    if (line.startsWith('--- ') && line.endsWith(' ---')) {
      buf.writeln('<dt class="section">${htmlEscape(line)}</dt>');
    } else {
      final split = line.indexOf(': ');
      if (split > 0) {
        buf.writeln(
          '<dt>${htmlEscape(line.substring(0, split))}</dt><dd>${htmlEscape(line.substring(split + 2))}</dd>',
        );
      } else {
        buf.writeln('<dd>${htmlEscape(line)}</dd>');
      }
    }
  }
  buf.writeln('</dl>');
  if (prompt.isNotEmpty) {
    buf.writeln(
      '<details class="prompt"><summary>${htmlEscape(promptLabel)}</summary><pre>${htmlEscape(prompt)}</pre></details>',
    );
  }
  buf.writeln('</details>');

  String? lastKey;
  for (var i = 0; i < input.messages.length; i++) {
    final m = input.messages[i];
    if (m.isStatusBanner) continue;
    final meta = generationMetaOf(m);
    final key = generationIdentityKey(meta);
    if (!m.isUser &&
        key != null &&
        lastKey != null &&
        key != lastKey &&
        meta != null) {
      buf.writeln(
        '<p class="switch">${htmlEscape('Switched to ${_switchSummary(meta)} at message ${i + 1}')}</p>',
      );
    }
    if (!m.isUser && key != null) lastKey = key;
    final speaker = htmlEscape(
      m.isUser
          ? input.userName
          : (m.sender.trim().isEmpty ? input.characterName : m.sender),
    );
    final body = htmlEscape(_visibleText(m)).replaceAll('\n', '<br>');
    final role = m.isUser ? 'user' : 'char';
    buf.writeln('<article class="msg $role"><header>$speaker');
    if (!m.isUser && meta != null) {
      buf.writeln(
        '<span class="model">${htmlEscape(_modelLabel(meta))}</span>',
      );
    }
    buf.writeln('</header><div class="body">$body</div></article>');
  }
  buf.writeln('</body></html>');
  return buf.toString();
}

const String _htmlCss = '''
:root { color-scheme: light dark; --bg:#f6f1e8; --fg:#1d1a16; --muted:#5c564c; --card:#fffaf2; --line:#d9d0c1; --accent:#8a5a2b; }
@media (prefers-color-scheme: dark) {
  :root { --bg:#161410; --fg:#f3ece1; --muted:#b7ad9f; --card:#221e19; --line:#3a342c; --accent:#e0b07a; }
}
body { margin:0 auto; max-width:52rem; padding:1.5rem; font:16px/1.5 Georgia, serif; background:var(--bg); color:var(--fg); }
h1 { font-size:1.4rem; margin:0 0 1rem; }
details.config, details.prompt { background:var(--card); border:1px solid var(--line); border-radius:12px; padding:0.75rem 1rem; margin:0 0 1rem; }
summary { cursor:pointer; font-weight:700; }
dl { display:grid; grid-template-columns: 12rem 1fr; gap:0.25rem 0.75rem; }
dt { color:var(--muted); }
dt.section { grid-column:1 / -1; margin-top:0.5rem; color:var(--accent); font-weight:700; }
dd { margin:0; white-space:pre-wrap; }
pre { white-space:pre-wrap; font:inherit; }
article.msg { background:var(--card); border:1px solid var(--line); border-radius:12px; padding:0.75rem 1rem; margin:0.75rem 0; }
article.user { border-left:4px solid var(--accent); }
header { font-weight:700; display:flex; gap:0.75rem; align-items:baseline; }
.model { font-weight:400; color:var(--muted); font-size:0.85rem; }
.switch { color:var(--muted); font-style:italic; }
.body { margin-top:0.35rem; }
''';
