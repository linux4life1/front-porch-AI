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

import 'kcpps_risky_keys.dart';

class _Renamed {
  const _Renamed(
    this.old,
    this.current, {
    this.acts = kcppsIsOn,
    this.update,
    this.inverted = false,
    this.nullIsMissing = false,
    this.keepOld = false,
  });

  final String old;
  final String current;

  final bool Function(Object? value) acts;

  final Map<String, Object?> Function(Object? value)? update;
  final bool inverted;

  final bool nullIsMissing;

  final bool keepOld;

  bool usedIn(Map<String, dynamic> preset) =>
      preset.containsKey(old) &&
      acts(preset[old]) &&
      (!preset.containsKey(current) || (nullIsMissing && preset[current] == null));

  Map<String, Object?> updateFor(Object? value) =>
      update?.call(value) ?? {current: inverted ? !kcppsIsOn(value) : value};
}

bool _present(Object? value) => true;

bool _hordeActs(Object? value) => value is List ? value.isNotEmpty && value.first != '' : kcppsIsOn(value);

List<Object?> _parts(Object? value) => switch (value) {
  final List<dynamic> list => list,
  final String text => text.split(''),
  _ => const [],
};

int? _whole(Object? value) => switch (value) {
  final bool flag => flag ? 1 : 0,
  final int n => n,
  final double d => d.isFinite ? d.truncate() : null,
  final String text => int.tryParse(text.trim()),
  _ => null,
};

Map<String, Object?> _sdConfig(Object? value) {
  final parts = _parts(value);
  return {
    if (parts.isNotEmpty) 'sdmodel': parts[0],
    if (parts.length > 1) 'sdclamped': 512,
    if (parts.length > 2) 'sdthreads': ?_whole(parts[2]),
    if (parts.length > 3) 'sdquant': parts[3] == 'quant' ? 2 : 0,
  };
}

Map<String, Object?> _hordeConfig(Object? value) {
  final parts = _parts(value);
  return {
    if (parts.isNotEmpty) 'hordemodelname': parts[0],
    if (parts.length > 1) 'hordegenlen': ?_whole(parts[1]),
    if (parts.length > 2) 'hordemaxctx': ?_whole(parts[2]),
    if (parts.length > 4) ...{'hordekey': parts[3], 'hordeworkername': parts[4]},
  };
}

const List<_Renamed> _renamed = [
  _Renamed('usecublas', 'usecuda', keepOld: true),
  _Renamed('blasbatchsize', 'batchsize', keepOld: true),
  _Renamed('sdconfig', 'sdmodel', update: _sdConfig),
  _Renamed('hordeconfig', 'hordemodelname', acts: _hordeActs, update: _hordeConfig),
  _Renamed('noblas', 'usecpu', update: _cpuOnly),
  _Renamed('sdnotile', 'sdtiledvae', acts: _present, update: _tiling),
  _Renamed('sdclipl', 'sdclip1', acts: _present),
  _Renamed('sdclipg', 'sdclip2', acts: _present),
  _Renamed('sdgendefaults', 'gendefaults', acts: _present),
  _Renamed('flashattention', 'noflashattention', acts: _present, inverted: true),
  _Renamed('useswa', 'noswa', acts: _present, inverted: true),
  _Renamed('sdclipgpu', 'sdclipdevice', acts: _present, update: _clipDevice, nullIsMissing: true),
  _Renamed('sdvaecpu', 'sdvaedevice', acts: _present, update: _vaeDevice, nullIsMissing: true),
];

Map<String, Object?> _cpuOnly(Object? value) => {'usecpu': true};

Map<String, Object?> _tiling(Object? value) => kcppsIsOn(value) ? {'sdtiledvae': 0} : {};

Map<String, Object?> _clipDevice(Object? value) => {'sdclipdevice': kcppsIsOn(value) ? -1 : -2};

Map<String, Object?> _vaeDevice(Object? value) => {'sdvaedevice': kcppsIsOn(value) ? -2 : -1};

List<String> kcppsOldNames(Map<String, dynamic> preset) => [
  for (final r in _renamed)
    if (r.usedIn(preset)) r.old,
];

String? kcppsOldNamesProblem(Map<String, dynamic> preset) {
  final names = kcppsOldNames(preset);
  if (names.isEmpty) return null;
  return 'This preset was saved by an older KoboldCpp, so it has to be '
      'updated once before it can be used (old settings: ${names.join(', ')}). '
      'Open it from "KoboldCpp presets…" on the Backend tab in Settings, on '
      'the computer, and press Save. Or pick another preset.';
}

Map<String, dynamic> kcppsWithCurrentNames(Map<String, dynamic> preset) {
  final out = Map<String, dynamic>.of(preset);
  for (final r in _renamed) {
    if (!r.usedIn(preset)) continue;
    out.addAll(r.updateFor(preset[r.old]));
    if (!r.keepOld) out.remove(r.old);
  }
  return out;
}
