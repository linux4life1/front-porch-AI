// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/lore_extraction_service.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/world_from_wiki/world_from_wiki.dart';
import 'package:front_porch_ai/ui/character_creator/character_creator.dart';
import 'package:front_porch_ai/ui/character_creator/world_from_wiki/world_character_pick.dart';
import 'package:front_porch_ai/ui/character_creator/world_from_wiki/world_from_wiki_mint.dart';
import 'package:front_porch_ai/ui/character_creator/world_from_wiki/world_from_wiki_shelf_actions.dart';
import 'package:front_porch_ai/ui/character_creator/world_from_wiki/world_from_wiki_source_actions.dart';
import 'package:front_porch_ai/ui/character_creator/world_from_wiki/world_from_wiki_wizard_gate.dart';
import 'package:front_porch_ai/ui/character_creator/world_from_wiki/world_progress_log.dart';
import 'package:front_porch_ai/ui/character_creator/world_from_wiki/world_wizard_source.dart';

int worldWizardContextTokens(StorageService storage) => worldWikiContextTokens(
  setting: storage.webSearchSettings.worldWikiContextSize,
  chatContext: storage.backendSettings.contextSize,
);

WorldWikiDepth worldWizardDepth(StorageService storage) =>
    WorldWikiDepthX.fromIndex(storage.webSearchSettings.worldWikiDepth);

class WorldFromWikiState extends ChangeNotifier with WorldWizardGate {
  WorldFromWikiState({DateTime Function()? now}) : progress = WorldProgressLog(now: now);

  int currentStep = 0;

  final WorldProgressLog progress;
  Timer? _ticker;

  final Set<String> pinned = {};

  List<String> shelfNotes = const [];
  bool shelfRevised = false;
  final directionController = TextEditingController();
  bool directionWholeWorld = false;
  bool reviewing = false;

  void beginRun(String first) {
    progress.start();
    status = first;
    progress.note(first);
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => notify());
  }

  void finishRun() {
    _ticker?.cancel();
    _ticker = null;
    progress.stop();
  }

  void noteProgress(String msg) {
    status = msg;
    progress.note(msg);
    notify();
  }

  final nameController = TextEditingController();
  final premiseController = TextEditingController();
  final descController = TextEditingController();

  final momentController = TextEditingController();

  WorldWizardSource wizardSource = WorldWizardSource.wiki;
  final characterPick = WorldCharacterPick();

  String wikiUrl = '';
  bool lorebooksOn = true;
  bool climateEnabled = false;
  @override
  WorldToolsGate toolsGate = WorldToolsGate.notRunning;
  bool scouting = false;
  bool writing = false;
  String status = '';
  @override
  String? error;
  int catalogTitleCount = 0;

  int? catalogArticleCount;
  bool catalogRanked = false;

  List<WorldProposedCard> proposed = [];
  final Set<int> signed = {};

  String shelfFilter = '';
  List<LorebookEntry> entries = [];

  List<WorldProposedPlace> places = [];
  final Set<String> placeClimate = {};
  WorldWriteTree? tree;
  final List<PlatformFile> loreFiles = [];
  String extraLore = '';

  WorldFromWikiEngine? engine;

  WikiSearchService Function(String url)? wikiFactory;
  Future<http.Response> Function(http.BaseRequest request)? sendRequest;
  @override
  LLMService? llmOverride;

  @override
  void notify() => notifyListeners();

  bool get busy => scouting || writing || reviewing;

  @override
  bool get toolsReady => toolsGate == WorldToolsGate.ready;

  bool get busyReviewing => reviewing;

  bool get canSave =>
      worldFromWikiCanSave(aborted: engine?.aborted ?? false, lorebooksOn: lorebooksOn, entries: entries) &&
      startPick.problem(writtenPlaceNames) == null;

  void abortWrite() {
    engine?.abort();
    status = 'Stopped.';
    notify();
  }

  List<WorldProposedCard> get signedCards => [
    for (var i = 0; i < proposed.length; i++)
      if (signed.contains(i)) proposed[i],
  ];

  void togglePlaceClimate(String placeKey, bool on) {
    if (on) {
      placeClimate.add(placeKey);
    } else {
      placeClimate.remove(placeKey);
    }
    notify();
  }

  Map<String, List<int>> get indicesByPlace {
    final out = <String, List<int>>{'': []};
    for (final p in places) {
      out.putIfAbsent(p.key, () => []);
    }
    final known = out.keys.where((k) => k.isNotEmpty).toSet();
    for (var i = 0; i < proposed.length; i++) {
      final pk = proposed[i].place.trim().toLowerCase();
      out[pk.isNotEmpty && known.contains(pk) ? pk : '']!.add(i);
    }
    return out;
  }

  void toggleSigned(int index, bool on) {
    if (on) {
      signed.add(index);
    } else {
      signed.remove(index);
    }
    notify();
  }

  void disposeControllers() {
    _ticker?.cancel();
    directionController.dispose();
    nameController.dispose();
    premiseController.dispose();
    descController.dispose();
    momentController.dispose();
    startPick.dispose();
  }

  Future<void> scout({
    required LLMProvider llm,
    required CreatorState creator,
    required int contextTokens,
    WorldWikiDepth depth = kWorldWikiDepthDefault,
  }) async {
    final pickError = sourcePickError;
    if (pickError != null) {
      error = pickError;
      notify();
      return;
    }
    if (!toolsReady) {
      error = worldFromWikiToolsCopy(toolsGate);
      notify();
      return;
    }
    final svc = llmFor(llm, creator);
    if (svc == null || !svc.isReady) {
      error = 'The backend is not ready.';
      notify();
      return;
    }
    scouting = true;
    error = null;
    beginRun('Scouting wiki…');
    notify();
    try {
      engine = await engineFor(svc, contextTokens: contextTokens, depth: depth);
      final result = await engine!.scout(worldName: nameController.text, premise: premiseController.text);
      takeShelf(result);
      status =
          '${proposed.length} cards from $catalogTitleCount pages'
          '${places.isNotEmpty ? ', ${places.length} places' : ''}'
          '${result.catalog.skipped > 0 ? ', skipped ${result.catalog.skipped}' : ''}'
          '${worldScoutPartsNote(parts: result.parts, partsCut: result.partsCut)}'
          '${worldScoutShelfNote(revised: result.revised, auditNotes: result.auditNotes)}';
      if (proposed.isEmpty) {
        error = result.failure ?? 'The scout returned no cards. Try a clearer premise, or another wiki.';
      } else {
        currentStep = 2;
      }
    } catch (e) {
      error = 'Scout failed: $e';
      debugPrint('[World] scout miss/fail reason=$e');
    } finally {
      finishRun();
      scouting = false;
      notify();
    }
  }

  Future<void> write({
    required LLMProvider llm,
    required CreatorState creator,
    required int contextTokens,
    WorldWikiDepth depth = kWorldWikiDepthDefault,
  }) async {
    if (!toolsReady) {
      error = worldFromWikiToolsCopy(toolsGate);
      notify();
      return;
    }
    final svc = llmFor(llm, creator);
    if (svc == null || !svc.isReady) {
      error = 'The backend is not ready.';
      notify();
      return;
    }
    final picked = signedCards;
    if (picked.isEmpty) {
      error = 'Sign at least one card.';
      notify();
      return;
    }
    extraLore = await _extractFiles();
    writing = true;
    error = null;
    beginRun('Writing 0/${picked.length}');
    currentStep = 3;
    notify();
    try {
      engine = await engineFor(svc, contextTokens: contextTokens, depth: depth);
      final t = await engine!.writeTree(
        picked,
        places: places,
        worldName: nameController.text,
        premise: premiseController.text,
        extraLore: extraLore,
        climateEnabled: climateEnabled,
        climatePlaces: Set<String>.from(placeClimate),
      );
      if (engine!.aborted) {
        entries = [];
        tree = null;
        status = 'Stopped.';
      } else {
        tree = t;
        entries = t.root.entries.followedBy([for (final p in t.places) ...p.entries]).toList();
        if (descController.text.trim().isEmpty) {
          descController.text = t.root.description.isNotEmpty ? t.root.description : premiseController.text.trim();
        }
        currentStep = 4;
      }
    } catch (e) {
      error = 'Write failed: $e';
      debugPrint('[World] write miss/fail reason=$e');
    } finally {
      finishRun();
      writing = false;
      notify();
    }
  }

  World previewWorld() => characterPick.stamp(_previewRoot(), active: wizardSource.isCharacter);

  World _previewRoot() {
    final t = tree;
    if (t == null || t.isFlat) {
      return worldFromWikiDraft(
        name: nameController.text,
        description: descController.text,
        entries: entries,
        climateEnabled: climateEnabled,
        biome: engine?.biome,
      );
    }
    return worldFromWikiDraft(
      name: nameController.text,
      description: descController.text,
      entries: t.root.entries,
      climateEnabled: climateEnabled,
      biome: t.root.biome,
    );
  }

  List<World> previewTreeWorlds() {
    final t = tree;
    if (t == null || t.isFlat) return [previewWorld()];
    return [
      previewWorld(),
      for (final p in t.places)
        worldFromWikiDraft(
          name: p.name,
          description: p.description,
          entries: p.entries,
          climateEnabled: p.hasClimate,
          biome: p.biome,
        ),
    ];
  }

  final startPick = WorldStartPick();

  List<String> get writtenPlaceNames => [for (final p in tree?.places ?? const <WorldPlaceWrite>[]) p.name];

  Future<bool> save(WorldRepository repo) async {
    if (!canSave) {
      error = startPick.problem(writtenPlaceNames) ?? 'Write a signed shelf first.';
      notify();
      return false;
    }
    final why = await mintWorldFromWiki(
      repo,
      root: previewWorld(),
      tree: tree,
      start: startPick,
      placeWorld: (p, parentId) => worldFromWikiDraft(
        name: p.name,
        description: p.description,
        entries: p.entries,
        climateEnabled: p.hasClimate,
        biome: p.biome,
        parentWorldId: parentId,
      ),
    );
    if (why == null) return true;
    error = why;
    notify();
    return false;
  }

  Future<String> _extractFiles() async {
    if (loreFiles.isEmpty) return '';
    try {
      final raw = await LoreExtractionService.extractAll(urls: const [], files: loreFiles);
      if (raw.length <= 4000) return raw;
      return raw.substring(0, 4000);
    } catch (e) {
      debugPrint('[World] lore files miss/fail reason=$e');
      return '';
    }
  }
}

String worldCatalogCountCopy({required int titles, required int? articles, required bool ranked}) {
  if (titles <= 0) return '';
  if (ranked && articles != null && articles > titles) {
    return ' (top $titles of ${worldWikiThousands(articles)} pages by links).';
  }
  return ' ($titles index pages).';
}

String worldWikiThousands(int n) {
  final s = n.toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
    buf.write(s[i]);
  }
  return buf.toString();
}
