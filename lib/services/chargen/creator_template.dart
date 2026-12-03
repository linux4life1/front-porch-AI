// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;

import 'package:front_porch_ai/services/chargen/archetype_presets.dart';
import 'package:front_porch_ai/services/chargen/creator_template_schema.dart';

class CreatorTemplate {
  const CreatorTemplate({
    required this.slug,
    required this.name,
    this.savedAt,
    this.builtIn = false,
    this.form = const {},
    this.problem,
  });

  final String slug;
  final String name;

  final DateTime? savedAt;

  final bool builtIn;
  final Map<String, Object?> form;

  final String? problem;

  bool get broken => problem != null;

  TemplateSummary get summary => TemplateSummary(
    mode: form.text('mode'),
    perspective: form.text('narrativePerspective'),
    tense: form.text('narrativeTense'),
    lore: form.flag('generateLorebook'),
    nsfw: form.flag('nsfw'),
    blurb: builtIn ? _keywordsOf(name).join(', ') : null,
  );

  CreatorTemplate renamed(String slug, String name) =>
      CreatorTemplate(slug: slug, name: name, savedAt: savedAt, form: form);

  Map<String, Object?> toJson() => {
    'slug': slug,
    'name': name,
    'savedAt': savedAt?.toUtc().toIso8601String(),
    'builtIn': builtIn,
    if (broken) 'broken': true,
    if (broken) 'problem': problem,
    'summary': summary.toJson(),
    'form': form,
  };

  Map<String, Object?> toFile() => {
    'version': kTemplateFormVersion,
    'name': name,
    'savedAt': savedAt?.toUtc().toIso8601String(),
    'form': form,
  };

  static CreatorTemplate fromFile(String slug, Object? json) {
    var data = json;
    if (data is String) {
      try {
        data = jsonDecode(data);
      } on FormatException catch (e) {
        return unreadable(slug, 'not JSON (${e.message})');
      }
    }
    if (data is! Map) return unreadable(slug, 'not a JSON object');
    final name = data['name'];
    if (name is! String || name.trim().isEmpty) {
      return unreadable(slug, 'it has no name');
    }
    final form = data['form'] ?? const <String, Object?>{};
    if (form is! Map) return unreadable(slug, 'its form is not an object');
    final savedAt = data['savedAt'];
    return CreatorTemplate(
      slug: slug,
      name: name.trim(),
      savedAt: savedAt is String ? DateTime.tryParse(savedAt)?.toUtc() : null,
      form: mergeTemplateForms([
        {for (final e in form.entries) '${e.key}': e.value},
      ]),
    );
  }

  static CreatorTemplate unreadable(String slug, String why) {
    debugPrint('[Templates] $slug.json cannot be read: $why');
    return CreatorTemplate(slug: slug, name: slug, problem: kTemplateUnreadable);
  }
}

class TemplateSummary {
  const TemplateSummary({
    required this.mode,
    required this.perspective,
    required this.tense,
    required this.lore,
    required this.nsfw,
    this.blurb,
  });

  final String mode;
  final String perspective;
  final String tense;
  final bool lore;
  final bool nsfw;

  final String? blurb;

  Map<String, Object?> toJson() => {
    'mode': mode,
    'perspective': perspective,
    'tense': tense,
    'lore': lore,
    'nsfw': nsfw,
    'blurb': blurb,
  };
}

List<String> _keywordsOf(String archetype) => [
  for (final raw in (kArchetypePresets[archetype]?['keywords'] ?? '').split(','))
    if (raw.trim().isNotEmpty && raw.trim().toLowerCase() != archetype.toLowerCase()) raw.trim(),
];

const List<String> _featured = ['Tsundere', 'Kuudere'];

CreatorTemplate _builtIn(String name, Map<String, String> preset) {
  final form = {
    ...templateDefaults(),
    'mode': 'automated',
    'archetype': name,
    'automatedConcept': preset['concept'] ?? '',
    'automatedKeywords': preset['keywords'] ?? '',
  };
  return CreatorTemplate(
    slug: templateSlug(name),
    name: name,
    builtIn: true,
    form: Map.unmodifiable({
      for (final MapEntry(:key, :value) in form.entries)
        key: value is List<String> ? List<String>.unmodifiable(value) : value,
    }),
  );
}

final List<CreatorTemplate> _builtIns = List.unmodifiable([
  for (final MapEntry(:key, :value) in kArchetypePresets.entries)
    if (_featured.contains(key)) _builtIn(key, value),
  for (final MapEntry(:key, :value) in kArchetypePresets.entries)
    if (!_featured.contains(key)) _builtIn(key, value),
]);

List<CreatorTemplate> get kBuiltInTemplates => _builtIns;

String get kAllBuiltInLabel => 'All ${kBuiltInTemplates.length} built in';

CreatorTemplate? builtInTemplate(String slug) {
  for (final t in _builtIns) {
    if (t.slug == slug) return t;
  }
  return null;
}

String templateSummaryLine(CreatorTemplate t, {bool phone = false}) {
  if (t.broken) return kTemplateUnreadable;
  final s = t.summary;
  final mode = s.mode.isEmpty ? s.mode : '${s.mode[0].toUpperCase()}${s.mode.substring(1)}';
  if (t.builtIn) {
    return '$mode · ${_keywordsOf(t.name).take(phone ? 1 : 2).join(', ')}';
  }
  return [
    mode,
    if (!phone) '${s.perspective == 'third' ? '3rd' : '1st'} person, ${s.tense}',
    if (s.lore) 'lore on',
    if (s.nsfw) '18+',
  ].join(' · ');
}

const List<String> _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String templateSavedLabel(DateTime savedAtUtc, {required DateTime now}) {
  final at = savedAtUtc.toLocal();
  final day = '${at.day} ${_months[at.month - 1]}';
  return at.year == now.toLocal().year ? 'Saved $day' : 'Saved $day ${at.year}';
}
