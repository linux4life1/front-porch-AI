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

import 'package:drift/drift.dart' as drift;
import 'package:front_porch_ai/database/database.dart' hide AvatarImage, World;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/entry/entry_door.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/chat/doors/turn/prompt_assembler.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/prompt_injection.dart';
import 'package:front_porch_ai/services/macro_resolver.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/user_persona_service.dart';
import 'package:front_porch_ai/services/world_repository.dart';

class PromptBlocks {
  PromptBlocks(this._a, this._d);

  final PromptAssembler _a;
  final PromptDeps _d;

  ChatSessionState get _session => _d.session;
  StorageService get _storageService => _d.services.storage;
  UserPersonaService get _userPersonaService => _d.services.personas;
  WorldRepository get _worldRepository => _d.services.worlds;
  SessionStore get _sessions => _d.doors.sessions();
  RealismGraph get _g => _d.doors.graph();
  GroupMemberSettings get _members => _d.doors.entry().members;
  GroupChat? get _activeGroup => _session.activeGroup;
  List<CharacterCard> get _groupCharacters => _session.groupCharacters;
  bool get _observerMode => _d.doors.entry().director.observerMode;
  bool get _realismEnabled => _d.doors.controls().realismEnabled;
  bool get _clockRunning => _d.doors.controls().clockRunning;
  String get _summary => _sessions.summary;
  String get _authorNote => _sessions.authorNote;
  set _authorNote(String v) => _sessions.authorNote = v;
  int get _authorNoteStrength => _sessions.authorNoteStrength;
  set _authorNoteStrength(int v) => _sessions.authorNoteStrength = v;
  Map<String, dynamic>? get _pendingRealismMetadata => _g.registers.pending;
  TimeService get _timeService => _g.time;
  RelationshipService get _relationshipService => _g.relationship;
  Map<String, GroupMemberRealism> get _groupRealism => _g.groups.members;
  PromiseDebtService get _promiseDebtService => _g.promiseDebt;
  ChatPlaceSlots get _chatPlaceSlots => _g.places.slots;
  GrowthDesk get _growthDesk => _g.growthDesk;
  LorebookTimedEffects get _loreTimedEffects => _g.lore.timedEffects;
  RealismStateInjection get _realismStateInjection => _g.realismStateInjection;
  String _getCharacterIdFromCard(CharacterCard c) => _session.characterIdFor(c);

  String groupSpeakerCard(CharacterCard speaker, {required String userName}) =>
      _buildGroupSpeakerCard(speaker, userName: userName);

  // Typing in the Author's Note box used to call setAuthorNote per keystroke:
  // a full session save (every message re-encoded) plus notifyListeners(),
  // which rebuilds every ChatTurnBuilder — the whole chat window. On X11
  // that repainted the window for every letter. The text path now updates
  // memory at once (prompt assembly reads it live) and defers the save and
  // the rebuild until typing pauses, then patches only the note columns.
  static const _authorNoteSaveDelay = Duration(milliseconds: 500);

  Timer? _authorNoteTimer;
  String? _scheduledAuthorNote;

  void setAuthorNote(String note, {int? strength}) {
    _cancelScheduledAuthorNote();
    _authorNote = note;
    if (strength != null) _authorNoteStrength = strength;
    _sessions.save();
    _d.notify();
  }

  /// Per-keystroke path for the desktop text field: memory now, save and
  /// rebuild once typing pauses. Rapid keystrokes coalesce into one commit.
  void setAuthorNoteText(String note) {
    _authorNote = note;
    _scheduledAuthorNote = note;
    _authorNoteTimer?.cancel();
    _authorNoteTimer = Timer(_authorNoteSaveDelay, _commitScheduledAuthorNote);
  }

  /// Commit a pending [setAuthorNoteText] right away (focus loss, dispose).
  /// No-op when nothing is waiting.
  void flushAuthorNote() {
    if (_authorNoteTimer == null) return;
    _authorNoteTimer!.cancel();
    _commitScheduledAuthorNote();
  }

  void _cancelScheduledAuthorNote() {
    _authorNoteTimer?.cancel();
    _authorNoteTimer = null;
    _scheduledAuthorNote = null;
  }

  void _commitScheduledAuthorNote() {
    _authorNoteTimer = null;
    final scheduled = _scheduledAuthorNote;
    _scheduledAuthorNote = null;
    // A session switch or an immediate setter replaced the value since it
    // was scheduled; writing the stale text would land it in the new chat.
    if (scheduled != null && _authorNote != scheduled) return;
    _persistAuthorNote();
    _d.notify();
  }

  // Only the three note columns: the full SessionSaver rewrites every
  // message, which is what made each keystroke queue another full rewrite.
  // No session row yet (typing before the first message) keeps the text in
  // memory; the first full save picks it up.
  void _persistAuthorNote() {
    final id = _session.currentSessionId;
    if (id == null) return;
    unawaited(
      _d.services.db().patchSession(
        SessionsCompanion(
          id: drift.Value(id),
          authorNote: drift.Value(_authorNote),
          authorNoteDepth: drift.Value(_authorNoteStrength),
          authorNoteEnabled: drift.Value(_sessions.authorNoteEnabled),
        ),
      ),
    );
  }

  void setAuthorNoteEnabled(bool on) {
    // Cancel, not flush: save() below reads the latest in-memory note.
    _cancelScheduledAuthorNote();
    _sessions.authorNoteEnabled = on;
    _sessions.save();
    _d.notify();
  }

  String authorNoteBlock() {
    if (_authorNote.isEmpty || !_sessions.authorNoteEnabled) return '';
    if (_authorNoteStrength <= 3) {
      return '[Author\'s Note (gentle suggestion): $_authorNote]\n';
    } else if (_authorNoteStrength <= 7) {
      return '[Author\'s Note: $_authorNote]\n';
    } else {
      return '[Author\'s Note (IMPORTANT — apply immediately): $_authorNote]\n';
    }
  }

  String groupAuthorNoteBlock(CharacterCard speaker) {
    final note = _members.getAuthorNoteForGroupCharacter(speaker);
    if (note.isEmpty) return '';
    final strength = _members.getAuthorNoteStrengthForGroupCharacter(speaker);
    final name = speaker.name;
    if (strength <= 3) {
      return "[Author's Note (gentle suggestion for $name): $note]\n";
    }
    if (strength <= 7) return "[Author's Note (for $name): $note]\n";
    return "[Author's Note (IMPORTANT for $name — apply immediately): $note]\n";
  }

  Future<String> userPersonaBlock(
    String userName, {
    bool guideAddress = true,
  }) async {
    final persona = _userPersonaService.persona;
    final personaText = persona.persona.trim();
    final safeUserName = userName.replaceAll(RegExp(r'[\n\r"]'), ' ').trim();

    final buf = StringBuffer();
    if (personaText.isNotEmpty) {
      final safePersonaText = personaText
          .replaceAll(RegExp(r'[\n\r"]'), ' ')
          .trim();
      buf.writeln("$safeUserName's Persona: $safePersonaText");
    } else if (guideAddress) {
      buf.writeln('$safeUserName is the human you are talking with.');
    }
    if (guideAddress) {
      buf.writeln(
        'Always refer to $safeUserName by name; never substitute a generic '
        'descriptor like "the boy", "the girl", or "the user".',
      );
    }
    if (buf.isNotEmpty) buf.writeln();
    return buf.toString();
  }

  String timeSkipAnchorBlock() {
    if (!_clockRunning) return '';
    final meta = _pendingRealismMetadata;
    final pending =
        (meta?[kSkipMinutesMeta] ?? meta?[kLongSkipMinutesMeta]) as num?;
    return buildTimeSkipAnchor(
      latestLongSkip(
        messages: _session.messages,
        clock: _timeService.clock,
        pendingMinutes: pending?.toInt(),
      ),
    );
  }

  TimeSkipBridgeContext timeSkipBridgeContext() {
    final cast = _activeGroup != null
        ? _groupCharacters.toList()
        : [?_session.activeCharacter];
    final user = _userPersonaService.persona.name;
    String tone(CharacterCard c) {
      if (!_realismEnabled) return '';
      final tier = _activeGroup != null
          ? _groupRealism[_getCharacterIdFromCard(c)]?.longTermTier
          : _relationshipService.longTermTier;
      if (tier == null) return '';
      return 'with $user: ${RelationshipService.longTermTierLabel(tier)}';
    }

    final sessionId = _session.currentSessionId;
    // A shared bridge has no individual witness. Keep personal debts
    // in the owner's scoped prompt instead.
    final threads = <String>[
      if (sessionId != null && (_activeGroup == null || !_d.doors.cast().memory.needsView))
        for (final c in cast)
          for (final p
              in _promiseDebtService.cachedOpen(
                    sessionId,
                    _getCharacterIdFromCard(c),
                  ) ??
                  const <OpenPromise>[])
            p.party == 'user'
                ? '$user promised ${c.name}: ${p.text}'
                : '${c.name} promised $user: ${p.text}',
    ];
    final primaryId = _chatPlaceSlots.primaryId;
    final world = primaryId == null
        ? null
        : _worldRepository.resolveWorld(primaryId);
    final place = world == null
        ? ''
        : clipGuestCite('${world.name}. ${world.description}', max: 240);
    return TimeSkipBridgeContext(
      castNotes: [for (final c in cast) bridgeCastNote(c, tone: tone(c))],
      place: place,
      recap: _storageService.memorySettings.journalEnabled ? _summary : '',
      openThreads: threads.take(4).toList(),
    );
  }

  MacroContext macroContext(
    CharacterCard speaking, {
    String? scenario,
    BotCardSnapshot? bot,
    bool preview = false,
    bool Function(String? sourceMessageIdsJson)? citationsVisible,
  }) {
    if (_a.scenarioFor(speaking) case final scene?) {
      return MacroContext(
        userName: _userPersonaService.persona.name,
        characterName: speaking.name,
        description: scene.description,
        personality: scene.personality,
        scenario: scenario ?? scene.setting,
      );
    }
    ChatMessage? lastUser;
    ChatMessage? lastChar;
    final transcript = _g.turnTranscript ?? _session.messages.where((m) => !m.isPrivateCutaway).toList();
    for (final m in transcript.reversed) {
      if (m.characterId == '__director__') continue;
      lastUser ??= m.isUser ? m : null;
      lastChar ??= !m.isUser ? m : null;
      if (lastUser != null && lastChar != null) break;
    }
    // Preview writes are visible to later macros in this expansion only.
    final locals = preview
        ? Map.of(_loreTimedEffects.localMacroVars)
        : _loreTimedEffects.localMacroVars;
    final settings = _storageService.lorebookSettings;
    final previewGlobals = <String, String>{};
    final macroScenario =
        bot != null && (scenario == null || scenario.trim().isEmpty)
        ? bot.scope
        : scenario ?? speaking.scenario;
    return MacroContext(
      userName: _userPersonaService.persona.name,
      characterName: speaking.name,
      chatId: _session.currentSessionId,
      characterId: speaking.dbId,
      description: bot?.description ?? speaking.description,
      personality:
          bot?.personality ??
          _growthDesk.effectivePersonality(
            speaking,
            citationsVisible: citationsVisible,
          ),
      scenario: macroScenario,
      userPersona: _userPersonaService.persona.persona,
      groupMemberNames: _activeGroup != null
          ? [for (final c in _groupCharacters) c.name]
          : null,
      lastMessage: transcript.isNotEmpty
          ? transcript.last.displayText
          : null,
      lastUserMessage: lastUser?.displayText,
      lastCharMessage: lastChar?.displayText,
      idleDuration: _a.lastUserMessageAt == null
          ? null
          : DateTime.now().difference(_a.lastUserMessageAt!),
      getLocalVar: (name) => locals[name],
      setLocalVar: (name, value) => locals[name] = value,
      getGlobalVar: (name) =>
          previewGlobals[name] ?? settings.getGlobalMacroVar(name),
      setGlobalVar: preview
          ? (name, value) => previewGlobals[name] = value
          : settings.setGlobalMacroVar,
    );
  }

  String botSpeakerCard(CharacterCard speaker, BotCardSnapshot bot) {
    final group = _activeGroup;
    if (group == null) return bot.promptRole(speaker.name);
    final memberPrompt = _members
        .getSystemPromptForGroupCharacter(speaker)
        .trim();
    final groupPersonality = group.personality.trim();
    return [
      if (groupPersonality.isNotEmpty)
        "The group's personality: $groupPersonality",
      memberPrompt.isEmpty ? speaker.systemPrompt : memberPrompt,
      bot.promptRole(speaker.name),
    ].where((part) => part.trim().isNotEmpty).join('\n');
  }

  String botGroupPostHistory(CharacterCard speaker) => [
    _activeGroup?.postHistoryInstructions ?? '',
    speaker.postHistoryInstructions,
  ].where((part) => part.trim().isNotEmpty).join('\n');

  String realismStateInjection() =>
      _realismStateInjection.buildRealismStateInjection();

  String _buildGroupSpeakerCard(
    CharacterCard speaker, {
    required String userName,
  }) {
    final others = [
      for (final ch in _groupCharacters)
        if (ch.name != speaker.name) ch.name,
    ];
    final turnNote =
        (speaker.isLite ? buildLiteGroupTurnNote : buildSpeakerTurnNote)(
          speakerName: speaker.name,
          otherMemberNames: others,
          userName: userName,
          observerMode: _observerMode,
        );
    final macros = MacroContext(
      userName: userName,
      characterName: speaker.name,
    );
    String resolve(String text, String section) =>
        text.isEmpty ? text : _a.macros.resolve(text, macros, section: section);
    final groupCharPrompt = _members
        .getSystemPromptForGroupCharacter(speaker)
        .trim();
    final group = _activeGroup;
    final groupPersonality = resolve(
      (group?.personality ?? '').trim(),
      'personality',
    );
    final groupPostHistory = resolve(
      group?.postHistoryInstructions ?? '',
      'postHistory',
    );
    String joined(String a, String b) =>
        [a, b].where((t) => t.trim().isNotEmpty).join('\n');
    return buildGroupTurnCard(
      turnNote: turnNote,
      personaLine: joined(
        buildSpeakerPersonaLine(
          name: speaker.name,
          personality: _growthDesk.resolvedCardPersonality(speaker, userName),
        ),
        groupPersonality.isEmpty
            ? ''
            : "The group's personality: $groupPersonality",
      ),
      examplesBlock: buildSpeakerExamplesBlock(
        name: speaker.name,
        examples: resolve(speaker.mesExample, 'mesExample'),
      ),
      instructionsBlock: buildSpeakerInstructionsBlock(
        name: speaker.name,
        instructions: groupCharPrompt.isNotEmpty
            ? groupCharPrompt
            : speaker.systemPrompt,
        postHistory: joined(
          groupPostHistory,
          resolve(speaker.postHistoryInstructions, 'postHistory'),
        ),
      ),
    );
  }
}
