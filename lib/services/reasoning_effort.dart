// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// App-facing thinking strength and how it maps onto whatever ladder a
// remote model actually accepts. The chip row is that model's kitchen
// menu — not a fixed Low/Medium/High card we then remap.

import 'dart:io' show InternetAddress;

import 'package:flutter/foundation.dart';

const List<String> kAppReasoningEfforts = ['low', 'medium', 'high'];

const Map<String, int> kReasoningEffortRank = {
  'none': 0,
  'minimal': 1,
  'low': 2,
  'medium': 3,
  'high': 4,
  'xhigh': 5,
  'max': 6,
};

String reasoningEffortTitle(String id) => switch (id) {
  'none' => 'Off',
  'minimal' => 'Minimal',
  'low' => 'Low',
  'medium' => 'Medium',
  'high' => 'High',
  'xhigh' => 'Extra high',
  'max' => 'Max',
  _ => id,
};

String reasoningEffortBlurb(String id) => switch (id) {
  'low' => 'Light think — faster, cheaper',
  'medium' => 'Balanced — default',
  'high' => 'Deep think — slower, richer',
  'xhigh' => 'Heavier than high',
  'max' => 'Full thinking budget',
  'none' => 'No thinking tokens',
  'minimal' => 'Bare-minimum thinking',
  _ => '',
};

final Map<String, Set<String>> kLearnedReasoningEffortsByModel = <String, Set<String>>{};

final ValueNotifier<int> kReasoningEffortCatalogTick = ValueNotifier<int>(0);

void _bumpReasoningEffortCatalog() {
  if (_catalogBatchDepth == 0) kReasoningEffortCatalogTick.value++;
}

int _catalogBatchDepth = 0;

void beginReasoningEffortCatalogBatch() => _catalogBatchDepth++;

bool get reasoningEffortCatalogIsBatching => _catalogBatchDepth > 0;

void Function()? persistReasoningEffortMenusFlushHook;

void endReasoningEffortCatalogBatch() {
  if (_catalogBatchDepth == 0) return;
  _catalogBatchDepth--;
  if (_catalogBatchDepth == 0) {
    kReasoningEffortCatalogTick.value++;
    persistReasoningEffortMenusFlushHook?.call();
  }
}

bool isLocalRemoteUrl(String url) {
  final host = (Uri.tryParse(url)?.host ?? '').toLowerCase();
  if (host.isEmpty) return false;
  if (host == 'localhost' || host == '0.0.0.0') return true;
  final ip = InternetAddress.tryParse(host);
  if (ip != null && ip.isLoopback) return true;
  if (host.endsWith('.local')) return true;
  if (host.startsWith('192.168.') || host.startsWith('10.')) return true;
  if (RegExp(r'^172\.(1[6-9]|2\d|3[0-1])\.').hasMatch(host)) return true;
  if (RegExp(r'^100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.').hasMatch(host)) {
    return true;
  }
  return false;
}

final Set<String> kMandatoryReasoningModels = <String>{};

final Set<String> kHardOnThinkingModels = <String>{};

const Set<String> kHighMaxEffortHint = {'none', 'high', 'max'};

const Set<String> kLowHighMaxEffortHint = {'none', 'low', 'high', 'max'};

Set<String>? reasoningEffortHintForModel(String model) {
  final id = model.toLowerCase();
  if (id.contains('deepseek') && id.contains(':thinking')) {
    return kHighMaxEffortHint;
  }
  if (id.contains('glm-5.2') || id.contains('glm5.2') || id.contains('glm-5.3') || id.contains('glm5.3')) {
    return kHighMaxEffortHint;
  }
  if (id.contains('kimi-k2.6') || id.contains('kimi-k2-6')) {
    return kLowHighMaxEffortHint;
  }
  return null;
}

Set<String>? reasoningEffortSupportedFor(String model) {
  if (model.isEmpty) return null;
  return kLearnedReasoningEffortsByModel[model] ?? reasoningEffortHintForModel(model);
}

String nearestReasoningEffort(String requested, Set<String> supported) {
  if (supported.contains(requested)) return requested;
  final req = kReasoningEffortRank[requested] ?? kReasoningEffortRank['medium']!;
  final thinking = supported.where((s) => s != 'none');
  final pool = (thinking.isNotEmpty ? thinking : supported).where(kReasoningEffortRank.containsKey);
  if (pool.isEmpty) return requested;
  return pool.reduce((a, b) {
    final da = (kReasoningEffortRank[a]! - req).abs();
    final db = (kReasoningEffortRank[b]! - req).abs();
    if (da != db) return da < db ? a : b;
    return kReasoningEffortRank[a]! < kReasoningEffortRank[b]! ? a : b;
  });
}

String wireReasoningEffort(String model, String requested) {
  final supported = reasoningEffortSupportedFor(model);
  if (supported == null) return requested;
  final thinking = supported.where((s) => s != 'none');
  if (thinking.isEmpty) return requested;
  return nearestReasoningEffort(requested, supported);
}

bool isGenericProviderEffortSchema(Set<String> listing) => listing.contains('minimal') && listing.contains('xhigh');

bool reasoningEffortIsToggleOnly(String model) {
  final supported = reasoningEffortSupportedFor(model);
  if (supported == null || supported.isEmpty) return false;
  return supported.every((s) => s == 'none');
}

bool reasoningEffortIsMandatory(String model) => model.isNotEmpty && kMandatoryReasoningModels.contains(model);

bool askedToDisableThinking({required bool reasoningEnabled, int? reasoningMaxTokens}) =>
    !reasoningEnabled || reasoningMaxTokens == 0;

bool shouldFailoverToMandatoryReasoning({
  required int statusCode,
  required bool askedToDisableThinking,
  String errorMessage = '',
}) {
  if (!askedToDisableThinking) return false;
  if (statusCode != 400 && statusCode != 422) return false;
  if (errorMessage.isNotEmpty && supportedReasoningEffortsFromError(errorMessage) != null) {
    return false;
  }
  return true;
}

bool isSilentMandatoryReasoningStarve({
  required bool finishReasonLength,
  required bool emittedContent,
  required bool askedToDisableThinking,
}) => finishReasonLength && !emittedContent && askedToDisableThinking;

bool contentDeltaCountsAsEmitted(String? content) => content != null && content.trim().isNotEmpty;

bool reasoningCannotDisable(String model) {
  if (reasoningEffortIsMandatory(model)) return true;
  final id = model.toLowerCase();
  if (id.contains('kimi') && id.contains('thinking')) return true;
  return id.contains('glm') && id.contains('thinking');
}

bool reasoningEffortThinkingOn(String model, bool requested) => requested || reasoningEffortIsMandatory(model);

const int kMandatoryReasoningThinkHeadroomTokens = 16000;

List<String> reasoningEffortChipsFor(String model) {
  final supported = reasoningEffortSupportedFor(model);
  if (supported == null) return List<String>.from(kAppReasoningEfforts);
  final chips = supported.where((s) => s != 'none' && kReasoningEffortRank.containsKey(s)).toList()
    ..sort((a, b) => kReasoningEffortRank[a]!.compareTo(kReasoningEffortRank[b]!));
  if (chips.isEmpty) return const <String>[];
  return chips;
}

String reasoningEffortDisplayedSelection(String model, String requested) {
  final chips = reasoningEffortChipsFor(model);
  if (chips.contains(requested)) return requested;
  return nearestReasoningEffort(requested.isEmpty ? 'medium' : requested, chips.toSet());
}

String reasoningEffortMappingCaption(String model, String requested) {
  if (model.isEmpty) return '';
  final chips = reasoningEffortChipsFor(model);
  final allowed = chips.map(reasoningEffortTitle).join(' · ');
  if (reasoningEffortIsMandatory(model)) {
    return 'This model always thinks. Strengths: $allowed.';
  }
  final supported = reasoningEffortSupportedFor(model);
  if (supported == null) {
    if (requested.isEmpty) return '';
    return 'Sent as ${reasoningEffortTitle(requested).toLowerCase()}. '
        'When we know this model\'s levels, the chips match them.';
  }
  return 'This model\'s thinking levels: $allowed.';
}

Set<String>? supportedReasoningEffortsFromError(String msg) {
  final m = msg.toLowerCase();
  if (!m.contains('reasoning.effort') && !m.contains('reasoning effort') && !m.contains('reasoning_effort')) {
    return null;
  }
  final listing = m.indexOf('supported values');
  if (listing < 0) return null;
  final colon = m.indexOf(':', listing);
  if (colon < 0) return null;
  final values = RegExp(
    r'[a-z]+',
  ).allMatches(m.substring(colon + 1)).map((x) => x.group(0)!).where(kReasoningEffortRank.containsKey).toSet();
  return values.isEmpty ? null : values;
}

void rememberReasoningEffortsForModel(String model, Set<String> supported, {bool persist = true}) {
  if (model.isEmpty || supported.isEmpty) return;
  kLearnedReasoningEffortsByModel[model] = Set<String>.from(supported);
  _bumpReasoningEffortCatalog();
  if (persist) persistReasoningEffortMenuHook?.call(model, probed: false);
}

void rememberMandatoryReasoning(String model, {bool persist = true}) {
  if (model.isEmpty) return;
  if (kMandatoryReasoningModels.add(model)) {
    _bumpReasoningEffortCatalog();
    if (persist) persistReasoningEffortMenuHook?.call(model, probed: true);
  }
}

void rememberHardOnThinking(String model) {
  if (model.isEmpty) return;
  if (kHardOnThinkingModels.add(model)) _bumpReasoningEffortCatalog();
}

void forgetHardOnThinking(String model) {
  if (model.isEmpty) return;
  if (kHardOnThinkingModels.remove(model)) _bumpReasoningEffortCatalog();
}

bool reasoningTemplateForcesThinking(String model) => model.isNotEmpty && kHardOnThinkingModels.contains(model);

int? thinkingBudgetClampForThinkOff(String model, {required bool thinkOn}) {
  if (thinkOn) return null;
  if (!reasoningTemplateForcesThinking(model)) return null;
  return 0;
}

int? thinkingBudgetForRequest({required String model, required bool thinkOn, int? reasoningMaxTokens}) {
  if (thinkOn) {
    if (reasoningMaxTokens != null && reasoningMaxTokens > 0) {
      return reasoningMaxTokens;
    }
    return null;
  }
  return thinkingBudgetClampForThinkOff(model, thinkOn: false);
}

void Function(String model, {required bool probed})? persistReasoningEffortMenuHook;

void rememberReasoningProfileFromCatalog(String model, Object? reasoning) {
  if (model.isEmpty || reasoning is! Map) return;
  final raw = reasoning['supported_efforts'];
  if (raw is List) {
    final set = raw.map((e) => e.toString().toLowerCase()).where(kReasoningEffortRank.containsKey).toSet();
    if (set.isNotEmpty) rememberReasoningEffortsForModel(model, set);
  }
  if (reasoning['mandatory'] == true) {
    rememberMandatoryReasoning(model);
  } else if (reasoning.containsKey('mandatory') && kMandatoryReasoningModels.remove(model)) {
    _bumpReasoningEffortCatalog();
    persistReasoningEffortMenuHook?.call(model, probed: false);
  }
}

bool learnReasoningEffortFromError({required String model, required String errorMessage, String body = ''}) {
  if (model.isEmpty) return false;
  final supported = supportedReasoningEffortsFromError(errorMessage) ?? supportedReasoningEffortsFromError(body);
  if (supported == null || supported.isEmpty) return false;
  final prev = kLearnedReasoningEffortsByModel[model];
  final same = prev != null && prev.length == supported.length && prev.containsAll(supported);
  if (same) return false;
  rememberReasoningEffortsForModel(model, supported);
  return true;
}

void clearReasoningEffortCatalog() {
  kLearnedReasoningEffortsByModel.clear();
  kMandatoryReasoningModels.clear();
  kHardOnThinkingModels.clear();
  _bumpReasoningEffortCatalog();
}
