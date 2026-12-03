// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Overlay a Director rewrite onto the original eval JSON. Omitted keys
// keep their original values (explicit 0 still wins). A rewrite that is
// not a JSON object is ignored. Tool-call envelopes use `arguments`.

import 'dart:convert';

import 'package:flutter/foundation.dart';

String mergeEvalJson(String original, String rewrite) {
  final orig = parseEvalJsonObject(original);
  final next = parseEvalJsonObject(rewrite);
  if (orig == null) {
    return rewrite.trim().isEmpty ? original : rewrite;
  }
  if (next == null || next.isEmpty) return original;
  return jsonEncode({...orig, ...next}).replaceAll('":', '": ');
}

Map<String, dynamic>? parseEvalJsonObject(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  final decoded = _decodeMap(text) ?? _decodeMap(_sliceObject(text));
  if (decoded == null) return null;
  return _fieldsOf(decoded);
}

Map<String, dynamic>? _decodeMap(String? text) {
  if (text == null || text.isEmpty) return null;
  try {
    final decoded = jsonDecode(text);
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
  } catch (_) {
    /* no-op */
  }
  return null;
}

String? _sliceObject(String text) {
  final start = text.indexOf('{');
  final end = text.lastIndexOf('}');
  if (start < 0 || end <= start) return null;
  return text.substring(start, end + 1);
}

Map<String, dynamic> _fieldsOf(Map<String, dynamic> m) {
  final args = m['arguments'];
  if (args is Map && (m.containsKey('name') || m.containsKey('function'))) {
    return Map<String, dynamic>.from(args);
  }
  return m;
}

int? evalJsonInt(String text, String key) {
  final m = RegExp(
    '"${RegExp.escape(key)}"'
    r'\s*:\s*(-?\d+)',
  ).firstMatch(text);
  return m != null ? int.tryParse(m.group(1)!) : null;
}

bool? evalJsonBool(String text, String key) {
  final m = RegExp(
    '"${RegExp.escape(key)}"'
    r'\s*:\s*(true|false)',
  ).firstMatch(text);
  return m != null ? (m.group(1) == 'true') : null;
}

RegExp evalJsonStringPattern(String key) => RegExp(
  '"${RegExp.escape(key)}"'
  r'\s*:\s*"((?:[^"\\]|\\.)*)"',
  dotAll: true,
);

String? evalJsonString(String text, String key) {
  final m = evalJsonStringPattern(key).firstMatch(text);
  if (m == null) return null;
  return decodeEvalJsonStringBody(m.group(1)!);
}

String decodeEvalJsonStringBody(String body) {
  if (!body.contains(r'\')) return body;
  try {
    final decoded = jsonDecode('"$body"');
    if (decoded is String) return decoded;
  } on FormatException catch (e) {
    debugPrint('[Eval:Json] string field not valid JSON, lenient unescape: $e');
  }
  return body.replaceAllMapped(RegExp(r'\\(.)', dotAll: true), (m) {
    final c = m.group(1)!;
    return switch (c) {
      'n' => '\n',
      't' => '\t',
      'r' => '\r',
      '"' || r'\' || '/' => c,
      _ => m.group(0)!,
    };
  });
}
