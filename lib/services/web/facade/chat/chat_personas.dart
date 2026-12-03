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

import 'dart:io';

import 'package:front_porch_ai/services/services.dart';

class ChatPersonas {
  ChatPersonas(this._personas, this._chat, this._notify);

  final UserPersonaService? _personas;
  final ChatService _chat;
  final void Function() _notify;

  List<Map<String, dynamic>> personas() {
    final svc = _personas;
    if (svc == null) return const [];
    final activeId = svc.persona.id;
    final defaultId = svc.defaultPersonaId;
    return svc.personas
        .map(
          (p) => {
            'id': p.id,
            'label': p.displayLabel,
            'name': p.name,
            'active': p.id == activeId,
            'default': p.id == defaultId,
            'title': p.title,
            'description': p.persona,
            'hasAvatar': p.avatarPath != null,
          },
        )
        .toList();
  }

  Future<bool> setPersona(String id) async {
    final svc = _personas;
    if (svc == null) return false;
    await svc.setDefaultPersona(id);
    _notify();
    return true;
  }

  Future<bool> setChatPersona(String id) async {
    final svc = _personas;
    if (svc == null) return false;
    await svc.setActivePersona(id);
    await _chat.persistSessionPersona();
    _notify();
    return true;
  }

  Map<String, dynamic>? personaDetail(String id) {
    final svc = _personas;
    if (svc == null) return null;
    for (final p in svc.personas) {
      if (p.id == id) {
        return {'id': p.id, 'title': p.title, 'name': p.name, 'persona': p.persona, 'birthday': p.birthday};
      }
    }
    return null;
  }

  Future<bool> createPersona(Map<String, dynamic> f) async {
    final svc = _personas;
    if (svc == null) return false;
    await svc.createPersona(
      f['title']?.toString() ?? '',
      f['name']?.toString() ?? 'User',
      f['persona']?.toString() ?? '',
      null,
      birthday: f['birthday']?.toString() ?? '',
    );
    _notify();
    return true;
  }

  Future<bool> updatePersona(String id, Map<String, dynamic> f) async {
    final svc = _personas;
    if (svc == null) return false;
    UserPersona? existing;
    for (final p in svc.personas) {
      if (p.id == id) {
        existing = p;
        break;
      }
    }
    if (existing == null) return false;
    await svc.updatePersona(
      existing.copyWith(
        title: f.containsKey('title') ? f['title']?.toString() : null,
        name: f.containsKey('name') ? f['name']?.toString() : null,
        persona: f.containsKey('persona') ? f['persona']?.toString() : null,
        birthday: f.containsKey('birthday') ? f['birthday']?.toString() : null,
      ),
    );
    _notify();
    return true;
  }

  Future<bool> deletePersona(String id) async {
    final svc = _personas;
    if (svc == null) return false;
    try {
      await svc.deletePersona(id);
    } catch (_) {
      return false;
    }
    _notify();
    return true;
  }

  String? avatarSaveDir;

  Future<String?> importJson(String text) async {
    final svc = _personas;
    if (svc == null) {
      throw StateError('Personas are not available on this host.');
    }
    final file = File(
      '${Directory.systemTemp.path}/fpai_personas_import_${DateTime.now().microsecondsSinceEpoch}.json',
    );
    try {
      await file.writeAsString(text);
      final imported = await svc.importFromJsonFile(file.path, avatarSaveDir: avatarSaveDir);
      _notify();
      return imported?.name;
    } finally {
      if (file.existsSync()) file.deleteSync();
    }
  }

  Future<({String filename, List<int> bytes})?> exportJson(String id) async {
    final svc = _personas;
    if (svc == null) return null;
    UserPersona? persona;
    for (final p in svc.personas) {
      if (p.id == id) persona = p;
    }
    if (persona == null) return null;
    final outPath = '${Directory.systemTemp.path}/fpai_personas_export_${DateTime.now().microsecondsSinceEpoch}.json';
    try {
      await svc.exportPersonasToSTFormat([id], outPath);
      final bytes = await File(outPath).readAsBytes();
      final filename = '${persona.name.replaceAll(RegExp(r'[^\w\s]'), '').replaceAll(' ', '_')}_FPAIpersona.json';
      return (filename: filename, bytes: bytes);
    } finally {
      if (File(outPath).existsSync()) File(outPath).deleteSync();
    }
  }

  Future<({String filename, List<int> bytes})?> exportAllJson() async {
    final svc = _personas;
    if (svc == null) return null;
    final outPath = '${Directory.systemTemp.path}/fpai_personas_export_${DateTime.now().microsecondsSinceEpoch}.json';
    try {
      await svc.exportPersonasToSTFormat(svc.personas.map((p) => p.id).toList(), outPath);
      final bytes = await File(outPath).readAsBytes();
      return (filename: 'FPAI_personas.json', bytes: bytes);
    } finally {
      if (File(outPath).existsSync()) File(outPath).deleteSync();
    }
  }

  Future<({List<int> bytes, String contentType})?> avatar(String id) async {
    final svc = _personas;
    if (svc == null) return null;
    String? path;
    for (final p in svc.personas) {
      if (p.id == id) path = p.avatarPath;
    }
    if (path == null) return null;
    final file = File(path);
    if (!file.existsSync()) return null;
    final ext = path.split('.').last.toLowerCase();
    final contentType = switch (ext) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'gif' => 'image/gif',
      'webp' => 'image/webp',
      _ => 'image/png',
    };
    return (bytes: await file.readAsBytes(), contentType: contentType);
  }
}
