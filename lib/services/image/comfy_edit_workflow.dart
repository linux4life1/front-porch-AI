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

import 'package:front_porch_ai/services/capability/image_reference_role.dart';

class ComfyEditTokens {
  ComfyEditTokens._();

  static const String image = '%IMAGE%';
  static const String prompt = '%PROMPT%';
  static const String negative = '%NEGATIVE%';
  static const String seed = '%SEED%';
  static const String steps = '%STEPS%';
  static const String cfg = '%CFG%';
  static const String denoise = '%DENOISE%';
  static const String sampler = '%SAMPLER%';
  static const String scheduler = '%SCHEDULER%';

  static const String shift = '%SHIFT%';

  static const String width = '%WIDTH%';
  static const String height = '%HEIGHT%';

  static const List<String> required = [image, prompt];

  static const List<String> createRequired = [prompt];

  static const List<String> all = [
    image,
    prompt,
    negative,
    seed,
    steps,
    cfg,
    denoise,
    sampler,
    scheduler,
    shift,
    width,
    height,
  ];
}

class ComfyModelSlot {
  final String token;

  final String loaderClass;

  final String inputName;

  final String label;

  final String folderHint;

  const ComfyModelSlot({
    required this.token,
    required this.loaderClass,
    required this.inputName,
    required this.label,
    this.folderHint = '',
  });
}

class ComfyEditPreset {
  final String id;
  final String label;
  final EditModelKind kind;

  final List<String> requiredNodes;

  final List<ComfyModelSlot> modelSlots;

  final Map<String, dynamic> template;

  const ComfyEditPreset({
    required this.id,
    required this.label,
    required this.kind,
    required this.requiredNodes,
    required this.modelSlots,
    required this.template,
  });
}

Map<String, dynamic> substituteComfyWorkflow(Map<String, dynamic> template, Map<String, Object?> values) {
  final out = _sub(template, values);
  return (out as Map).cast<String, dynamic>();
}

Object? _sub(Object? node, Map<String, Object?> values) {
  if (node is String) {
    if (values.containsKey(node)) return values[node];
    var s = node;
    for (final e in values.entries) {
      if (s.contains(e.key)) s = s.replaceAll(e.key, '${e.value}');
    }
    return s;
  }
  if (node is Map) {
    return node.map((k, v) => MapEntry(k, _sub(v, values)));
  }
  if (node is List) {
    return node.map((v) => _sub(v, values)).toList();
  }
  return node;
}

Set<String> detectComfyTokens(Map<String, dynamic> template) {
  final found = <String>{};
  final hay = _flattenStrings(template);
  for (final tok in ComfyEditTokens.all) {
    if (hay.any((s) => s.contains(tok))) found.add(tok);
  }
  return found;
}

final RegExp _tokenRe = RegExp(r'%[A-Z0-9_]+%');

Set<String> unresolvedComfyTokens(Object? node) {
  final left = <String>{};
  for (final s in _flattenStrings(node)) {
    for (final m in _tokenRe.allMatches(s)) {
      left.add(m.group(0)!);
    }
  }
  return left;
}

List<String> _flattenStrings(Object? node) {
  final out = <String>[];
  void walk(Object? n) {
    if (n is String) {
      out.add(n);
    } else if (n is Map) {
      n.values.forEach(walk);
    } else if (n is List) {
      n.forEach(walk);
    }
  }

  walk(node);
  return out;
}
