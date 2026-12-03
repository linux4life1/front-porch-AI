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

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/services/image/image.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/image_prompt/image_prompt.dart';
import 'package:front_porch_ai/ui/pages/pages.dart';

import 'studio_shell/studio_shell.dart';
import 'studio_widgets.dart';

class ImageStudio extends StatefulWidget {
  final ImageGenMode mode;
  final String? customPrompt;
  final String? lastMessage;
  final String? characterName;
  final String? characterDescription;
  final String? characterPersonality; // signature compat only

  final List<({String name, String description, String? dbId})> groupCharacters;
  final String? scenario;
  final String? worldInfo;
  final String? personaName;
  final String? personaText;
  final List<String>? recentMessages;
  final LLMService? llmService;
  final void Function(String path)? onAccept;

  final Future<void> Function(Uint8List bytes, String prompt)? onSendToChat;

  final String? currentExpression;
  final String? timeOfDay;
  final String? lightingHint;
  final bool isGroupNonObserver;
  final String? currentSpeakerId;

  final String? characterDbId;

  final String? characterImagePath;

  final void Function(String characterDbId)? onExpressionsImported;

  final Future<bool> Function()? onChooseCharacter;

  const ImageStudio({
    super.key,
    required this.mode,
    this.customPrompt,
    this.lastMessage,
    this.characterName,
    this.characterDescription,
    this.characterPersonality,
    this.groupCharacters = const [],
    this.scenario,
    this.worldInfo,
    this.personaName,
    this.personaText,
    this.recentMessages,
    this.llmService,
    this.onAccept,
    this.onSendToChat,
    this.currentExpression,
    this.timeOfDay,
    this.lightingHint,
    this.isGroupNonObserver = false,
    this.currentSpeakerId,
    this.characterDbId,
    this.characterImagePath,
    this.onExpressionsImported,
    this.onChooseCharacter,
  });

  @override
  State<ImageStudio> createState() => _ImageStudioState();
}

class _ImageStudioState extends State<ImageStudio> {
  late String _selectedStyle;
  late String _paradigm;

  int _studioTab = 0;
  bool _batchOpened = false; // keeps the Prepare form once Batch was opened
  final _expressionsKey = GlobalKey<StudioExpressionTabState>();
  bool _allowClose = false;
  late final StudioSubject _subject = StudioSubject(widget.mode);
  late String _editablePrompt;
  Uint8List? _currentImageBytes;
  Uint8List? _lastStudioImage;
  String _error = '';
  final _deskStamp = StudioDeskStamp();
  bool _isCrafting = false;
  bool _isGenerating = false;
  bool _saving = false;

  Uint8List? _referenceImageBytes;

  final _recent = StudioRecentLink();

  late final ImagePromptBuilder _builder;
  StorageService? _storage;

  @override
  void initState() {
    super.initState();
    final storage = Provider.of<StorageService>(context, listen: false);
    _selectedStyle = storage.imageGenSettings.imageGenStyle;
    _paradigm = storage.imageGenSettings.imageGenPromptParadigm;
    _builder = ImagePromptBuilder(llmService: widget.llmService);
    _editablePrompt = '';
    _storage = storage..addListener(_followStyleSettings);
  }

  @override
  void dispose() {
    _storage?.removeListener(_followStyleSettings);
    _recent.dispose();
    super.dispose();
  }

  void _followStyleSettings() {
    final settings = _storage?.imageGenSettings;
    if (settings == null || !mounted) return;
    if (settings.imageGenStyle == _selectedStyle && settings.imageGenPromptParadigm == _paradigm) {
      return;
    }
    setState(() {
      _selectedStyle = settings.imageGenStyle;
      _paradigm = settings.imageGenPromptParadigm;
      _reapplyStyle();
    });
  }

  void _reapplyStyle() {
    if (_editablePrompt.trim().isEmpty) return;
    _editablePrompt = reapplyCurrentStyleSuffix(_editablePrompt, _selectedStyle, _paradigm, _builder);
  }

  void _updatePrompt(String text) => setState(() => _editablePrompt = text);

  bool get _isBusy => _isCrafting || _isGenerating || _saving;

  Future<void> _generate() async {
    if (context.read<ImageGenService>().isGenerating) return;
    final prompt = _editablePrompt.trim();
    if (prompt.isEmpty) {
      setState(() => _error = 'Write a prompt first.');
      return;
    }

    setState(() {
      _isGenerating = true;
      _error = '';
      _currentImageBytes = null;
    });

    final result = await generateStudioImage(
      Provider.of<ImageGenService>(context, listen: false),
      prompt: prompt,
      isPortrait: _subject.isPortrait, // portraits orient vertically
      referenceImage: _referenceImageBytes, // img2img on local backends
    );
    if (!mounted) return;
    final bytes = result.bytes;
    setState(() {
      _isGenerating = false;
      _currentImageBytes = bytes;
      _lastStudioImage = bytes ?? _lastStudioImage;
      if (bytes == null) _error = result.error;
    });
    if (bytes == null) return;
    await _recent.remember(context, bytes, prompt, onChanged: _refresh);
  }

  Future<void> _pickReferenceImage() async {
    final bytes = await pickStudioReference(context);
    if (bytes != null && mounted) setState(() => _referenceImageBytes = bytes);
  }

  Future<void> _variations() async {
    if (_currentImageBytes == null) return;
    final currentPrompt = _editablePrompt.trim();
    if (currentPrompt.isEmpty) return;
    final prevPrompt = _editablePrompt;
    setState(() => _editablePrompt = '$currentPrompt, variation');
    await _generate();
    if (mounted) setState(() => _editablePrompt = prevPrompt);
  }

  void _editAndRegen() => setState(() {
    _currentImageBytes = null;
    _error = '';
  });

  void _setSaving(bool saving) => setState(() => _saving = saving);

  void _refresh() => mounted ? setState(() {}) : null;

  Future<void> _save() async {
    final bytes = _currentImageBytes;
    if (bytes == null) return;
    await saveStudioImage(context, bytes, onSaving: _setSaving);
  }

  Future<void> _accept([Uint8List? bytesOverride]) async {
    final bytes = bytesOverride ?? _currentImageBytes;
    if (bytes == null) return;
    final path = await acceptStudioAvatar(
      context,
      bytes,
      characterName: widget.characterName ?? widget.personaName,
      forPersona: _subject.mode == ImageGenMode.userAvatar,
      onSaving: _setSaving,
    );
    if (path == null) return;
    widget.onAccept?.call(path);
    await _closeStudio();
  }

  Future<void> _saveToGallery([Uint8List? bytesOverride]) async {
    final bytes = bytesOverride ?? _currentImageBytes;
    final target = _lookTarget;
    if (bytes == null || target == null) return;
    final (dbId, name) = target;
    await saveStudioLook(
      context,
      bytes,
      dbId: dbId,
      name: name,
      onSaving: _setSaving,
      onSaved: (id) => widget.onExpressionsImported?.call(id),
    );
  }

  void _restoreRecent(StudioRecentEntry entry, Uint8List bytes) => setState(() {
    _editablePrompt = entry.prompt;
    _selectedStyle = restorableStyle(entry.style, _selectedStyle);
    _currentImageBytes = bytes;
    _lastStudioImage = bytes; // a reference or pack source too (#775)
    _recent.shown = entry;
    _error = '';
  });

  void _dropStaleError() {
    final settings = context.read<StorageService>().imageGenSettings;
    if (!_deskStamp.changed(settings) || _error.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _error.isNotEmpty) setState(() => _error = '');
    });
  }

  void _selectSubject(ImageGenMode mode) => setState(() {
    _subject.select(mode);
    _editablePrompt = '';
  });

  void _pickGroupSubject(int? index) {
    final members = widget.groupCharacters;
    if (index != null && (index < 0 || index >= members.length)) return;
    setState(() {
      _subject.pickGroup(index == null ? null : members[index]);
      _editablePrompt = '';
    });
  }

  String? get _packTargetDbId => _subject.packTargetDbId(widget.characterDbId);

  (String, String)? get _lookTarget => _subject.lookTarget(widget.characterDbId, widget.characterName);

  bool get _canSaveToGallery => _lookTarget != null;

  void _openExpressionPack() {
    final target = _packTargetDbId;
    final prompt = _editablePrompt;
    setState(() => _studioTab = 2);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _expressionsKey.currentState?.selectTarget(target, prompt: prompt);
      }
    });
  }

  Future<void> _craftWithLlmIfAvailable() => craftIntoPromptBox(
    context,
    widget,
    mode: _subject.mode,
    style: _selectedStyle,
    box: _editablePrompt,
    onStart: () => setState(() {
      _isCrafting = true;
      _error = '';
    }),
    onCrafted: (crafted) => setState(() {
      _editablePrompt = crafted;
      _isCrafting = false;
    }),
    onFailed: (message) => setState(() {
      _isCrafting = false;
      _error = message;
    }),
  );

  Future<void> _closeStudio() async {
    if (!await (_expressionsKey.currentState?.confirmClose() ?? Future.value(true)) || !mounted) {
      return;
    }
    setState(() => _allowClose = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    _dropStaleError();
    final genBusy = context.select<ImageGenService, bool>((s) => s.isGenerating);

    return PopScope(
      canPop: _allowClose || !(_expressionsKey.currentState?.hasPack ?? false),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeStudio();
      },
      child: StudioView(
        activeMode: _subject.mode,
        characterName: _subject.charName(widget.groupCharacters, widget.characterName),
        groupCharacters: widget.groupCharacters,
        groupShotActive: _subject.groupShot,
        onPickGroupMember: _pickGroupSubject,
        onPickGroupShot: () => _pickGroupSubject(null),
        onChooseCharacter: widget.onChooseCharacter == null
            ? null
            : () async {
                if (await widget.onChooseCharacter!() && mounted) {
                  _selectSubject(ImageGenMode.characterPortrait);
                }
              },
        prompt: _editablePrompt,
        referenceBytes: _referenceImageBytes,
        currentImageBytes: _currentImageBytes,
        error: _error,
        generating: _isGenerating,
        crafting: _isCrafting,
        saving: _saving,
        isBusy: _isBusy || genBusy,
        recentShelf: StudioRecentShelf(
          onRestore: _restoreRecent,
          selectedName: _recent.shown?.name,
          onEditPicture: (bytes) => setState(() {
            _studioTab = 1;
            _recent.editPicture.value = bytes;
          }),
        ),
        onKeep: _recent.shown == null ? null : () => _recent.toggleKeep(context, _refresh),
        kept: _recent.shown?.kept ?? false,
        shown: _recent.shown,
        onClose: _closeStudio,
        onSelectSubject: _selectSubject,
        onPickReference: _pickReferenceImage,
        onClearReference: () => setState(() => _referenceImageBytes = null),
        onUseLastAsReference: _lastStudioImage == null
            ? null
            : () => setState(() => _referenceImageBytes = _lastStudioImage),
        onPromptChanged: _updatePrompt,
        onCraftLlm: _craftWithLlmIfAvailable,
        onExpressionPack: _packTargetDbId == null ? null : _openExpressionPack,
        onGenerate: _generate,
        onSave: _save,
        onAccept: _accept,
        onVariations: _variations,
        onEditRegen: _editAndRegen,
        onSendToChat: widget.onSendToChat == null
            ? null
            : () => sendStudioImageToChat(context, widget.onSendToChat!, _currentImageBytes, _editablePrompt.trim()),
        onSaveToGallery: _canSaveToGallery ? _saveToGallery : null,
        showEdit: _studioTab == 1,
        workspaceIndex: _studioTab,
        draftBusy: _isBusy,
        expressionBody: StudioExpressionTab(
          key: _expressionsKey,
          initialCharacterId: _packTargetDbId,
          onCraftPrompt: (card, instruction) =>
              craftPackBasePrompt(context, widget, card, instruction, style: _selectedStyle),
          lastStudioImage: _lastStudioImage,
          onImported: widget.onExpressionsImported,
          onPackChanged: () => setState(() {}),
        ),
        batchBody: _batchOpened ? const ImageBatchesPage(embedded: true) : null,
        modeTabs: StudioModeTabs(
          selected: _studioTab,
          onChanged: (i) {
            if (i == 2) {
              _openExpressionPack();
            } else {
              setState(() {
                _studioTab = i;
                _batchOpened |= i == 3;
              });
            }
          },
        ),
        editBody: EditView(
          key: ValueKey(widget.characterImagePath),
          onResultImage: (bytes) => setState(() => _lastStudioImage = bytes),
          onSendToChat: widget.onSendToChat,
          onAcceptBytes: hasAcceptAction(_subject.mode) ? (bytes) => _accept(bytes) : null,
          onSaveToGalleryBytes: _canSaveToGallery ? (bytes) => _saveToGallery(bytes) : null,
          acceptLabel: getAcceptLabel(_subject.mode),
          initialSourcePath: widget.characterImagePath,
          incomingPicture: _recent.editPicture,
        ),
      ),
    );
  }
}
