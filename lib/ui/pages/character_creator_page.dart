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

import '../dialogs/desktop_voice_selection.dart';
import '../../models/zonos_accent.dart';

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:front_porch_ai/providers/app_state.dart';
import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/ui/theme/studio_colors.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';
import 'package:front_porch_ai/ui/character_creator/character_creator.dart';
import 'package:front_porch_ai/ui/character_creator/steps/steps.dart';
import 'package:front_porch_ai/ui/character_creator/widgets/widgets.dart';
import 'package:front_porch_ai/services/chargen/chargen.dart';
import 'package:front_porch_ai/services/character_store/character_editor_write.dart';
import 'package:front_porch_ai/services/services.dart';

class CharacterCreatorPage extends StatefulWidget {
  const CharacterCreatorPage({super.key, this.seed});

  final PersonaCharacterSeed? seed;

  @override
  State<CharacterCreatorPage> createState() => _CharacterCreatorPageState();
}

class _CharacterCreatorPageState extends State<CharacterCreatorPage> {
  late final CreatorState creatorState = CreatorState();

  bool _saved = false;
  bool _saving = false;
  bool _changingVoice = false;
  CreatorReviewVoice get _voice => creatorState.reviewVoice;
  final _voiceOpenerFocus = FocusNode();
  final _clearVoiceFocus = FocusNode();

  Future<bool> _selectVoice({DesktopVoiceSelection? value, String? existingVoice, bool fromClear = false}) async {
    if (_saving || _changingVoice) {
      value?.discard();
      return false;
    }
    final baseline = creatorState.generatedCard?.ttsVoice ?? '';
    setState(() => _changingVoice = true);
    final previous = _voice.pending;
    final released = previous == null || await confirmPendingVoiceRelease(context, previous);
    if (!mounted || !released) value?.discard();
    if (!mounted) return false;
    setState(() {
      _changingVoice = false;
      if (released) {
        _voice.pending = value;
        _voice.pendingBaseline = value == null ? null : baseline;
        if (existingVoice != null) {
          _voice.baseline = baseline;
          _voice.selected = existingVoice;
        }
      }
    });
    if (fromClear) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) (released ? _voiceOpenerFocus : _clearVoiceFocus).requestFocus();
      });
    }
    return released;
  }

  void _onCreatorStateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    final seed = widget.seed;
    if (seed != null) {
      creatorState.applyPersonaSeed(seed);
    } else {
      creatorState.loadSavedState();
    }
    creatorState.addListener(_onCreatorStateChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        final storage = Provider.of<StorageService>(context, listen: false);
        creatorState.seedRealismFromPorchLife(storage);
        creatorState.templates.library = ChargenTemplateLibrary.under(storage.rootPath);
        creatorState.templates.refresh();
        creatorState.scanLocalModels(storage);
        creatorState.scanLocalPresets(storage);
        creatorState.initLocalSettingsControllers(storage);
        final modelManager = Provider.of<ModelManager>(context, listen: false);
        modelManager.refreshModels();
        if (creatorState.selectedLocalModelPath.isEmpty &&
            storage.backendSettings.lastUsedModelPath != null &&
            storage.backendSettings.lastUsedModelPath!.isNotEmpty) {
          creatorState.selectedLocalModelPath = storage.backendSettings.lastUsedModelPath!;
          creatorState.notify();
        }

        final llm = Provider.of<LLMProvider>(context, listen: false);
        if (!llm.hasManagedProcess) {
          creatorState.loadAvailableModels(llm);
        }
      } catch (_) {
        /* no-op */
      }
    });
  }

  @override
  void dispose() {
    _voiceOpenerFocus.dispose();
    _clearVoiceFocus.dispose();
    creatorState.removeListener(_onCreatorStateChanged);
    creatorState.disposeControllers();
    super.dispose();
  }

  Future<void> _confirmReset() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          spacing: 10,
          children: [
            Icon(Icons.note_add_outlined, size: 22, color: StudioColors.amberOf(ctx)),
            const Text('Start Over?'),
          ],
        ),
        content: const Text('This will clear every field and generated data. This cannot be undone.'),
        actions: [
          SizedBox(
            height: 44,
            child: TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              style: TextButton.styleFrom(foregroundColor: StudioColors.proseOf(ctx)),
              child: const Text('Cancel'),
            ),
          ),
          SizedBox(
            height: 44,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: StudioColors.badOf(ctx),
                foregroundColor: StudioColors.amberInkOf(ctx),
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Clear Everything', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted && await _selectVoice() && mounted) {
      creatorState.resetAllFields();
    }
  }

  Future<void> _saveAndFinish() async {
    final repo = Provider.of<CharacterRepository>(context, listen: false);
    final storage = Provider.of<StorageService>(context, listen: false);
    final appState = Provider.of<AppState>(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final name = creatorState.generatedCard?.name ?? 'Character';

    if (_saving || _changingVoice) return;
    setState(() => _saving = true);
    late final bool ok;
    try {
      ok = await serializeCharacterEditorWrite(creatorState, () => _commitReview(repo, storage));
      if (ok && mounted) setState(() => _voice.pending = null);
      if (!ok && await _resolveVoiceConflict(repo)) return;
    } catch (error) {
      if (await _resolveVoiceConflict(repo)) return;
      if (mounted) messenger.showSnackBar(SnackBar(content: Text('Failed to save voice: $error')));
      return;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (!mounted) return;
    if (ok) {
      messenger.showSnackBar(characterCreatedSnackBar(context, name));
      _saved = true;
      if (appState.selectedIndex != 0 && await UnsavedChanges.instance.confirmLeave(context)) {
        appState.setIndex(0);
      }
      navigator.pop();
    } else {
      messenger.showSnackBar(
        SnackBar(
          content: Text(creatorState.engineError ?? 'Failed to save character.', style: TextStyle(color: StudioColors.amberInkOf(context))),
          backgroundColor: StudioColors.badOf(context),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<bool> _resolveVoiceConflict(CharacterRepository repo) async {
    final card = creatorState.generatedCard;
    final id = card?.dbId;
    final expected = _voice.pendingBaseline ?? _voice.baseline;
    if (card == null || id == null || (expected == null && _voice.accent == null) || !mounted) return false;
    CharacterCard? active;
    try {
      active = await repo.getActiveCharacterCardById(id);
    } catch (_) {
      return false; // Keep the original Save error if the lookup also failed.
    }
    if (!mounted || active == null) return false;
    if (_voice.accent != null && active.zonosAccent != _voice.accent!.baseline && active.zonosAccent != _voice.accent!.value) {
      setState(() {
        card.zonosAccent = active!.zonosAccent;
        _voice.accent = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('The saved accent changed. Review it, then choose your accent again.')));
      return true;
    }
    if (expected == null || (active.ttsVoice ?? '') == expected) return false;
    final current = active.ttsVoice ?? '';
    final voices = context.read<TtsService?>()?.characterVoices ?? [];
    String label(String id) => id.isEmpty ? 'Global voice' : CharacterVoicePicker.labelFor(id, voices);
    final choice = _voice.pending?.name ?? label(_voice.selected ?? '');
    final reapply = await showVoiceConflict(context, saved: label(current), choice: choice);
    if (!mounted || reapply == null) return true;
    final pending = _voice.pending;
    if (!reapply && pending != null && !await confirmPendingVoiceRelease(context, pending)) return true;
    if (!mounted) return true;
    setState(() {
      card.ttsVoice = current.isEmpty ? null : current;
      if (!reapply || pending != null) _voice.selected = null;
      _voice.baseline = _voice.selected == null ? null : current;
      if (!reapply) _voice.pending = null;
      _voice.pendingBaseline = _voice.pending == null ? null : current;
    });
    return true;
  }

  Future<CharacterCard?> _ensurePortraitCardSaved() async {
    if (!mounted || _saved || (_saving && !holdsCharacterEditorWrite(creatorState))) return null;
    final repo = context.read<CharacterRepository>();
    final storage = context.read<StorageService>();
    return serializeCharacterEditorWrite(creatorState, () async {
      final pending = _voice.pending;
      if (creatorState.generatedCard?.dbId == null &&
          pending != null &&
          await pending.tts.voiceCreation.isFirstSaveAwaitingActivation('desktop', pending.choice)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Retry Save & Finish or clear the pending voice before adding a portrait.')));
        }
        return null;
      }
      return creatorState.saveCharacterForPortrait(repo: repo, storage: storage);
    });
  }

  Future<bool> _serializePortraitWrite(Future<bool> Function() write) async {
    if (!mounted || _saving || _saved) return false;
    return serializeCharacterEditorWrite(creatorState, write);
  }

  Future<bool> _commitReview(CharacterRepository repo, StorageService storage) async {
    final pending = _voice.pending;
    final voiceService = context.read<TtsService?>();
    final original = creatorState.generatedCard;
    if (original == null) return false;
    final card = creatorState.prepareCharacterForSave(original, detach: true);
    final accent = _voice.accent;
    if (accent != null) card.zonosAccent = accent.value;
    final accentEdit = accent == null ? null : (baseline: accent.baseline);
    final id = card.dbId;
    final portrait = id == null ? await readOptionalEditorPortrait(creatorState.portraitSourcePath) : null;
    if (pending == null) {
      return DesktopVoiceSelection.saveExisting(
        voiceService,
        _voice.selected,
        _voice.baseline,
        () => creatorState.saveCharacter(
          repo: repo,
          storage: storage,
          prepared: card,
          portraitBytes: portrait,
          voiceOverride: _voice.selected,
          voiceBaseline: _voice.baseline,
          accentEdit: accentEdit,
        ),
      );
    }
    final fields = card.toJson();
    final extensions = fields['extensions'] as Map<String, dynamic>?;
    final frontPorch = extensions?['front_porch'] as Map<String, dynamic>?;
    final realism = frontPorch?['realism_engine'] as Map<String, dynamic>?;
    realism?.remove('stable_id');
    CharacterCard committed = card;
    Future<bool> commit() => pending.save(
      (voice) =>
          creatorState.saveCharacter(repo: repo, storage: storage, voiceOverride: voice, prepared: card, portraitBytes: portrait, accentEdit: accentEdit),
      saved: (ok) => ok,
      replay: (receipt) async {
        final replayed = await repo.getActiveCharacterCardById(receipt.id);
        if (replayed == null) return false;
        if (id != null) {
          // A prior update succeeded. Preserve any newer edits for a guarded
          // save with the existing recording instead of replaying its receipt.
          _voice.pending = null;
          _voice.pendingBaseline = null;
          _voice.selected = receipt.voice;
          _voice.baseline = receipt.voice;
          throw StateError('The voice was saved earlier. Review your changes and choose Save & Finish again.');
        }
        committed = replayed;
        return true;
      },
      expectedVoice: id == null ? null : _voice.pendingBaseline ?? card.ttsVoice ?? '',
      target: id == null ? null : 'character:$id',
      createIntent: id == null ? jsonEncode(['ai-creator', fields, portrait == null ? null : sha256.convert(portrait).toString()]) : null,
    );
    final saved = id == null ? await commit() : await serializeCharacterEditorWrite('character:$id', commit);
    if (saved) {
      original
        ..dbId = committed.dbId
        ..imagePath = committed.imagePath
        ..ttsVoice = committed.ttsVoice;
    }
    return saved;
  }

  static const _stepLabels = ['Setup', 'Mode', 'Configure', 'Generate', 'Profile', 'Greetings', 'Realism', 'Review'];

  static const _lastStep = 7;

  void _next() {
    final step = creatorState.currentStep;
    if (step == 4 && !creatorState.profile.completed) {
      creatorState.continueGeneration(llmProvider: Provider.of<LLMProvider>(context, listen: false));
      return;
    }
    if (step == 2) {
      creatorState.generateFromMode(
        llmProvider: Provider.of<LLMProvider>(context, listen: false),
        storage: Provider.of<StorageService>(context, listen: false),
        personaService: Provider.of<UserPersonaService>(context, listen: false),
      );
      return;
    }
    if (step == _lastStep) {
      _saveAndFinish();
      return;
    }
    creatorState.currentStep = step + 1;
  }

  Widget _navBar() {
    final step = creatorState.currentStep;
    final busy = _saving || _changingVoice || creatorState.isGenerating || creatorState.greetings.busy || creatorState.profile.busy;
    return CreatorNavBar(
      busy: busy,
      showBack: step > 0,
      onBack: () => creatorState.currentStep = step - 1,
      onNext: _next,
      nextLabel: _saving ? 'Saving character…' : (step < _lastStep ? 'Next: ${_stepLabels[step + 1]}' : 'Save & Finish'),
      isLast: step >= _lastStep,
    );
  }

  Widget _stepBody() => switch (creatorState.currentStep) {
    0 => SetupStep(state: creatorState),
    1 => ModeSelectStep(state: creatorState),
    2 => switch (creatorState.creatorMode) {
      CreatorMode.guided => GuidedConfigStep(state: creatorState),
      CreatorMode.quick => QuickConfigStep(state: creatorState),
      _ => AutomatedConfigStep(state: creatorState),
    },
    3 => GeneratingStep(state: creatorState),
    4 => ProfileStep(state: creatorState),
    5 => GreetingsStep(state: creatorState),
    6 => RealismStep(state: creatorState),
    _ => ReviewStep(
      state: creatorState,
      voice: _voice.selected,
      accent: _voice.accent == null ? creatorState.generatedCard?.zonosAccent : _voice.accent!.value,
      onAccentChanged: (value) => setState(() => _voice.accent = (value: value, baseline: creatorState.generatedCard?.zonosAccent)),
      pendingVoice: _voice.pending,
      onCreatedVoice: (value) => _selectVoice(value: value),
      onVoiceSelected: (voice) => _selectVoice(existingVoice: voice),
      onClearVoice: _saving || _changingVoice ? null : () => _selectVoice(fromClear: true),
      voiceOpenerFocus: _voiceOpenerFocus,
      clearVoiceFocus: _clearVoiceFocus,
      ensurePortraitCardSaved: _ensurePortraitCardSaved,
      serializePortraitWrite: _serializePortraitWrite,
    ),
  };

  @override
  Widget build(BuildContext context) => UnsavedChangesGuard(
    isDirty: () => !_saved && creatorState.generatedCard != null,
    child: CreatorTheme(child: Builder(builder: _scaffold)),
  );

  Widget _scaffold(BuildContext context) {
    final line = StudioColors.lineOf(context);
    return Scaffold(
      backgroundColor: StudioColors.bgOf(context),
      appBar: AppBar(
        toolbarHeight: 56,
        backgroundColor: StudioColors.sideOf(context),
        shape: Border(bottom: BorderSide(color: line)),
        automaticallyImplyLeading: false,
        titleSpacing: 16,
        title: Row(
          spacing: 14,
          children: [
            SizedBox.square(
              dimension: 40,
              child: IconButton(
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.arrow_back),
                color: StudioColors.proseOf(context),
                onPressed: creatorState.isGenerating || _saving ? null : () => Navigator.of(context).maybePop(),
              ),
            ),
            Icon(Icons.auto_awesome, color: StudioColors.amberOf(context), size: 22),
            Text(
              'AI Character Creator',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: StudioColors.inkOf(context)),
            ),
            const Spacer(),
            CreatorStepIndicator(labels: _stepLabels, current: creatorState.currentStep),
          ],
        ),
        actions: [
          if (!creatorState.isGenerating && !_saving)
            Padding(
              padding: const EdgeInsets.only(left: 10),
              child: Tooltip(
                message: 'Start a new character (clears all fields)',
                child: SizedBox.square(
                  dimension: 40,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.note_add_outlined, size: 22),
                    color: StudioColors.proseOf(context),
                    onPressed: _confirmReset,
                  ),
                ),
              ),
            ),
          const SizedBox(width: 16),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ExcludeFocus(
              excluding: _saving,
              child: AbsorbPointer(
                absorbing: _saving,
                child: AnimatedSwitcher(duration: const Duration(milliseconds: 300), child: _stepBody()),
              ),
            ),
          ),
          _navBar(),
        ],
      ),
    );
  }
}
