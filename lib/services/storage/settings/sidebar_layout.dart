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

import 'settings_base.dart';

const _kSidebarOrderDefault = [
  'director',
  'one_shot_eval',
  'tool_calling_pill',
  'lite_banner',
  'author_note',
  'wiki',
  'character_state',
  'journal_memory',
  'objectives',
  'story_tools',
];

const _kLeafContainers = ['story_tools', 'journal_memory', 'character_state'];
const _kLeafDefaults = {
  'story_tools': ['chaos', 'afk', 'places', 'lorebook', 'chat_lorebook'],
  'journal_memory': ['summary', 'journal', 'memory', 'growth'],
  'character_state': ['realism_off', 'member_card', 'bond_bars', 'inner_life', 'fixation', 'needs', 'boons_bogies', 'ambitions', 'pockets', 'time'],
};

const _kWebInsightDefault = [
  'one_shot_eval',
  'tool_calling_pill',
  'cast_chips',
  'portrait',
  'author_note',
  'realism_stats',
  'chat_tools',
  'places',
  'lorebook',
];

const _kWebToolsDefault = [
  'realism_toggle',
  'needs_toggle',
  'context_budget',
  'wiki',
  'memory',
  'ambitions',
  'pockets',
  'our_story',
  'promises',
  'belongings',
  'chaos',
  'objectives',
  'recap',
  'scene_time',
  'nsfw',
  'group_settings',
];

mixin SidebarLayout on SettingsBase {
  List<String> _sidebarOrder = List.of(_kSidebarOrderDefault);
  final Map<String, List<String>> _sidebarLeafOrder = {};
  List<String> _webSidebarOrder = List.of(_kWebInsightDefault);
  List<String> _webSidebarToolsOrder = List.of(_kWebToolsDefault);
  bool _sidebarLayoutLocked = false;

  void loadSidebarLayout() {
    _sidebarLayoutLocked = prefs?.getBool(k('sidebar_layout_locked')) ?? false;
    _sidebarOrder = _readList(k('sidebar_order'), _kSidebarOrderDefault);
    for (final container in _kLeafContainers) {
      _sidebarLeafOrder[container] = _readList(k('sidebar_leaf_order_$container'), _kLeafDefaults[container]!);
    }
    // Saved custom layouts predate the disclosure. Keep their other
    // controls in place and respect any later explicit move of this row.
    final state = _sidebarLeafOrder['character_state']!;
    if (!state.contains('inner_life') && state.contains('bond_bars')) {
      state.insert(state.indexOf('bond_bars') + 1, 'inner_life');
    }
    _webSidebarOrder = _readList(k('web_sidebar_order'), _kWebInsightDefault);
    _webSidebarToolsOrder = _readList(k('web_sidebar_tools_order'), _kWebToolsDefault);
  }

  List<String> _readList(String key, List<String> fallback) {
    final raw = prefs?.getString(key);
    if (raw == null) return List.of(fallback);
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) return decoded.cast<String>().toList();
    } catch (_) {
      /* no-op */
    }
    return List.of(fallback);
  }

  List<String> _resolve(List<String> stored, List<String> visible, List<String> defaults) {
    final out = <String>[];
    for (final id in stored) {
      if (visible.contains(id)) out.add(id);
    }
    for (final id in defaults) {
      if (visible.contains(id) && !out.contains(id)) out.add(id);
    }
    for (final id in visible) {
      if (!out.contains(id)) out.add(id);
    }
    return out;
  }

  List<String> _merge(List<String> stored, List<String> visibleOrder) {
    final visible = visibleOrder.toSet();
    final out = <String>[];
    var next = 0;
    for (final id in stored) {
      if (visible.contains(id)) {
        if (next < visibleOrder.length) out.add(visibleOrder[next++]);
      } else {
        out.add(id);
      }
    }
    while (next < visibleOrder.length) {
      out.add(visibleOrder[next++]);
    }
    return out;
  }

  List<String> sidebarOrderFor(List<String> visible) => _resolve(_sidebarOrder, visible, _kSidebarOrderDefault);

  List<String> sidebarLeafOrderFor(String container, List<String> visible) =>
      _resolve(_sidebarLeafOrder[container] ?? _kLeafDefaults[container]!, visible, _kLeafDefaults[container]!);

  List<String> webSidebarOrderFor(List<String> visible) => _resolve(_webSidebarOrder, visible, _kWebInsightDefault);

  List<String> webSidebarToolsOrderFor(List<String> visible) => _resolve(_webSidebarToolsOrder, visible, _kWebToolsDefault);

  List<String> get sidebarOrder => List.of(_sidebarOrder);
  Map<String, List<String>> get sidebarLeafOrder => {for (final e in _sidebarLeafOrder.entries) e.key: List.of(e.value)};
  List<String> get webSidebarOrder => List.of(_webSidebarOrder);
  List<String> get webSidebarToolsOrder => List.of(_webSidebarToolsOrder);

  bool get sidebarLayoutLocked => _sidebarLayoutLocked;

  Future<void> setSidebarOrder(List<String> visibleOrder) async {
    _sidebarOrder = _merge(_sidebarOrder, visibleOrder);
    await prefs?.setString(k('sidebar_order'), jsonEncode(_sidebarOrder));
    notify();
  }

  Future<void> setSidebarLeafOrder(String container, List<String> visibleOrder) async {
    final stored = _sidebarLeafOrder[container] ?? List.of(_kLeafDefaults[container]!);
    _sidebarLeafOrder[container] = _merge(stored, visibleOrder);
    await prefs?.setString(k('sidebar_leaf_order_$container'), jsonEncode(_sidebarLeafOrder[container]));
    notify();
  }

  Future<void> setWebSidebarOrder(List<String> visibleOrder) async {
    _webSidebarOrder = _merge(_webSidebarOrder, visibleOrder);
    await prefs?.setString(k('web_sidebar_order'), jsonEncode(_webSidebarOrder));
    notify();
  }

  Future<void> setWebSidebarToolsOrder(List<String> visibleOrder) async {
    _webSidebarToolsOrder = _merge(_webSidebarToolsOrder, visibleOrder);
    await prefs?.setString(k('web_sidebar_tools_order'), jsonEncode(_webSidebarToolsOrder));
    notify();
  }

  Future<void> setSidebarLayoutLocked(bool locked) async {
    _sidebarLayoutLocked = locked;
    if (locked) {
      await prefs?.setBool(k('sidebar_layout_locked'), true);
    } else {
      await prefs?.remove(k('sidebar_layout_locked'));
    }
    notify();
  }

  Future<void> resetSidebarLayout() async {
    _sidebarOrder = List.of(_kSidebarOrderDefault);
    _sidebarLeafOrder.clear();
    _webSidebarOrder = List.of(_kWebInsightDefault);
    _webSidebarToolsOrder = List.of(_kWebToolsDefault);
    await prefs?.remove(k('sidebar_order'));
    for (final container in _kLeafContainers) {
      await prefs?.remove(k('sidebar_leaf_order_$container'));
    }
    await prefs?.remove(k('web_sidebar_order'));
    await prefs?.remove(k('web_sidebar_tools_order'));
    notify();
  }
}
