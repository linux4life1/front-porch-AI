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

import 'dart:convert';

import 'package:front_porch_ai/services/chat/chaos/chaos_frequency.dart';
import 'package:front_porch_ai/services/storage/settings/realism/one_shot_mode.dart';
import 'package:front_porch_ai/services/storage/settings/realism/realism_live_prefs.dart';
import 'package:front_porch_ai/services/storage/settings/realism/realism_prefs_snapshot.dart';

export 'package:front_porch_ai/services/storage/settings/realism/one_shot_mode.dart';
export 'package:front_porch_ai/services/storage/settings/realism/realism_import_stamp.dart';

class RealismSettings extends RealismLivePrefs {
  bool _realismDefault = false;
  bool _nsfwCooldownDefault = false;
  bool _chatSlopCheck = false;
  bool get chatSlopCheck => _chatSlopCheck;
  Future<void> setChatSlopCheck(bool value) {
    _chatSlopCheck = value;
    return _saveBool('chat_slop_check', value);
  }

  bool _passageOfTimeDefault = true;

  bool _needsSimDefault = true;

  bool _standaloneClockEnabled = false;

  bool _pocketsEnabled = false;

  bool _standingMoodEnabled = false;
  bool _showInnerFeelings = false;
  bool _innerLifeEnabled = false;

  bool _intimateAgencyEnabled = false;

  bool _sceneGuestDetectionEnabled = true;

  bool _sceneSuggestionsEnabled = false;

  bool _chaosModeDefault = false;

  ChaosFrequency _chaosFrequency = ChaosFrequency.normal;

  bool _pocketTransfersEnabled = false;

  bool _objectivesEnabled = true;

  bool? _adultThemesExplicit;
  OneShotMode _oneShotMode = OneShotMode.auto;
  bool _preferTextEvals = false;
  bool _weatherEnabled = true;
  bool _weatherFahrenheit = false;
  bool _absenceBannerEnabled = true;

  bool _userMessagesOnRight = false;
  bool _absenceAckEnabled = false;
  int _absenceThresholdHours = 24;
  bool _dreamsEnabled = true;
  bool _ambitionsEnabled = true;
  bool _plannerEnabled = false;
  bool _promiseLedgerEnabled = true;
  List<String> _bannedPhrases = [];

  bool get realismDefault => _realismDefault;
  bool get nsfwCooldownDefault => _nsfwCooldownDefault;
  bool get passageOfTimeDefault => _passageOfTimeDefault;
  bool get needsSimDefault => _needsSimDefault;

  bool get standaloneClockEnabled => _standaloneClockEnabled;

  bool get objectivesEnabled => _objectivesEnabled;

  bool get pocketsEnabled => _pocketsEnabled;

  bool get standingMoodEnabled => _standingMoodEnabled;
  bool get showInnerFeelings => _showInnerFeelings;
  bool get innerLifeEnabled => _innerLifeEnabled;

  bool get intimateAgencyEnabled => _intimateAgencyEnabled;

  bool get chaosModeDefault => _chaosModeDefault;
  ChaosFrequency get chaosFrequency => _chaosFrequency;

  bool get sceneGuestDetectionEnabled => _sceneGuestDetectionEnabled;

  bool get sceneSuggestionsEnabled => _sceneSuggestionsEnabled;

  bool get pocketTransfersEnabled => _pocketTransfersEnabled;

  bool get adultThemesEnabled => _adultThemesExplicit ?? _nsfwCooldownDefault;

  bool get afterglowEnabled => adultThemesEnabled && _nsfwCooldownDefault;

  OneShotMode get oneShotMode => _oneShotMode;

  bool get preferTextEvals => _preferTextEvals;

  bool get realismOneShotEval => _oneShotMode == OneShotMode.on;

  bool get weatherEnabled => _weatherEnabled;

  bool get weatherFahrenheit => _weatherFahrenheit;

  bool get absenceBannerEnabled => _absenceBannerEnabled;
  bool get userMessagesOnRight => _userMessagesOnRight;
  bool get absenceAckEnabled => _absenceAckEnabled;
  int get absenceThresholdHours => _absenceThresholdHours;

  bool get dreamsEnabled => _dreamsEnabled;

  bool get ambitionsEnabled => _ambitionsEnabled;

  bool get plannerEnabled => _plannerEnabled;

  bool get promiseLedgerEnabled => _promiseLedgerEnabled;
  List<String> get bannedPhrases => List.unmodifiable(_bannedPhrases);

  void load() {
    final s = RealismPrefsSnapshot.read(prefs, k);
    _chatSlopCheck = prefs?.getBool(k('chat_slop_check')) ?? false;
    _realismDefault = s.realismDefault;
    _nsfwCooldownDefault = s.nsfwCooldownDefault;
    _passageOfTimeDefault = s.passageOfTimeDefault;
    _needsSimDefault = s.needsSimDefault;
    _standaloneClockEnabled = s.standaloneClockEnabled;
    _objectivesEnabled = s.objectivesEnabled;
    _pocketsEnabled = s.pocketsEnabled;
    _standingMoodEnabled = s.standingMoodEnabled;
    _showInnerFeelings = s.showInnerFeelings;
    _innerLifeEnabled = s.innerLifeEnabled;
    _intimateAgencyEnabled = s.intimateAgencyEnabled;
    _chaosModeDefault = s.chaosModeDefault;
    _chaosFrequency = s.chaosFrequency;
    _sceneGuestDetectionEnabled = s.sceneGuestDetectionEnabled;
    _sceneSuggestionsEnabled = s.sceneSuggestionsEnabled;
    _pocketTransfersEnabled = s.pocketTransfersEnabled;
    _adultThemesExplicit = s.adultThemesExplicit;
    _oneShotMode = s.oneShotMode;
    _preferTextEvals = s.preferTextEvals;
    _weatherEnabled = s.weatherEnabled;
    _weatherFahrenheit = s.weatherFahrenheit;
    _absenceBannerEnabled = s.absenceBannerEnabled;
    _userMessagesOnRight = s.userMessagesOnRight;
    _absenceAckEnabled = s.absenceAckEnabled;
    _absenceThresholdHours = s.absenceThresholdHours;
    _dreamsEnabled = s.dreamsEnabled;
    _ambitionsEnabled = s.ambitionsEnabled;
    _plannerEnabled = s.plannerEnabled;
    _promiseLedgerEnabled = s.promiseLedgerEnabled;
    final banned = s.bannedPhrases;
    if (banned != null) _bannedPhrases = banned;
  }

  Future<void> setAmbitionsEnabled(bool value) {
    _ambitionsEnabled = value;
    return _saveBool('ambitions_enabled', value);
  }

  Future<void> setPlannerEnabled(bool value) {
    _plannerEnabled = value;
    return _saveBool('planner_enabled', value);
  }

  Future<void> setPromiseLedgerEnabled(bool value) {
    _promiseLedgerEnabled = value;
    return _saveBool('promise_ledger_enabled', value);
  }

  Future<void> setWeatherEnabled(bool value) {
    _weatherEnabled = value;
    return _saveBool('weather_enabled', value);
  }

  Future<void> setWeatherFahrenheit(bool value) {
    _weatherFahrenheit = value;
    return _saveBool('weather_fahrenheit', value);
  }

  Future<void> setUserMessagesOnRight(bool value) {
    _userMessagesOnRight = value;
    return _saveBool('user_messages_on_right', value);
  }

  Future<void> setAbsenceBannerEnabled(bool value) {
    _absenceBannerEnabled = value;
    return _saveBool('absence_banner_enabled', value);
  }

  Future<void> setAbsenceAckEnabled(bool value) {
    _absenceAckEnabled = value;
    return _saveBool('absence_ack_enabled', value);
  }

  Future<void> setAbsenceThresholdHours(int value) async {
    _absenceThresholdHours = value;
    await prefs?.setInt(k('absence_threshold_hours'), value);
    notify();
  }

  Future<void> setDreamsEnabled(bool value) {
    _dreamsEnabled = value;
    return _saveBool('dreams_enabled', value);
  }

  Future<void> setOneShotMode(OneShotMode value) async {
    _oneShotMode = value;
    await prefs?.setString(k('realism_one_shot_mode'), value.name);
    notify();
  }

  Future<void> setPreferTextEvals(bool value) {
    _preferTextEvals = value;
    return _saveBool('prefer_text_evals', value);
  }

  Future<void> setRealismOneShotEval(bool value) async {
    await prefs?.setBool(k('realism_one_shot_eval'), value);
    await setOneShotMode(value ? OneShotMode.on : OneShotMode.off);
  }

  Future<void> setRealismDefault(bool value) {
    _realismDefault = value;
    return _saveBool('realism_default', value);
  }

  Future<void> setNsfwCooldownDefault(bool value) {
    _nsfwCooldownDefault = value;
    return _saveBool('nsfw_cooldown_default', value);
  }

  Future<void> setNeedsSimDefault(bool value) {
    _needsSimDefault = value;
    return _saveBool('needs_sim_default', value);
  }

  Future<void> setPassageOfTimeDefault(bool value) {
    _passageOfTimeDefault = value;
    return _saveBool('passage_of_time_default', value);
  }

  Future<void> setStandaloneClockEnabled(bool value) {
    _standaloneClockEnabled = value;
    return _saveBool('standalone_clock_enabled', value);
  }

  Future<void> setAdultThemesEnabled(bool value) {
    _adultThemesExplicit = value;
    return _saveBool('adult_themes_enabled', value);
  }

  Future<void> setObjectivesEnabled(bool value) {
    _objectivesEnabled = value;
    return _saveBool('objectives_enabled', value);
  }

  Future<void> setPocketsEnabled(bool value) {
    _pocketsEnabled = value;
    return _saveBool('pockets_enabled', value);
  }

  Future<void> setStandingMoodEnabled(bool value) {
    _standingMoodEnabled = value;
    return _saveBool('standing_mood_enabled', value);
  }

  // Storage listeners also watch for provider changes. A reveal or simulation
  // switch must never wake an untested backend for a capability ping.
  bool _notifyingInnerLife = false;
  bool get notifyingInnerLife => _notifyingInnerLife;
  Future<void> _saveInnerLife(String key, bool value) async {
    await prefs?.setBool(k(key), value);
    _notifyingInnerLife = true;
    try {
      notify();
    } finally {
      _notifyingInnerLife = false;
    }
  }

  Future<void> setShowInnerFeelings(bool value) {
    _showInnerFeelings = value;
    return _saveInnerLife('show_inner_feelings', value);
  }

  Future<void> setInnerLifeEnabled(bool value) {
    _innerLifeEnabled = value;
    return _saveInnerLife('inner_life_enabled', value);
  }

  Future<void> setIntimateAgencyEnabled(bool value) {
    _intimateAgencyEnabled = value;
    return _saveBool('intimate_agency_enabled', value);
  }

  Future<void> setChaosModeDefault(bool value) {
    _chaosModeDefault = value;
    return _saveBool('chaos_mode_default', value);
  }

  Future<void> setChaosFrequency(ChaosFrequency value) async {
    _chaosFrequency = value;
    await prefs?.setString(k('chaos_frequency'), value.name);
    notify();
  }

  Future<void> setSceneGuestDetectionEnabled(bool value) {
    _sceneGuestDetectionEnabled = value;
    return _saveBool('scene_guest_detection_enabled', value);
  }

  Future<void> setSceneSuggestionsEnabled(bool value) {
    _sceneSuggestionsEnabled = value;
    return _saveBool('scene_suggestions_enabled', value);
  }

  Future<void> setPocketTransfersEnabled(bool value) {
    _pocketTransfersEnabled = value;
    return _saveBool('pocket_transfers_enabled', value);
  }

  Future<void> setBannedPhrases(List<String> value) async {
    _bannedPhrases = value.where((s) => s.isNotEmpty).toList();
    await prefs?.setString(k('banned_phrases'), jsonEncode(_bannedPhrases));
    notify();
  }

  Future<void> _saveBool(String key, bool value) async {
    await prefs?.setBool(k(key), value);
    notify();
  }
}
