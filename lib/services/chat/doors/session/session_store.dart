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

import 'package:front_porch_ai/database/database.dart' hide AvatarImage, World;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/avatar_gallery.dart';
import 'package:front_porch_ai/services/chat/chat.dart';

import '../../../storage/settings/tts_settings.dart';
import 'context_window.dart';
import 'group_session_config.dart';
import 'group_state_load.dart';
import 'new_chat.dart';
import 'new_chat_prep.dart';
import 'session_deps.dart';
import 'session_forker.dart';
import 'session_hydrator.dart';
import 'session_loader.dart';
import 'session_saver.dart';
import 'session_scalars.dart';
import 'session_seed.dart';
import 'today_sentence.dart';
import 'walk_back.dart';

export 'context_window.dart';
export 'group_session_config.dart';
export 'group_state_load.dart';
export 'new_chat.dart';
export 'new_chat_prep.dart';
export 'session_deps.dart';
export 'session_forker.dart';
export 'session_hydrator.dart';
export 'session_loader.dart';
export 'session_saver.dart';
export 'session_scalars.dart';
export 'session_seed.dart';
export 'today_sentence.dart';
export 'walk_back.dart';

class SessionStore {
  SessionStore(this._d) {
    today.addListener(_d.notify);
  }

  final SessionDeps _d;

  String summary = '';
  int summaryLastIndex = 0;

  String? recapBoundSessionId;

  bool recapClearArmed = false;

  bool summaryPaused = false;
  bool isSummaryGenerating = false;

  String authorNote = '';
  int authorNoteStrength = 4;

  bool authorNoteEnabled = true;

  ChatGenerationSettings genSettings = ChatGenerationSettings();

  ChatGenerationSettings freshGenerationSettings() {
    final session = _d.session;
    if (session.activeGroup == null) {
      return ChatGenerationSettings(
        soloBot: BotCardSnapshot.fromCard(session.activeCharacter),
        soloScenario: ScenarioCardSnapshot.fromCard(session.activeCharacter),
      );
    }
    return ChatGenerationSettings(
      groupBots: {
        for (final member in session.groupCharacters)
          session.characterIdFor(member): ?BotCardSnapshot.fromCard(member),
      },
      groupScenarios: {
        for (final member in session.groupCharacters)
          session.characterIdFor(member): ?ScenarioCardSnapshot.fromCard(
            member,
          ),
      },
    );
  }

  TtsSettings get voiceSettings => _d.services.storage.ttsSettings;
  ChatSessionState get voiceSession => _d.session;
  void notifyCastChanged() => _d.notify();

  ScenarioCardSnapshot? scenarioFor(CharacterCard? speaker) {
    if (speaker == null) return null;
    final session = _d.session;
    if (session.activeGroup == null) {
      return identical(session.activeCharacter, speaker)
          ? genSettings.soloScenario
          : null;
    }
    return genSettings.groupScenarios[session.characterIdFor(speaker)];
  }

  BotCardSnapshot? botFor(CharacterCard? speaker) {
    if (speaker == null) return null;
    final session = _d.session;
    if (session.activeGroup == null) {
      return identical(session.activeCharacter, speaker) ? genSettings.soloBot : null;
    }
    return genSettings.groupBots[session.characterIdFor(speaker)];
  }

  ChatThemeOverrides themeOverrides = ChatThemeOverrides();
  String? sessionName;
  String? sessionDescription;

  Map<String, String> selectedLooks = {};

  String? parentSessionId;
  int? forkIndex;

  final GroupSessionConfig groupConfig = GroupSessionConfig();

  bool isNewChat = false;
  bool isLoadingSession = false;

  int chatSwitches = 0;
  final Set<String> deletingSessionIds = {};
  final SessionHistoryWindow history = SessionHistoryWindow();
  Future<void> saveChain = Future.value();

  bool preserveSessionPersona = false;

  Duration absenceGap = Duration.zero;
  bool absenceAckPending = false;
  bool absenceAckConsumed = false;

  final TodaySentence today = TodaySentence();

  late final SessionSaver saver = SessionSaver(_d, this);
  late final SessionHydrator hydrator = SessionHydrator(_d, this);
  late final SessionScalars scalars = SessionScalars(_d, this);
  late final GroupStateLoad groupState = GroupStateLoad(_d, this);
  late final SessionLoader loader = SessionLoader(_d, this);
  late final SessionForker forker = SessionForker(_d, this);
  late final NewChatPrep prep = NewChatPrep(_d, this);
  late final NewChatOpener newChat = NewChatOpener(_d, this);
  late final SessionSeed seed = SessionSeed(_d, this);
  late final WalkBack walk = WalkBack(_d);
  late final ContextWindow window = ContextWindow(_d, this);

  Future<void> save({bool replaceAll = false}) => saver.save(replaceAll: replaceAll);

  void rememberRecapEdit(String text) {
    summary = text;
    final id = _d.session.currentSessionId;
    if (id != null) recapBoundSessionId = id;
    recapClearArmed = text.trim().isEmpty;
  }

  void catchUpRecap(int lastIndex) {
    summary = '';
    summaryLastIndex = lastIndex;
  }

  void setGenSettings(ChatGenerationSettings value) {
    value.soloBot = genSettings.soloBot;
    value.groupBots = Map.of(genSettings.groupBots);
    value.soloScenario = genSettings.soloScenario;
    value.groupScenarios = Map.of(genSettings.groupScenarios);
    genSettings = value;
    save();
    _d.notify();
  }

  void setThemeOverrides(ChatThemeOverrides value) {
    themeOverrides = value;
    final sid = _d.session.currentSessionId;
    if (sid != null) {
      _d.services.db().setThemeOverrides(sid, value.toJsonString());
    }
    _d.notify();
  }

  String? get absencePhrase => AbsenceTracker.bucketPhrase(absenceGap, thresholdHours: _d.services.storage.realismSettings.absenceThresholdHours);

  void computeAbsenceGap(List<Message> dbMessages) {
    absenceGap = Duration.zero;
    absenceAckPending = false;
    absenceAckConsumed = false;
    DateTime? last;
    for (final m in dbMessages) {
      if (last == null || m.updatedAt.isAfter(last)) last = m.updatedAt;
    }
    if (last == null) return;
    final gap = DateTime.now().difference(last);
    if (gap.isNegative) return;
    absenceGap = gap;
    absenceAckPending = absencePhrase != null;
  }

  String? selectedLookFor(String characterId) => selectedLooks[characterId];

  Future<void> setLookForCharacter(String characterId, String? lookId) async {
    final sid = _d.session.currentSessionId;
    if (sid == null || characterId.isEmpty) return; // never key by a blank id
    if (lookId == null) {
      selectedLooks.remove(characterId);
    } else {
      selectedLooks[characterId] = lookId;
    }
    _d.notify();
    await _d.services.db().setSelectedLookForSession(sid, encodeSelectedLooks(selectedLooks));
  }
}
