// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'character_card.dart';

const castKey = 'front_porch_cast_voices';
const maxCastRoles = 32;
const castChoicesKey = 'scenario_voice_choices';

class VoiceRole {
  const VoiceRole(this.id, this.name, this.aliases, this.voice);
  final String id;
  final String name;
  final String aliases;
  final String voice;

  Iterable<String> get names => [name, ...aliases.split(',')].map((s) => s.trim().toLowerCase()).where((s) => s.isNotEmpty);
  Map<String, String> toJson() => {'id': id, 'name': name, 'aliases': aliases, 'voice': voice};
}

/// A playback preference only. Voice IDs are local references, never recordings.
class ScenarioCast {
  const ScenarioCast({this.mode = 'fixed', this.roles = const [], this.opening = const {}});
  final String mode;
  final List<VoiceRole> roles;
  final Map<String, String> opening;
  bool get empty => mode == 'fixed' && roles.isEmpty && opening.isEmpty;
  Map<String, dynamic> toJson() => {'version': 1, 'mode': mode, 'roles': roles.map((r) => r.toJson()).toList(), 'opening': opening};

  /// Unchanged local IDs can legitimately be missing on an imported card.
  /// Reserve only newly selected recordings for the duration of the write.
  Set<String> newRecordings([ScenarioCast previous = const ScenarioCast()]) {
    final current = {
      for (final role in roles)
        if (role.voice.startsWith('zonos-ref-')) role.voice,
    };
    return current..removeAll(previous.roles.map((role) => role.voice));
  }

  static ScenarioCast read(Object? input) {
    try {
      return parse(input);
    } on FormatException {
      return const ScenarioCast();
    }
  }

  static bool _validRoleId(String id) => id.length <= 64 && RegExp(r'^[\w-]+$').hasMatch(id);

  static ScenarioCast parse(Object? input) {
    if (input is! Map || input['version'] != 1 || !const ['fixed', 'suggest', 'auto', 'narrator'].contains(input['mode'])) {
      throw const FormatException('Unsupported cast voice settings.');
    }
    final entries = input['roles'];
    if (entries is! List || entries.length > maxCastRoles) throw const FormatException('Use at most 32 cast voices.');
    final ids = <String>{};
    final names = <String>{};
    final roles = <VoiceRole>[];
    String field(Map row, String key, int max) {
      final v = row[key] ?? '';
      if (v is! String || v.length > max || v.contains(RegExp(r'[\x00-\x1f]'))) {
        throw FormatException('Check the role $key (up to $max characters).');
      }
      return v.trim();
    }

    for (final row in entries) {
      if (row is! Map) throw const FormatException('Invalid cast voice.');
      final role = VoiceRole(field(row, 'id', 64), field(row, 'name', 64), field(row, 'aliases', 256), field(row, 'voice', 180));
      if (!_validRoleId(role.id) || !ids.add(role.id) || role.name.isEmpty || role.name.contains(',')) {
        throw const FormatException('Give each speaker a name without commas.');
      }
      for (final name in role.names) {
        if (name.length > 64 || !names.add(name)) {
          throw const FormatException('Use a distinct name or alias for each speaker (up to 64 characters).');
        }
      }
      roles.add(role);
    }
    return ScenarioCast(mode: input['mode'], roles: roles, opening: readPicks(input['opening'], ids));
  }

  static Map<String, String> readPicks(Object? value, Set<String> ids, {bool narrateMissingRoles = false}) {
    if (value == null) return {};
    if (value is! Map || value.length > 128) throw const FormatException('Invalid dialogue choices.');
    final picks = <String, String>{};
    for (final e in value.entries) {
      final key = e.key, id = e.value;
      if (key is! String || key.length > 80 || !RegExp(r'^\d{1,5}:[a-f0-9]{64}$').hasMatch(key) || id is! String) {
        throw const FormatException('Invalid speaker.');
      }
      if (id.isNotEmpty && !ids.contains(id)) {
        if (!narrateMissingRoles || !_validRoleId(id)) throw const FormatException('Unknown speaker.');
        // A saved line can outlive its speaker. Explicit Narrator keeps
        // automatic discovery from assigning a new voice to that line.
        picks[key] = '';
      } else {
        picks[key] = id;
      }
    }
    return picks;
  }
}

extension CardCast on CharacterCard {
  ScenarioCast get voiceCast => ScenarioCast.read(rawExtensions?[castKey]);
  set voiceCast(ScenarioCast cast) {
    if (cast.empty && rawExtensions?[castKey] == null) return;
    final fields = <String, dynamic>{...?rawExtensions};
    if (cast.empty) {
      fields.remove(castKey);
    } else {
      fields[castKey] = cast.toJson();
    }
    rawExtensions = fields;
  }
}
