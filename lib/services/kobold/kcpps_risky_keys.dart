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

const List<String> _kRiskyKeys = ['mcpfile', 'onready', 'remotetunnel', 'hordekey', 'preloadstory', 'baseconfig'];

String? kcppsRiskyPresetProblem(Map<String, dynamic> preset) {
  final keys = [
    for (final key in _kRiskyKeys)
      if (kcppsIsOn(preset[key])) key,
    if (preset['rpcmode'] == 'host') 'rpcmode',
    if (_hordeKeyIn(preset['hordeconfig'])) 'hordeconfig',
  ];
  if (keys.isEmpty) return null;
  return 'This preset asks KoboldCpp to run a program or open itself to the '
      'internet (${keys.join(', ')}). The app does not start presets like '
      'that: remove those settings from the file, or pick another preset.';
}

bool _hordeKeyIn(Object? value) => switch (value) {
  final List<dynamic> list => list.length > 4 && list.first != '' && kcppsIsOn(list[3]),
  final String text => text.length > 4,
  _ => false,
};

bool kcppsIsOn(Object? value) => switch (value) {
  null => false,
  final bool flag => flag,
  final num n => n != 0,
  final String text => text.isNotEmpty,
  final List<dynamic> list => list.isNotEmpty,
  final Map<dynamic, dynamic> map => map.isNotEmpty,
  _ => true,
};
