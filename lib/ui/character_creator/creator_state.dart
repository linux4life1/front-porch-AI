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

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/models/zonos_accent.dart';
import 'package:front_porch_ai/ui/dialogs/desktop_voice_selection.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/character_creator/creator_greetings.dart';
import 'package:front_porch_ai/ui/character_creator/creator_interview.dart';
import 'package:front_porch_ai/ui/character_creator/creator_profile.dart';
import 'package:front_porch_ai/ui/character_creator/creator_state.models.dart';
import 'package:front_porch_ai/ui/character_creator/creator_state.prefs.dart';
import 'package:front_porch_ai/ui/character_creator/creator_state/creator_form_reset.dart';
import 'package:front_porch_ai/ui/character_creator/creator_templates.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';

enum CreatorMode { automated, guided, quick }

class CreatorState extends ChangeNotifier {
  int _currentStep = 0;
  int get currentStep => _currentStep;
  set currentStep(int value) {
    _currentStep = value;
    notifyListeners();
  }

  CreatorMode _creatorMode = CreatorMode.automated;
  CreatorMode get creatorMode => _creatorMode;
  set creatorMode(CreatorMode value) {
    _creatorMode = value;
    notifyListeners();
  }

  final nameController = TextEditingController();
  final conceptController = TextEditingController();
  final keywordsController = TextEditingController();
  final ageController = TextEditingController();
  final sexController = TextEditingController();
  final relationshipController = TextEditingController();
  String artStyle = 'Anime';
  String greetingLength = 'Medium (2-4 paragraphs)';
  int altGreetingCount = 2;
  Set<String> selectedTones = {'Neutral'};
  bool generateLorebook = true;
  Set<String> selectedLoreCategories = {};
  String loreDepth = 'Standard';
  bool includeDynamicMacros = false;

  String narrativePerspective = 'first';
  String narrativeTense = 'present';
  Set<String> selectedRelationships = {};
  String customRelationship = '';
  String selectedArchetype = '';
  bool nsfwEnabled = false;
  bool reasoningEnabled = false;
  String generationDetail = 'Standard';

  bool realismVerificationEnabled = false;
  int realismVerificationMaxReprocesses = 1;
  int realismVerificationStrictness = 3;
  bool realismNeedsDirectorAuthority = false;

  String race = '';
  final customRaceController = TextEditingController();
  String bodyType = '';
  String hairLength = '';
  String hairStyle = '';
  String skinTone = '';
  Set<String> notableFeatures = {};
  String absCore = '';
  String thighs = '';
  String hips = '';
  String shoulders = '';
  String waist = '';

  String chestSize = '';
  String buttSize = '';
  String experience = '';
  String dominance = '';
  Set<String> selectedKinks = {};
  final customKinksController = TextEditingController();
  String outfitVibe = '';

  String backstoryOrigin = '';
  String backstoryTone = '';
  String backstoryEra = '';
  final backstoryNotesController = TextEditingController();
  bool conceptGenerated = false;

  String selectedPersonaId = ''; // '' = None (blank slate)

  final quickScenarioController = TextEditingController();
  List<String> quickSelectedTones = ['Neutral'];
  int quickGreetingCount = 0;

  final guidedVisionController = TextEditingController();
  final guidedAppearanceController = TextEditingController();
  final guidedHairController = TextEditingController();
  final guidedFeaturesController = TextEditingController();
  final guidedRaceController = TextEditingController();
  final guidedPersonalityController = TextEditingController();
  final guidedSpeechController = TextEditingController();
  final guidedSecretController = TextEditingController();
  final guidedOriginController = TextEditingController();
  final guidedSettingController = TextEditingController();
  final guidedToneController = TextEditingController();
  final guidedRelDynamicController = TextEditingController();
  final guidedRelScenarioController = TextEditingController();
  final guidedNsfwBodyController = TextEditingController();
  final guidedNsfwExpController = TextEditingController();
  final guidedNsfwDomController = TextEditingController();
  final guidedNsfwKinksController = TextEditingController();
  final guidedNsfwClothingController = TextEditingController();
  final guidedNsfwPersonalityController = TextEditingController();

  final loreUrlsController = TextEditingController();
  List<PlatformFile> loreFiles = [];

  TextEditingController descController = TextEditingController();
  TextEditingController personalityController = TextEditingController();
  TextEditingController scenarioController = TextEditingController();

  TextEditingController firstMessageController = TextEditingController();
  final exampleDialogueController = TextEditingController();
  final systemPromptController = TextEditingController();
  List<TextEditingController> altGreetingControllers = [];
  List<GreetingRealismSeed?> greetingSeeds = [];
  final greetings = CreatorGreetings();
  final profile = CreatorProfile();
  final review = CreatorReview();
  final interview = CreatorInterview();

  late final templates = CreatorTemplates(notifyListeners, save: saveState);

  TextEditingController newGreetingBox([String text = '']) => StyledTextController(text: text, preset: StyledTextPreset.studioProse);

  void adoptProfileBoxes(String description, String personality, String scen) {
    final old = [descController, personalityController, scenarioController];
    descController = newGreetingBox(description);
    personalityController = newGreetingBox(personality);
    scenarioController = newGreetingBox(scen);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final c in old) {
        c.dispose();
      }
    });
  }

  String generationStatus = '';
  String generationPreview = '';
  bool isGenerating = false;
  double progress = 0.0;
  CharacterCard? generatedCard;
  CharacterCard? reviewBaseline;
  final reviewVoice = CreatorReviewVoice();

  // A profile is a new character. Finishing or revising that same profile
  // can also replace the card object, but must keep its staged selections.
  void adoptGeneratedProfile(CharacterCard card) {
    reviewVoice.reset();
    reviewBaseline = null;
    generatedCard = card;
  }

  String? imagePrompt;

  String? portraitSourcePath;
  Map<int, bool> lorebookEntryEnabled = {};

  bool quickNsfwEnabled = false;

  bool isExpandingNarrative = false;
  bool isRandomizing = false;
  double conceptGenProgress = 0.0;

  String? engineError;

  bool realismStepEnabled = false;
  bool porchLifeRealism = false;
  int realismShortTermBond = 0;
  int realismLongTermBond = 0;
  int realismTrustLevel = 0;
  int realismDayCount = 1;
  String realismTimeOfDay = 'morning';
  String? realismStoryStartDate;
  String? realismStoryStartTime;
  String realismEmotion = 'neutral';
  String realismEmotionIntensity = 'moderate';
  bool realismAfterglow = true; // the card's switch: how new chats start it
  bool realismChaosMode = false;
  bool realismNeedsSim = true;
  bool realismPocketsEnabled = true;
  bool realismEnjoysLowHygiene = false;

  List<String> realismAmbitions = const [];
  List<TraitKitEntry> realismTraitKit = const []; // kit — §4, boons-and-bogies
  bool? realismBoonsBogiesChoice; // null = no card choice (ruling 18)
  List<String> realismPlanLines = const [];

  String realismCurrentTask = '';
  String realismOccupation = '';
  String realismOccupationBrief = '';
  String realismBirthday = '';
  String realismHours = '';
  List<int>? realismWorkDays;

  List<String> realismLikes = const [];
  List<String> realismDislikes = const [];
  List<String> realismIntimateInto = const [];
  List<String> realismIntimateNotInto = const [];

  RecoveryProfile realismRecovery = const RecoveryProfile();

  List<String> realismWorn = const [];
  List<String> realismCarrying = const [];

  int needsBaselineHunger = 80;
  int needsBaselineBladder = 80;
  int needsBaselineEnergy = 80;
  int needsBaselineSocial = 80;
  int needsBaselineFun = 80;
  int needsBaselineHygiene = 80;
  int needsBaselineComfort = 80;
  String needsPace = 'normal';
  List<String> needsOff = const [];

  String selectedModelId = '';
  List availableModels = [];
  bool isLoadingModels = false;
  List<FileSystemEntity> localModels = [];
  String selectedLocalModelPath = '';
  bool isReloadingKobold = false;
  String koboldStatus = '';
  List<File> localPresets = [];
  bool extraSettingsExpanded = false;
  final gpuLayersController = TextEditingController();
  final contextSizeController = TextEditingController();
  CharacterGenService? activeGenService;

  CharacterGenService Function(LLMService llm) newGenService = CharacterGenService.new;

  static const generationDetailOptions = {
    'Brief': '1 short paragraph (80-150 words max)',
    'Standard': '2-3 paragraphs (200-400 words max)',
    'Detailed': '3-4 paragraphs (300-500 words max)',
    'Comprehensive': '4-5 paragraphs (500-700 words max)',
  };

  static const loreCategoryOptions = [
    'Locations',
    'NPCs/Allies',
    'Factions/Organizations',
    'Culture/Customs',
    'Abilities/Magic',
    'Flora/Fauna',
    'Items/Equipment',
    'History/Events',
    'Secrets/Hidden Lore',
  ];

  static const loreDepths = ['Light', 'Standard', 'Deep'];

  static const relationshipPresets = [
    'Stranger',
    'Childhood Friend',
    'Rival',
    'Best Friend',
    'Mentor',
    'Student',
    'Roommate',
    'Co-worker',
    'Sparring Partner',
    'Sibling',
    'Love Interest',
    'Secret Admirer',
    'Forbidden Romance',
    'FWB',
    'Ex-lover',
    'Arranged Marriage',
    'Fake Dating',
    'Bodyguard',
  ];

  static const nsfwRelationships = {'Love Interest', 'Secret Admirer', 'Forbidden Romance', 'FWB', 'Ex-lover', 'Arranged Marriage', 'Fake Dating', 'Bodyguard'};

  void setStep(int value) {
    _currentStep = value;
  }

  void notify() => notifyListeners();

  static const saveDelay = Duration(milliseconds: 500);
  Timer? _saveTimer;

  final _prefs = CreatorFormPrefs();
  late final _models = CreatorBackendModels(this);

  bool persistDraft = true;

  Future<void> saveState() {
    _saveTimer?.cancel();
    if (!persistDraft) return Future<void>.value();
    return _prefs.save(this);
  }

  void scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(saveDelay, saveState);
  }

  Future<void> loadSavedState() async {
    await _prefs.load(this, applyMode: (mode) => _creatorMode = mode);
    notifyListeners();
  }

  void resetAllFields() {
    _currentStep = 0;
    _creatorMode = CreatorMode.automated;
    reviewVoice.reset();
    clearCreatorForm(this);
    notifyListeners();
  }

  Future<void> clearSavedFormPrefsAfterSave() => persistDraft ? _prefs.clearAfterSave() : Future<void>.value();

  void abortGeneration() => _models.abortGeneration();

  Future<void> loadAvailableModels(LLMProvider llmProvider) => _models.loadAvailableModels(llmProvider);

  void scanLocalModels(StorageService storage) => _models.scanLocalModels(storage);

  void scanLocalPresets(StorageService storage) => _models.scanLocalPresets(storage);

  void initLocalSettingsControllers(StorageService storage) => _models.initLocalSettingsControllers(storage);

  void seedRealismFromPorchLife(StorageService storage) {
    porchLifeRealism = storage.realismSettings.realismDefault;
    realismStepEnabled = porchLifeRealism;
    notifyListeners();
  }

  Future<void> reloadKoboldWithModel(String modelPath, LLMProvider llmProvider, StorageService storage, BackendManager backendManager) =>
      _models.reloadKoboldWithModel(modelPath, llmProvider, storage, backendManager);

  void disposeControllers() {
    if (_saveTimer?.isActive ?? false) saveState();
    greetings.dispose();
    profile.dispose();
    reviewVoice.reset();
    review.dispose();
    interview.dispose();
    nameController.dispose();
    conceptController.dispose();
    keywordsController.dispose();
    ageController.dispose();
    sexController.dispose();
    relationshipController.dispose();
    descController.dispose();
    personalityController.dispose();
    scenarioController.dispose();
    firstMessageController.dispose();
    exampleDialogueController.dispose();
    systemPromptController.dispose();
    for (final c in altGreetingControllers) {
      c.dispose();
    }
    quickScenarioController.dispose();
    guidedVisionController.dispose();
    guidedAppearanceController.dispose();
    guidedHairController.dispose();
    guidedFeaturesController.dispose();
    guidedRaceController.dispose();
    guidedPersonalityController.dispose();
    guidedSpeechController.dispose();
    guidedSecretController.dispose();
    guidedOriginController.dispose();
    guidedSettingController.dispose();
    guidedToneController.dispose();
    guidedRelDynamicController.dispose();
    guidedRelScenarioController.dispose();
    guidedNsfwBodyController.dispose();
    guidedNsfwExpController.dispose();
    guidedNsfwDomController.dispose();
    guidedNsfwKinksController.dispose();
    guidedNsfwClothingController.dispose();
    guidedNsfwPersonalityController.dispose();
    gpuLayersController.dispose();
    contextSizeController.dispose();
    loreUrlsController.dispose();
    customRaceController.dispose();
    customKinksController.dispose();
    backstoryNotesController.dispose();
  }

  @override
  void dispose() {
    disposeControllers();
    super.dispose();
  }
}

class CreatorReviewVoice {
  DesktopVoiceSelection? pending;
  String? pendingBaseline;
  String? selected;
  String? baseline;
  ({ZonosAccent? value, ZonosAccent? baseline})? accent;

  void reset() {
    pending?.discard();
    pending = null;
    pendingBaseline = null;
    selected = null;
    baseline = null;
    accent = null;
  }
}
