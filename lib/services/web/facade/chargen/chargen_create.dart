// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chargen/chargen.dart';
import 'package:front_porch_ai/services/image/comfy_gguf_city96_gate.dart' show withoutCity96Ask;
import 'package:front_porch_ai/services/image/image.dart' show ImageSource, ImageSourceKind, withImageSource;
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/facade/character_facade.dart';
import 'package:front_porch_ai/services/web/facade/chargen/chargen_jobs.dart';
import 'package:front_porch_ai/services/web/facade/chargen/chargen_outfit.dart';
import 'package:front_porch_ai/services/web/streaming/stream_hub.dart';

GenRunInputs chargenInputsFromFields(String name, Map<String, dynamic> f) {
  final mode = f['mode']?.toString() ?? 'quick';
  final concept = f['concept']?.toString() ?? '';
  return GenRunInputs(
    name: name,
    concept: concept,
    personalityKeywords: f['personalityKeywords']?.toString() ?? '',
    artStyle: f['artStyle']?.toString() ?? '',
    greetingLength: f['greetingLength']?.toString() ?? 'Medium (2-4 paragraphs)',
    altGreetingCount: (f['altGreetingCount'] as num?)?.toInt() ?? 2,
    greetingTones: _strList(f['greetingTones'], const ['Neutral']),
    generateLorebook: f['generateLorebook'] != false,
    loreCategories: _strList(f['loreCategories'], const []),
    loreDepth: f['loreDepth']?.toString() ?? 'Standard',
    includeDynamicMacros: f['includeDynamicMacros'] == true,
    narrativePerspective: f['narrativePerspective']?.toString() ?? 'first',
    narrativeTense: f['narrativeTense']?.toString() ?? 'present',
    age: f['age']?.toString() ?? '',
    sex: f['sex']?.toString() ?? '',
    relationship: f['relationship']?.toString() ?? '',
    descriptionDetail: f['descriptionDetail']?.toString() ?? '2-3 paragraphs',
    backstory: f['backstory']?.toString() ?? '',
    scenario: f['scenario']?.toString() ?? '',
    characterContext: f['characterContext']?.toString() ?? '',
    generateDescription: mode != 'automated',
    worldLore: (f['worldLore']?.toString().trim().isNotEmpty ?? false) ? f['worldLore'].toString() : null,
    nsfwEnabled: f['nsfwEnabled'] == true,
    reasoningEnabled: f['reasoningEnabled'] == true,
    descriptionOverride: mode == 'automated' && concept.isNotEmpty ? concept : null,
    interviewQuestions: InterviewQuestion.listFromJson(f['interviewQuestions']),
  );
}

List<String> _strList(dynamic v, List<String> fallback) {
  if (v is List) {
    final out = v.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList();
    return out.isEmpty ? fallback : out;
  }
  return fallback;
}

Map<String, dynamic> chargenSaveExtras(Map<String, dynamic> f) => {
  for (final k in const ['birthday', 'portraitPersonaId'])
    if (f[k] != null) k: f[k],
};

class ChargenCreate {
  ChargenCreate(this._llm, this._characters, this._hub, this._imageGen);

  final LLMProvider _llm;
  final CharacterFacade _characters;
  final StreamHub? _hub;
  final ImageGenService? _imageGen;

  bool creating = false;

  final Map<String, GenRunInputs> _inputs = {};

  GenRunInputs? inputsFor(String characterId) => _inputs[characterId];

  ({String concept, List<String> loreCategories, String loreDepth}) loreAskFor(String characterId, CharacterCard card) {
    final cached = _inputs[characterId];
    if (cached != null) {
      return (concept: cached.concept, loreCategories: cached.loreCategories, loreDepth: cached.loreDepth);
    }
    final stamp = readCreatorInputs(card);
    return (
      concept: (stamp?.concept ?? '').isEmpty ? card.description : stamp!.concept,
      loreCategories: stamp?.loreCategories ?? const [],
      loreDepth: stamp?.loreDepth ?? 'Standard',
    );
  }

  void _rememberInputs(String id, GenRunInputs inputs) {
    _inputs.remove(id);
    _inputs[id] = inputs;
    while (_inputs.length > 8) {
      _inputs.remove(_inputs.keys.first);
    }
  }

  void Function(String id, GreetingRecipe? recipe)? onSaved;

  bool Function()? realismStartsOn;

  void startOneShot(String name, Map<String, dynamic> fields, LLMService svc) => unawaited(_run(name, fields, svc));

  Future<void> _run(String name, Map<String, dynamic> fields, LLMService svc) async {
    creating = true;
    String? reported;
    try {
      final i = chargenInputsFromFields(name, fields);
      final gen = CharacterGenService(svc);
      final card = await gen.generateCharacter(
        name: i.name,
        concept: i.concept,
        personalityKeywords: i.personalityKeywords,
        artStyle: i.artStyle,
        greetingLength: i.greetingLength,
        altGreetingCount: i.altGreetingCount,
        greetingTones: i.greetingTones,
        generateLorebook: i.generateLorebook,
        loreCategories: i.loreCategories,
        loreDepth: i.loreDepth,
        includeDynamicMacros: i.includeDynamicMacros,
        narrativePerspective: i.narrativePerspective,
        narrativeTense: i.narrativeTense,
        age: i.age,
        sex: i.sex,
        relationship: i.relationship,
        descriptionDetail: i.descriptionDetail,
        backstory: i.backstory,
        scenario: i.scenario,
        characterContext: i.characterContext,
        generateDescription: i.generateDescription,
        worldLore: i.worldLore,
        nsfwEnabled: i.nsfwEnabled,
        reasoningEnabled: i.reasoningEnabled,
        descriptionOverride: i.descriptionOverride,
        interviewQuestions: i.interviewQuestions,
        onStatus: (s) => _hub?.broadcast({'event': 'chargen_status', 'data': s}),
        onError: (m) => reported = m,
      );
      await saveGenerated(card, gen, i, fields, mode: fields['mode']?.toString() ?? '', failure: reported);
    } catch (e) {
      _hub?.broadcast(chargenErrorEvent('$e'));
    } finally {
      creating = false;
    }
  }

  Future<String?> saveGenerated(
    CharacterCard? card,
    CharacterGenService gen,
    GenRunInputs inputs,
    Map<String, dynamic> extras, {
    String mode = '',
    String? failure,
    Future<void> Function()? beforeDone,
  }) async {
    if (card == null) {
      _hub?.broadcast(chargenErrorEvent(chargenFailure(gen, failure, 'generation produced no card')));
      return null;
    }
    stampCreatorInputs(
      card,
      inputs,
      mode,
      imagePrompt: gen.generatedImagePrompt,
      artStyle: inputs.artStyle,
      age: inputs.age,
      sex: inputs.sex,
    );
    stampOutfitSource(card);
    final realismOn = realismStartsOn?.call();
    if (realismOn != null) {
      card.frontPorchExtensions = (card.frontPorchExtensions ?? FrontPorchExtensions()).copyWith(
        realismEnabled: realismOn,
      );
    }
    final birthday = extras['birthday']?.toString().trim() ?? '';
    if (birthday.isNotEmpty) {
      card.frontPorchExtensions = (card.frontPorchExtensions ?? FrontPorchExtensions()).copyWith(birthday: birthday);
    }
    final personaPortrait = _characters.portraitFromFields(extras);
    final portrait = personaPortrait == null ? await renderPortrait(inputs.name, gen.generatedImagePrompt) : null;
    final saved = await _characters.persistNewCard(card, portraitBytes: portrait, portraitPath: personaPortrait);
    if (saved == null) {
      _hub?.broadcast(chargenErrorEvent('failed to save the generated character'));
      return null;
    }
    final id = saved['id']?.toString();
    if (id != null) {
      _rememberInputs(id, inputs);
      onSaved?.call(id, gen.greetingRecipe);
    }
    await beforeDone?.call();
    _hub?.broadcast({'event': 'chargen_done', 'id': saved['id'], 'name': saved['name']});
    return id;
  }

  Future<List<int>?> renderPortrait(String name, String? imagePrompt) async {
    final svc = _imageGen;
    final prompt = imagePrompt?.trim() ?? '';
    if (svc == null || !svc.isConfigured || prompt.isEmpty) return null;
    var clean = prompt;
    for (final part in name.split(RegExp(r'\s+'))) {
      if (part.length > 2) {
        clean = clean.replaceAll(RegExp('\\b${RegExp.escape(part)}\\b', caseSensitive: false), '');
      }
    }
    clean = clean.replaceAll(RegExp(r',\s*,'), ',').replaceAll(RegExp(r'\s{2,}'), ' ').trim();
    if (clean.startsWith(',')) clean = clean.substring(1).trim();
    if (clean.isEmpty) clean = prompt;
    _hub?.broadcast({'event': 'chargen_status', 'data': 'Generating portrait...'});
    try {
      return await withImageSource(
        ImageSource(ImageSourceKind.creator, name),
        () => withoutCity96Ask(() => svc.generateImage(prompt: clean, isPortrait: true)),
      );
    } catch (_) {
      _hub?.broadcast({'event': 'chargen_status', 'data': 'Portrait generation skipped'});
      return null;
    }
  }

  LLMService? get readyService {
    final svc = _llm.activeService;
    return svc.isReady ? svc : null;
  }
}
