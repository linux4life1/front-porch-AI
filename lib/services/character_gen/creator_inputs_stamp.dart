// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chargen/chargen.dart';
import 'package:front_porch_ai/services/character_gen/gen_run_inputs.dart';

const kCreatorInputsExtensionKey = 'creator_inputs';

const _stampConceptChars = 4000;

void stampCreatorInputs(
  CharacterCard card,
  GenRunInputs inputs,
  String mode, {
  String? imagePrompt,
  String? artStyle,
  String? age,
  String? sex,
}) {
  final raw = Map<String, dynamic>.from(card.rawExtensions ?? {});
  final concept = inputs.concept;
  final questions = inputs.interviewQuestions;
  String trimmed(String? v) => v?.trim() ?? '';
  raw[kCreatorInputsExtensionKey] = {
    'concept': concept.length > _stampConceptChars ? concept.substring(0, _stampConceptChars) : concept,
    'loreCategories': inputs.loreCategories,
    'loreDepth': inputs.loreDepth,
    if (mode.isNotEmpty) 'mode': mode,
    if (questions != null) 'interviewQuestions': InterviewQuestion.listToJson(questions),
    if (trimmed(imagePrompt).isNotEmpty) 'imagePrompt': trimmed(imagePrompt),
    if (trimmed(artStyle).isNotEmpty) 'artStyle': trimmed(artStyle),
    if (trimmed(age).isNotEmpty) 'age': trimmed(age),
    if (trimmed(sex).isNotEmpty) 'sex': trimmed(sex),
  };
  card.rawExtensions = raw;
}

({
  String concept,
  List<String> loreCategories,
  String loreDepth,
  String mode,
  List<InterviewQuestion>? interviewQuestions,
})?
readCreatorInputs(CharacterCard? card) {
  final raw = card?.rawExtensions?[kCreatorInputsExtensionKey];
  if (raw is! Map) return null;
  String text(String k) => raw[k] is String ? raw[k] as String : '';
  final depth = text('loreDepth');
  return (
    concept: text('concept'),
    loreCategories: [
      if (raw['loreCategories'] is List)
        for (final c in raw['loreCategories'] as List)
          if (c is String && c.trim().isNotEmpty) c,
    ],
    loreDepth: depth.isEmpty ? 'Standard' : depth,
    mode: text('mode'),
    interviewQuestions: InterviewQuestion.listFromJson(raw['interviewQuestions']),
  );
}

({String imagePrompt, String artStyle, String age, String sex}) readCreatorPortraitInputs(CharacterCard? card) {
  final raw = card?.rawExtensions?[kCreatorInputsExtensionKey];
  if (raw is! Map) {
    return (imagePrompt: '', artStyle: '', age: '', sex: '');
  }
  String text(String k) => raw[k] is String ? (raw[k] as String).trim() : '';
  return (imagePrompt: text('imagePrompt'), artStyle: text('artStyle'), age: text('age'), sex: text('sex'));
}

bool stampHadInterview(CharacterCard? card) {
  final qs = readCreatorInputs(card)?.interviewQuestions;
  if (qs == null) return true;
  return qs.any((q) => !q.isConditional && (q.text?.trim().isNotEmpty ?? q.isStandard));
}
