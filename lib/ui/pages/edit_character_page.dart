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

import '../../services/character_store/character_editor_write.dart';
import '../../services/character_store/character_image_path.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:front_porch_ai/database/character_voice_receipts.dart';
import 'package:front_porch_ai/database/database.dart' show AppDatabase;
import 'package:front_porch_ai/ui/dialogs/desktop_voice_selection.dart' show DesktopVoiceSelection, showVoiceConflict, confirmPendingVoiceRelease;
import 'package:front_porch_ai/ui/widgets/widgets.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/models/zonos_accent.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/world_store/world_store.dart';
import 'package:front_porch_ai/ui/pages/edit_character_page/edit_character_page.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

class EditCharacterPage extends StatefulWidget {
  final CharacterCard character;

  final String saveLabel;

  final bool popWithCardOnSave;

  final Future<void> Function(CharacterCard saved)? onSaveOverride;

  final GroupMemberMode? member;

  final bool allowAvatarChange;

  final Future<void> Function(CharacterCard saved)? onSaved;

  const EditCharacterPage({
    super.key,
    required this.character,
    this.saveLabel = 'Save',
    this.popWithCardOnSave = false,
    this.onSaveOverride,
    this.member,
    this.allowAvatarChange = true,
    this.onSaved,
  });

  @override
  State<EditCharacterPage> createState() => _EditCharacterPageState();
}

class _EditCharacterPageState extends State<EditCharacterPage> with SingleTickerProviderStateMixin {
  late final EditCharacterDraft _draft;
  late final TabController _tabController;

  late GroupMemberValues? _values = widget.member?.values;
  bool get _valuesMoved => widget.member != null && _values != widget.member!.values;

  List<String> _inGroups = const [];

  @override
  void initState() {
    super.initState();
    _opened = detachedCharacterForEditorSave(widget.character);
    _expectedAccent = _opened.zonosAccent;
    _draft = EditCharacterDraft(widget.character, porchLifeNeedsDefault: _porchLifeNeedsDefault, worlds: _worldsOrNull());
    _tabController = TabController(length: 4, vsync: this);
    if (widget.member == null) unawaited(_loadGroups());
    unawaited(_restorePendingVoice());
  }

  String get _voiceTarget {
    final memberId = widget.member?.memberId;
    return memberId == null ? 'character:${widget.character.dbId ?? widget.character.imagePath}' : 'member:$memberId';
  }

  Future<void> _restorePendingVoice() async {
    final tts = context.read<TtsService?>();
    if (tts == null || (widget.member == null && widget.character.dbId == null)) return;
    try {
      final pending = await tts.voiceCreation.pendingSave('desktop', _voiceTarget);
      if (pending == null || !mounted || _draft.pendingVoice != null || _draft.ttsVoice != _draft.initialVoice) return;
      setState(() => _draft.replacePendingVoice(DesktopVoiceSelection(tts, pending, recoveryTarget: _voiceTarget), restored: true));
    } on Exception catch (error) {
      debugPrint('[CharacterEditor] Could not read the pending voice Save: $error');
    }
  }

  Future<void> _loadGroups() async {
    final AppDatabase db;
    try {
      db = liveDatabase(context);
    } on ProviderNotFoundException {
      return; // no database above (a golden): no groups to name
    }
    final names = await groupNamesOfCharacter(db, widget.character);
    if (mounted) setState(() => _inGroups = names);
  }

  WorldRepository? _worldsOrNull() {
    try {
      return Provider.of<WorldRepository>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }

  bool _porchLifeNeedsDefault() {
    try {
      return Provider.of<StorageService>(context, listen: false).realismSettings.needsSimDefault;
    } on ProviderNotFoundException {
      return true;
    }
  }

  @override
  void dispose() {
    _draft.dispose();
    _tabController.dispose();
    super.dispose();
  }

  void _rebuild() => setState(() {});

  List<LorebookEntry> get _loreEntries => _draft.loreEntries;

  late final _lore = EditorLorebookActions(
    context: () => context,
    mounted: () => mounted,
    entries: () => _loreEntries,
    changed: _rebuild,
    bookName: () => _draft.nameController.text,
    excludeCharacterName: widget.character.name,
  );

  bool _saving = false;

  late final CharacterCard _opened;
  ZonosAccent? _expectedAccent;
  bool _voiceResolved = false;

  Future<void> _resolveVoice(String current) async {
    final voices = context.read<TtsService?>()?.characterVoices ?? [];
    String label(String id) => id.isEmpty ? 'Global voice' : CharacterVoicePicker.labelFor(id, voices);
    final pending = _draft.pendingVoice;
    final reapply = await showVoiceConflict(context, saved: label(current), choice: pending?.name ?? label(_draft.ttsVoice), saveAction: widget.saveLabel);
    if (!mounted || reapply == null) return;
    if (!reapply && pending != null && !await confirmPendingVoiceRelease(context, pending)) return;
    if (!mounted) return;
    setState(() {
      _voiceResolved = true;
      _draft.initialVoice = current;
      if (!reapply || pending != null) _draft.ttsVoice = current;
      if (!reapply) _draft.replacePendingVoice(null, alreadyReleased: true);
    });
  }

  Future<bool> _resolveField(CardEditConflict conflict) async {
    // Review one collision at a time. Only that field's baseline advances.
    final text = <String, (TextEditingController, void Function(String))>{
      'name': (_draft.nameController, (v) => _opened.name = v),
      'title': (_draft.titleController, (v) => _opened.title = v),
      'description': (_draft.descriptionController, (v) => _opened.description = v),
      'personality': (_draft.personalityController, (v) => _opened.personality = v),
      'scenario': (_draft.scenarioController, (v) => _opened.scenario = v),
      'first_mes': (_draft.firstMessageController, (v) => _opened.firstMessage = v),
      'mes_example': (_draft.mesExampleController, (v) => _opened.mesExample = v),
      'system_prompt': (_draft.systemPromptController, (v) => _opened.systemPrompt = v),
      'post_history_instructions': (_draft.postHistoryController, (v) => _opened.postHistoryInstructions = v),
    }[conflict.field];
    final tags = conflict.field == 'tags';
    if (text == null && !tags) return false;
    final label = switch (conflict.field) {
      'first_mes' => 'opening message',
      'mes_example' => 'example conversations',
      'post_history_instructions' => 'post-history instructions',
      _ => conflict.field.replaceAll('_', ' '),
    };
    final reapply = await showVoiceConflict(
      context,
      field: label,
      saved: tags ? (conflict.saved as List<String>).map((tag) => '• $tag').join('\n') : conflict.saved as String,
      choice: tags ? _draft.tags.map((tag) => '• $tag').join('\n') : text!.$1.text,
      saveAction: widget.saveLabel,
    );
    if (!mounted || reapply == null) return true;
    setState(() {
      _voiceResolved = true;
      if (tags) {
        _opened.tags = List.of(conflict.saved as List<String>);
        if (!reapply) _draft.tags = List.of(_opened.tags);
      } else {
        final value = conflict.saved as String;
        text!.$2(value);
        if (!reapply) text.$1.text = value;
      }
    });
    return true;
  }

  Future<void> _saveCharacter() async {
    if (_saving || _draft.changingVoice) return;
    setState(() => _saving = true);
    var left = false;
    String? conflict;
    final kitBefore = List<TraitKitEntry>.of(widget.character.frontPorchExtensions?.traitKit ?? const []);
    ChatService? chat;
    try {
      chat = Provider.of<ChatService>(context, listen: false);
    } catch (_) {
      /* no-op */
    }
    try {
      final storage = Provider.of<StorageService>(context, listen: false);
      final repo = widget.onSaveOverride == null ? Provider.of<CharacterRepository>(context, listen: false) : null;
      final pending = _draft.pendingVoice;
      final voiceService = context.read<TtsService?>();
      final explicitVoice = pending != null || _draft.ttsVoice != _draft.initialVoice;
      final path = widget.character.imagePath;
      final privateRevision = path != null && storedCharacterImagePath(path).startsWith('$characterVoiceRevisionDirectory/');
      final memberId = widget.member?.memberId;
      final memberDb = memberId == null ? null : (AppDatabase.current ?? context.read<AppDatabase?>());
      final privateVoice = memberId != null && widget.character.ttsVoice?.startsWith('zonos-ref-') == true;
      final recordings = _draft.isScenario ? _draft.voiceCast.newRecordings(_opened.voiceCast) : const <String>{};
      // Even a stock voice, alias or opening correction saves the entire card.
      final persistedScenario = (repo != null || memberDb != null) && (_draft.isScenario || _opened.isScenarioCard);
      final guardedSave = persistedScenario || recordings.isNotEmpty || explicitVoice || _draft.touchedVoice || _voiceResolved || _draft.zonosAccentChanged;
      final character = guardedSave || privateRevision || memberDb != null || privateVoice
          ? detachedCharacterForEditorSave(widget.character)
          : widget.character;
      final writer = EditCharacterCardWriter(character: character, draft: _draft);
      final target = _voiceTarget;
      final values = _values;
      final stageValues = widget.member?.stageValues;
      var valuesSaved = false;
      CharacterCard? mergedDescription;
      final accepted = await serializeCharacterEditorWrite(target, () async {
        if (!mounted) return false;
        final id = character.dbId;
        final fresh = id == null || repo == null ? null : await repo.getActiveCharacterCardById(id, includeAvatars: true);
        final member = memberDb == null ? null : await (memberDb.select(memberDb.groupMembers)..where((row) => row.id.equals(memberId!))).getSingleOrNull();
        final currentVoice = member != null
            ? member.ttsVoice
            : fresh == null
            ? widget.character.ttsVoice
            : fresh.ttsVoice;
        final active = member == null ? fresh : GroupMember.fromRow(member).toCharacterCard(resolvedImagePath: character.imagePath ?? '');
        if (_draft.zonosAccentChanged && active != null && active.zonosAccent != _expectedAccent && active.zonosAccent != _draft.zonosAccent) {
          _voiceResolved = true;
          _expectedAccent = _draft.zonosAccent = active.zonosAccent;
          _draft.zonosAccentChanged = false;
          throw StateError('The saved accent changed. Review it, then choose your accent again.');
        }
        if (explicitVoice && (currentVoice ?? '') != _draft.initialVoice) {
          conflict = currentVoice ?? '';
          if (pending == null) return false;
        }

        Future<bool> persist(String? generated) async {
          if (!mounted) return false;
          final currentPath = fresh?.imagePath;
          if (!guardedSave &&
              currentPath != null &&
              path != null &&
              storedCharacterImagePath(currentPath).startsWith('$characterVoiceRevisionDirectory/') &&
              storedCharacterImagePath(currentPath) != storedCharacterImagePath(path)) {
            if (_draft.onlyDescriptionChanged && repo != null && fresh != null) {
              final merged = detachedCharacterForEditorSave(fresh)..description = _draft.descriptionController.text;
              await repo.updateCharacter(merged, expectedImagePath: currentPath);
              mergedDescription = merged;
              return true;
            }
            throw StateError('This character changed while the editor was open. Reopen the editor before saving.');
          }
          if (generated != null && (currentVoice ?? '') != _draft.initialVoice) {
            throw StateError('The saved voice changed. Reopen the editor before saving.');
          }
          if (fresh != null) {
            character.imagePath = fresh.imagePath;
          }
          writer.writeFields();
          writer.writeLorebook();
          if (active != null) {
            if (guardedSave) mergeConcurrentCardEdits(_opened, character, active);
            if (!_draft.zonosAccentChanged && character.zonosAccent != active.zonosAccent) character.zonosAccent = active.zonosAccent;
          }
          if (generated != null || !explicitVoice) character.ttsVoice = generated ?? currentVoice;
          if (repo == null) {
            Future<void> saveMember() async {
              if (generated == null) await writer.embedPng(storage);
              await widget.onSaveOverride!(character);
            }

            if (memberDb == null) {
              await saveMember();
            } else {
              final publish = await memberDb.transaction(() async {
                await memberDb.checkCharacterVoiceActivation(target, CharacterVoiceSave.current?.operation, lockWriter: true);
                final latest = await (memberDb.select(memberDb.groupMembers)..where((row) => row.id.equals(memberId!))).getSingleOrNull();
                if (member == null || member != latest) throw StateError('This group member changed during Save. Review the changes and try again.');
                final publish = _valuesMoved && values != null && stageValues != null ? await stageValues(values) : null;
                await saveMember();
                return publish;
              });
              publish?.call();
              valuesSaved = publish != null;
            }
          } else {
            await repo.updateCharacter(character, expectedCard: guardedSave ? fresh : null);
          }
          return true;
        }

        return DesktopVoiceSelection.saveExisting(
          pending?.tts ?? voiceService,
          pending == null ? _draft.ttsVoice : null,
          _draft.initialVoice,
          () => pending == null
              ? persist(null)
              : pending.save(
                  persist,
                  saved: (ok) => ok,
                  expectedVoice: _draft.initialVoice,
                  target: target,
                  replay: (receipt) {
                    if (!mounted) return false;
                    if (active == null) throw StateError('The saved character no longer exists.');
                    // Keep subsequent edits in the form. A receipt confirms the
                    // earlier assignment only, never changes made since then.
                    _draft.replacePendingVoice(null, alreadyReleased: true);
                    _draft.ttsVoice = receipt.voice;
                    _draft.initialVoice = receipt.voice;
                    _voiceResolved = true;
                    conflict = currentVoice == receipt.voice ? null : currentVoice ?? '';
                    if (conflict == null) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(const SnackBar(content: Text('The voice was saved earlier. Review your changes and save again.')));
                    }
                    return false;
                  },
                ),
          recordings: recordings,
        );
      });
      if (!accepted) {
        if (conflict case final change? when mounted) await _resolveVoice(change);
        return;
      }

      final savedCard = mergedDescription ?? character;
      final fullEdit = mergedDescription == null;
      if (repo != null && mounted) {
        final chatService = context.read<ChatService?>();
        chatService?.refreshActiveCharacterCard(savedCard);
        chatService?.refreshEnjoysLowHygieneFromActiveCharacter();
        if (fullEdit) await _backfillAddedWorlds(writer.addedWorlds);
      }

      _draft.replacePendingVoice(null);
      if (!valuesSaved && fullEdit && _valuesMoved && values != null) {
        await widget.member!.saveValues(values);
      }

      if (fullEdit && (widget.onSaveOverride == null || widget.member != null)) {
        await spreadNewKitEntries(chat, savedCard, kitBefore, groupMemberId: widget.member?.memberId);
      }

      if (widget.onSaved != null) {
        await widget.onSaved!(savedCard);
      }

      if (mounted) {
        left = true;
        if (widget.popWithCardOnSave) {
          Navigator.pop(context, savedCard);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(porchSnackBar(context, 'Character updated successfully!'));
          Navigator.pop(context);
        }
      }
    } catch (e) {
      if (conflict case final change? when mounted) {
        await _resolveVoice(change);
        return;
      }
      if (e is CardEditConflict && mounted && await _resolveField(e)) return;
      debugPrint('[EditCharacter] save failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error updating character: $e'), backgroundColor: AppColors.negativeAccentOf(context), behavior: SnackBarBehavior.floating),
        );
      }
    } finally {
      if (!left && mounted) setState(() => _saving = false);
    }
  }

  Future<void> _backfillAddedWorlds(({List<String> setting, List<String>? lore}) added) async {
    final charId = widget.character.dbId;
    if (added.setting.isEmpty && (added.lore?.isEmpty ?? true)) return;
    if (charId == null) return;
    try {
      final worlds = Provider.of<WorldRepository>(context, listen: false);
      final touched = await worlds.applyAddedCharacterWorldsToChats(characterId: charId, addedRefs: added.setting, addedLoreRefs: added.lore);
      if (touched.isNotEmpty && mounted) {
        final chatService = Provider.of<ChatService>(context, listen: false);
        if (touched.contains(chatService.currentSessionId)) {
          await chatService.refreshChatWorlds();
        }
      }
    } catch (_) {
      /* no-op */
    }
  }

  @override
  Widget build(BuildContext context) {
    return UnsavedChangesGuard(isDirty: () => _draft.isDirty || _valuesMoved, child: _scaffold());
  }

  Widget _scaffold() {
    final mode = widget.member;
    return EditCharacterScaffold(
      characterName: widget.character.name,
      saveLabel: _saving ? 'Saving…' : widget.saveLabel,
      popWithCardOnSave: widget.popWithCardOnSave,
      onSave: _saving || _draft.changingVoice ? null : _saveCharacter,
      tabController: _tabController,
      tokenNotifier: _draft.tokenNotifier,
      worldsLockedTooltip: mode == null ? null : kWorldsLockedTooltip,
      tabs: [
        AbsorbPointer(
          absorbing: _saving || _draft.changingVoice,
          child: EditCharacterDetailsTab(
            character: widget.character,
            draft: _draft,
            saveAction: widget.saveLabel,
            member: mode,
            memberValues: _values,
            onMemberValuesChanged: (v) => setState(() => _values = v),
            inGroups: _inGroups,
            onChanged: _rebuild,
          ),
        ),
        EditCharacterDialogueTab(draft: _draft, onChanged: _rebuild),
        EditCharacterLorebookTab(
          entries: _loreEntries,
          onImportFile: _lore.importFile,
          onExportFile: _lore.exportFile,
          onImportFromCharacter: _lore.importFromCharacter,
          onAddEntry: _lore.add,
          onEditEntry: _lore.edit,
          onRemoveEntry: _lore.remove,
          onChanged: _rebuild,
        ),
        EditCharacterWorldsTab(
          value: _draft.worldChoice,
          onChanged: (c) => setState(() => _draft.worldChoice = c),
          characterName: _draft.nameController.text,
          legacyWorldCount: characterNeedsWorldSplitNotice(widget.character) ? widget.character.worldNames.length : 0,
        ),
      ],
    );
  }
}
