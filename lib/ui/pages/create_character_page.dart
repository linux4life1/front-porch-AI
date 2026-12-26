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

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/pages/create_character_page/create_character_page.dart';
import 'package:front_porch_ai/ui/dialogs/desktop_voice_selection.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';
import 'package:front_porch_ai/providers/app_state.dart';

class CreateCharacterPage extends StatefulWidget {
  const CreateCharacterPage({super.key, this.seed});

  final PersonaCharacterSeed? seed;

  @override
  State<CreateCharacterPage> createState() => _CreateCharacterPageState();
}

class _CreateCharacterPageState extends State<CreateCharacterPage> {
  int _currentStep = 0;

  final _draft = CreateCharacterDraft();

  CharacterCard? _savedCard;
  bool _saving = false;

  bool _panelBusy = false;

  bool get _pushed => widget.seed != null;

  @override
  void initState() {
    super.initState();
    final seed = widget.seed;
    if (seed != null) _draft.applyPersonaSeed(seed);
    unawaited(_restorePendingVoice());
  }

  Future<void> _restorePendingVoice() async {
    final tts = context.read<TtsService?>();
    if (tts == null) return;
    try {
      final pending = await tts.voiceCreation.pendingSave('desktop', null);
      if (pending != null && mounted && _draft.pendingVoice == null) {
        setState(() => _draft.replacePendingVoice(DesktopVoiceSelection(tts, pending), restored: true));
      }
    } on Exception catch (error) {
      debugPrint('[CreateCharacter] Could not read the pending voice: $error');
    }
  }

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  void _onDraftChanged() {
    _draft.updateTokenEstimate();
    setState(() {});
  }

  void _goToStep(int step) {
    if (!_saving && !_draft.changingVoice) setState(() => _currentStep = step);
  }

  Future<void> _createAndAdvance() async {
    if (_saving || _draft.changingVoice) return;
    final name = _draft.nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Character name is required'), backgroundColor: StatusColors.alertFill, behavior: SnackBarBehavior.floating));
      return;
    }

    final saver = CreateCharacterSaver(
      repo: Provider.of<CharacterRepository>(context, listen: false),
      storage: Provider.of<StorageService>(context, listen: false),
    );

    setState(() => _saving = true);
    try {
      final card = await DesktopVoiceSelection.saveExisting(
        context.read<TtsService?>(),
        _draft.voiceForSave == null ? _draft.ttsVoice : null,
        null,
        () => saver.save(_draft, name),
        recordings: _draft.isScenario ? _draft.voiceCast.newRecordings() : const [],
      );
      if (mounted) {
        setState(() {
          _savedCard = card;
          _currentStep = 6;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to save character: $e'), backgroundColor: StatusColors.failFill, behavior: SnackBarBehavior.floating));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _finishAndClose() async {
    final name = _savedCard?.name ?? 'Character';
    ScaffoldMessenger.of(context).showSnackBar(characterCreatedSnackBar(context, name));
    final appState = Provider.of<AppState>(context, listen: false);
    if (_pushed) {
      final navigator = Navigator.of(context);
      if (appState.selectedIndex != 0 && await UnsavedChanges.instance.confirmLeave(context)) {
        appState.setIndex(0);
      }
      navigator.pop();
      return;
    }
    appState.setIndex(0);
    setState(() {
      _currentStep = 0;
      _savedCard = null;
      _panelBusy = false;
      _draft.reset();
    });
  }

  Widget _buildStep() {
    switch (_currentStep) {
      case 0:
        return FocusTraversalGroup(
          policy: WidgetOrderTraversalPolicy(),
          child: CreatorIdentityStep(key: const ValueKey('identity'), draft: _draft, onChanged: _onDraftChanged, onGoToStep: _goToStep),
        );
      case 1:
        return CreatorPersonalityStep(key: const ValueKey('personality'), draft: _draft, onGoToStep: _goToStep);
      case 2:
        return CreatorDialogueStep(key: const ValueKey('dialogue'), draft: _draft, onChanged: _onDraftChanged, onGoToStep: _goToStep);
      case 3:
        return CreatorLorebookStep(key: const ValueKey('lorebook'), draft: _draft, onChanged: _onDraftChanged, onGoToStep: _goToStep);
      case 4:
        return CreatorRealismStep(key: const ValueKey('realism'), draft: _draft, onChanged: _onDraftChanged, onGoToStep: _goToStep);
      case 5:
        return CreatorReviewStep(
          key: const ValueKey('review'),
          draft: _draft,
          onChanged: _onDraftChanged,
          onCreate: _createAndAdvance,
          onBackToEdit: () => _goToStep(0),
          saving: _saving,
        );
    }
    final card = _savedCard;
    if (card == null) return const SizedBox.shrink(); // unreachable guard
    return CreatorPortraitStep(
      key: const ValueKey('portrait-avatars'),
      card: card,
      description: card.description,
      existingPortraitPath: _draft.portraitSourcePath,
      panelBusy: _panelBusy,
      onBusyChanged: (busy) {
        if (mounted) setState(() => _panelBusy = busy);
      },
      onDone: _finishAndClose,
    );
  }

  @override
  Widget build(BuildContext context) {
    return UnsavedChangesGuard(isDirty: () => _savedCard == null && _draft.hasContent, child: _scaffold());
  }

  Future<void> _backToHome() async {
    final appState = Provider.of<AppState>(context, listen: false);
    if (!await UnsavedChanges.instance.confirmLeave(context)) return;
    appState.setIndex(0);
  }

  Widget _scaffold() {
    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: AppColors.surfaceOf(context),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: _saving || _draft.changingVoice ? null : (_pushed ? () => Navigator.of(context).maybePop() : _backToHome),
        ),
        title: Row(
          children: [
            Icon(Icons.person_add, color: AppColors.formAccentOf(context), size: 22),
            const SizedBox(width: 8),
            const Text('Create Character'),
            const Spacer(),
            CreatorStepIndicator(currentStep: _currentStep),
          ],
        ),
      ),
      body: Stack(
        children: [
          ExcludeFocus(
            excluding: _saving || _draft.changingVoice,
            child: AbsorbPointer(
              absorbing: _saving || _draft.changingVoice,
              child: AnimatedSwitcher(duration: const Duration(milliseconds: 300), child: _buildStep()),
            ),
          ),
          Positioned(
            right: 24,
            bottom: 24,
            child: ValueListenableBuilder<int>(
              valueListenable: _draft.tokenNotifier,
              builder: (context, tokens, child) => CreatorTokenBadge(estimatedTokens: tokens),
            ),
          ),
        ],
      ),
    );
  }
}
