// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

library;

import 'package:front_porch_ai/services/chargen/archetype_presets.dart';
import 'package:front_porch_ai/services/chargen/interview_questions.dart';

const int kTemplateFormVersion = 1;

const int kTemplateNameMax = 80;

const String kTemplateReplacesCaption = 'A template with this name already exists. Saving replaces it.';

const String kTemplateTakenProblem = 'Another template already has this name.';

const String kTemplateUnreadable = "This file can't be read";

enum TemplateSurface { both, desktop, phone }

class TemplateField {
  const TemplateField(this.key, this.fallback, {this.surface = TemplateSurface.both, this.options});

  final String key;

  final Object? fallback;

  final TemplateSurface surface;

  final List<String>? options;

  bool get onPhone => surface != TemplateSurface.desktop;
}

const List<TemplateField> kTemplateFields = [
  TemplateField('mode', 'automated', options: ['automated', 'guided', 'quick']),
  TemplateField('nsfw', false),
  TemplateField('age', ''),
  TemplateField('sex', ''),
  TemplateField(
    'greetingLength',
    'Medium (2-4 paragraphs)',
    options: ['Short (1-2 paragraphs)', 'Medium (2-4 paragraphs)', 'Long (4-6 paragraphs)'],
  ),
  TemplateField('altGreetingCount', 2),
  TemplateField('greetingTones', <String>['Neutral']),
  TemplateField('generationDetail', 'Standard', options: ['Brief', 'Standard', 'Detailed', 'Comprehensive']),
  TemplateField('narrativePerspective', 'first', options: ['first', 'third']),
  TemplateField('narrativeTense', 'present', options: ['present', 'past']),
  TemplateField('includeDynamicMacros', false),
  TemplateField('interviewQuestions', null),
  TemplateField('skipInterview', false),
  TemplateField('generateLorebook', true),
  TemplateField('loreCategories', <String>[]),
  TemplateField('loreDepth', 'Standard', options: ['Light', 'Standard', 'Deep']),
  TemplateField('quickConcept', ''),
  TemplateField('automatedConcept', ''),
  TemplateField('automatedKeywords', ''),
  TemplateField('quickScenario', ''),
  TemplateField('guidedVision', ''),
  TemplateField('guidedBuild', ''),
  TemplateField('guidedHair', ''),
  TemplateField('guidedFeatures', ''),
  TemplateField('guidedRace', ''),
  TemplateField('guidedPersonality', ''),
  TemplateField('guidedSpeech', ''),
  TemplateField('guidedSecret', ''),
  TemplateField('guidedOrigin', ''),
  TemplateField('guidedSetting', ''),
  TemplateField('guidedTone', ''),
  TemplateField('guidedRelationship', ''),
  TemplateField('guidedScenario', ''),
  TemplateField('guidedNsfwBody', ''),
  TemplateField('guidedNsfwExperience', ''),
  TemplateField('guidedNsfwDominance', ''),
  TemplateField('guidedNsfwKinks', ''),
  TemplateField('guidedNsfwClothing', ''),
  TemplateField('guidedNsfwPersonality', ''),
  TemplateField('race', ''),
  TemplateField('bodyType', ''),
  TemplateField('hairLength', ''),
  TemplateField('hairStyle', ''),
  TemplateField('skinTone', ''),
  TemplateField('absCore', ''),
  TemplateField('thighs', ''),
  TemplateField('hips', ''),
  TemplateField('shoulders', ''),
  TemplateField('waist', ''),
  TemplateField('chestSize', ''),
  TemplateField('buttSize', ''),
  TemplateField('experience', ''),
  TemplateField('dominance', ''),
  TemplateField('outfitVibe', ''),
  TemplateField('backstoryOrigin', ''),
  TemplateField('backstoryTone', ''),
  TemplateField('backstoryEra', ''),
  TemplateField('customRace', ''),
  TemplateField('customKinks', ''),
  TemplateField('backstoryNotes', ''),
  TemplateField('notableFeatures', <String>[]),
  TemplateField('kinks', <String>[]),
  TemplateField('relationships', <String>[]),
  TemplateField('customRelationship', ''),
  TemplateField('artStyle', 'Anime', surface: TemplateSurface.desktop),
  TemplateField('reasoningEnabled', false, surface: TemplateSurface.desktop),
  TemplateField('personaId', '', surface: TemplateSurface.desktop),
  TemplateField('archetype', '', surface: TemplateSurface.desktop),
  TemplateField('conceptWritten', false, surface: TemplateSurface.desktop),
  TemplateField('loreUrls', <String>[], surface: TemplateSurface.desktop),
  TemplateField('quickKeywords', '', surface: TemplateSurface.phone),
  TemplateField('worldLore', '', surface: TemplateSurface.phone),
];

final Map<String, TemplateField> _fieldByKey = {for (final f in kTemplateFields) f.key: f};

Map<String, Object?> templateDefaults() => {
  for (final f in kTemplateFields)
    f.key: switch (f.fallback) {
      final List<String> words => List<String>.of(words),
      final other => other,
    },
};

extension TemplateFormRead on Map<String, Object?> {
  String text(String k) {
    final v = this[k];
    final options = _fieldByKey[k]?.options;
    if (v is String && (options == null || options.contains(v))) return v;
    return switch (_fieldByKey[k]?.fallback) {
      final String s => s,
      _ => '',
    };
  }

  bool flag(String k) {
    final v = this[k];
    if (v is bool) return v;
    return _fieldByKey[k]?.fallback == true;
  }

  int count(String k, {int max = 5}) {
    final v = this[k];
    if (v is num && v.isFinite && v == v.roundToDouble()) {
      final n = v.toInt();
      if (n >= 0 && n <= max) return n;
    }
    return switch (_fieldByKey[k]?.fallback) {
      final int n => n,
      _ => 0,
    };
  }

  List<String> words(String k) {
    final v = this[k];
    if (v is List) {
      return [
        for (final w in v)
          if (w is String) w,
      ];
    }
    return switch (_fieldByKey[k]?.fallback) {
      final List<String> words => List<String>.of(words),
      _ => <String>[],
    };
  }

  List<InterviewQuestion>? interview() => InterviewQuestion.listFromJson(this['interviewQuestions']);
}

Map<String, Object?> mergeTemplateForms(List<Map<String, Object?>?> layers) {
  final merged = <String, Object?>{};
  for (final layer in layers) {
    if (layer != null) merged.addAll(layer);
  }
  return merged..remove('name');
}

const int _slugMax = 48;

final Set<String> _windowsDeviceNames = {
  'con',
  'prn',
  'aux',
  'nul',
  for (var i = 1; i <= 9; i++) ...['com$i', 'lpt$i'],
};

String templateSlug(String name) {
  final lowered = name.trim().toLowerCase();
  var slug = RegExp('[a-z0-9]+').allMatches(lowered).map((m) => m[0]).join('-');
  if (slug.length > _slugMax) {
    slug = slug.substring(0, _slugMax).replaceFirst(RegExp(r'-+$'), '');
  }
  if (slug.isEmpty || lowered.codeUnits.any((u) => u > 0x7f)) {
    final hash = _fnv1a32(lowered);
    slug = slug.isEmpty ? hash : '$slug-$hash';
  }
  return _windowsDeviceNames.contains(slug) ? '$slug-template' : slug;
}

String _fnv1a32(String s) {
  var hash = 0x811c9dc5;
  for (final unit in s.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

final Map<String, String> _builtInNameBySlug = {for (final name in kArchetypePresets.keys) templateSlug(name): name};

String? builtInTemplateName(String slug) => _builtInNameBySlug[slug];

String? templateNameProblem(String name) {
  final n = name.trim();
  if (n.isEmpty) return 'Give the template a name.';
  if (n.length > kTemplateNameMax) {
    return 'Keep the name to $kTemplateNameMax characters or fewer.';
  }
  final builtIn = builtInTemplateName(templateSlug(n));
  if (builtIn != null) {
    return "$builtIn is a built-in template and can't be changed. Give yours "
        'another name.';
  }
  return null;
}
