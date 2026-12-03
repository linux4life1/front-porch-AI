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
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/image/image.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/storage/storage.dart';
import 'package:front_porch_ai/services/web/facade/image/image_desk_rules.dart';
import 'package:front_porch_ai/services/web/facade/image/image_pack_workspace.dart';

class ImageStudioDesk {
  ImageStudioDesk(this._image, this._storage, this._ws, this._savedImageFile);

  final ImageGenService _image;
  final StorageService _storage;
  final ImageStudioPackWorkspace _ws;
  final File? Function(String name) _savedImageFile;

  ImageGenSettings get _s => _storage.imageGenSettings;

  Future<void> _setWorkflow(bool edit, String id) {
    _ws.requireIdleImageSettings();
    return edit ? _s.setComfyEditWorkflowId(id) : _s.setComfyCreateWorkflowId(id);
  }

  Future<void> _setChoice(bool edit, String id, String token, String file) {
    _ws.requireIdleImageSettings();
    return edit ? _s.setComfyEditModelChoice(id, token, file) : _s.setComfyCreateModelChoice(id, token, file);
  }

  Future<List<ComfyModelSlot>> _deskSlots(bool edit) async {
    final report = await checkStudioReady(settings: _s, edit: edit);
    return report.readiness.slots;
  }

  Future<void> _fillSupport(bool edit) async {
    if (_s.imageGenBackend != 'comfyui') return;
    final id = edit ? _s.comfyEditWorkflowId : _s.comfyCreateWorkflowId;
    if (id.isEmpty || id == kComfyUploadedWorkflowId) return;
    final tokens = [
      for (final slot in await _deskSlots(edit))
        if (slot.token.contains('CLIP') || slot.token.contains('VAE')) slot.token,
    ];
    final primary = studioPrimaryFor(_s, edit: edit);
    if (tokens.isEmpty || primary.isEmpty) return;
    final cat = await _image.fetchComfyCatalog(_s.comfyUiUrl);
    final fills = supportAutofill(
      workflowId: id,
      primary: primary,
      choices: edit ? _s.comfyEditModelChoices : _s.comfyCreateModelChoices,
      clips: cat.textEncoders,
      vaes: cat.vaes,
      tokens: tokens,
    );
    for (final entry in fills.entries) {
      await _setChoice(edit, id, entry.key, entry.value);
    }
  }

  Future<void> pickModel({required bool edit, required String file}) async {
    _ws.requireIdleImageSettings();
    final before = ImageModelFamily.detectFromName(studioPrimaryFor(_s, edit: edit));
    await _pickModel(edit: edit, file: file);
    final after = ImageModelFamily.detectFromName(studioPrimaryFor(_s, edit: edit));
    final key = _s.k('image_studio_lora_override_family');
    final override = _s.prefs?.getString(key) ?? '';
    if (before != after && override.isNotEmpty && override != after.name) {
      _ws.requireIdleImageSettings();
      await _s.prefs?.remove(key);
      _s.notify();
    }
  }

  Future<void> _pickModel({required bool edit, required String file}) async {
    _ws.requireIdleImageSettings();
    final name = _cleanName(file);
    if (_s.imageGenBackend == 'remote') {
      await _s.setRemoteImageModelFor(_s.imageRemoteApiUrl, name, edit: edit);
      _ws.requireIdleImageSettings();
      await (edit ? _s.setImageGenEditModel(name) : _s.setImageGenModel(name));
      return;
    }
    if (_s.imageGenBackend != 'comfyui') {
      await (edit ? _s.setImageGenEditModel(name) : _s.setImageGenModel(name));
      return;
    }
    final current = edit ? _s.comfyEditWorkflowId : _s.comfyCreateWorkflowId;
    final keep = deskKeepsWorkflow(current);
    final family = ImageModelFamily.detectFromName(name);
    final id = keep || (family == ModelFamily.unknown && !isGgufFile(name))
        ? current
        : workflowForModel(edit: edit, file: name);
    if (id != current) await _setWorkflow(edit, id);
    final token = keep
        ? deskPrimaryToken(workflowId: id, file: name, slots: await _deskSlots(edit))
        : deskComfyToken(workflowId: id, file: name);
    await _setChoice(edit, id, token, name);
    await _fillSupport(edit);
  }

  Future<void> pickGraph({required bool edit, required String id}) async {
    _ws.requireIdleImageSettings();
    final graph = _cleanName(id);
    final uploaded = edit ? _s.comfyEditUploadedWorkflow : _s.comfyCreateUploadedWorkflow;
    final bundled = edit ? kComfyEditPresets.any((p) => p.id == graph) : kComfyCreatePresets.any((p) => p.id == graph);
    final known =
        bundled || graph.startsWith('comfy:') || (graph == kComfyUploadedWorkflowId && uploaded.trim().isNotEmpty);
    if (!known) {
      throw const DeskRefused('unknown_graph', 'That graph is not on the list.');
    }
    final file = studioPrimaryFor(_s, edit: edit);
    final chosen = isGgufFile(file) && graph == 'sd' ? workflowForModel(edit: edit, file: file) : graph;
    await _setWorkflow(edit, chosen);
    if (file.isNotEmpty &&
        _s.imageGenBackend == 'comfyui' &&
        !deskKeepsWorkflow(chosen) &&
        workflowForModel(edit: edit, file: file) == chosen) {
      await _setChoice(edit, chosen, deskComfyToken(workflowId: chosen, file: file), file);
    }
    await _fillSupport(edit);
  }

  Future<void> pickSupport({required bool edit, required String token, required String file}) async {
    _ws.requireIdleImageSettings();
    final slot = _cleanName(token);
    if (!RegExp(r'^%MODEL_[A-Z0-9_]+%$').hasMatch(slot)) {
      throw const DeskRefused('bad_slot', 'That is not a model slot.');
    }
    final id = edit ? _s.comfyEditWorkflowId : _s.comfyCreateWorkflowId;
    await _setChoice(edit, id, slot, _cleanName(file));
  }

  String _cleanName(String value) {
    final name = value.trim();
    if (name.isEmpty || name.length > 300 || name.contains(RegExp(r'[\x00-\x1f]'))) {
      throw const DeskRefused('bad_request', 'That name is not usable.');
    }
    return name;
  }

  Future<Map<String, dynamic>> saveGraphFile({
    required List<int> bytes,
    required String name,
    required bool edit,
    String? useFor,
  }) async {
    _ws.requireIdleImageSettings();
    if (bytes.length > kMaxDeskGraphBytes) {
      throw const DeskRefused('too_large', 'That file is too large to use.', 413);
    }
    final json = workflowJsonFromBytes(bytes);
    if (json == null || workflowNodeCount(json) == 0) {
      final png = bytes.length >= 4 && bytes[0] == 137 && bytes[1] == 80;
      throw DeskRefused(
        png ? 'no_graph_in_image' : 'not_graph',
        png ? 'That image has no ComfyUI workflow saved inside it.' : 'That file isn’t a ComfyUI graph.',
      );
    }
    final stance = deskGraphStance(json);
    if (useFor != null && useFor != 'create' && useFor != 'edit') {
      throw const DeskRefused('bad_request', 'Use it for Create or for Edit.');
    }
    final target = useFor ?? (stance == (edit ? 'edit' : 'create') ? stance : null);
    if (target == null) {
      return {'stored': false, 'stance': stance, 'nodes': workflowNodeCount(json)};
    }
    final forEdit = target == 'edit';
    final title = name.trim().isEmpty ? 'workflow' : name.trim();
    final shown = title.length > 120 ? title.substring(0, 120) : title;
    if (forEdit) {
      await _s.setComfyEditUploadedWorkflow(json, title: shown);
      _ws.requireIdleImageSettings();
      await _s.setComfyEditWorkflowId(kComfyUploadedWorkflowId);
    } else {
      await _s.setComfyCreateUploadedWorkflow(json, title: shown);
      _ws.requireIdleImageSettings();
      await _s.setComfyCreateWorkflowId(kComfyUploadedWorkflowId);
    }
    return {'stored': true, 'stance': stance, 'mode': target, 'nodes': workflowNodeCount(json), 'title': shown};
  }

  Future<Uint8List?> reference(Map<String, dynamic> f) async {
    final saved = f['referenceFilename']?.toString() ?? '';
    final sent = f['referenceImage']?.toString() ?? '';
    Uint8List? bytes;
    if (saved.isNotEmpty) {
      final file = _savedImageFile(saved);
      if (file == null) {
        throw const DeskRefused('no_picture', 'That picture is gone.', 404);
      }
      if (file.lengthSync() > kMaxDeskPictureBytes) {
        throw const DeskRefused('too_large', 'That picture is too large.', 413);
      }
      bytes = await file.readAsBytes();
    } else if (sent.isNotEmpty) {
      final comma = sent.indexOf(',');
      final head = comma < 0 ? '' : sent.substring(0, comma);
      if (!head.startsWith('data:image/') || !head.endsWith(';base64')) {
        throw const DeskRefused('bad_picture', 'That is not a picture.');
      }
      if (sent.length - comma > kMaxDeskPictureBytes * 4 ~/ 3 + 8) {
        throw const DeskRefused('too_large', 'That picture is too large.', 413);
      }
      try {
        bytes = base64Decode(sent.substring(comma + 1));
      } on FormatException {
        throw const DeskRefused('bad_picture', 'That is not a picture.');
      }
    }
    if (bytes != null && !_looksLikeImage(bytes)) {
      throw const DeskRefused('bad_picture', 'That is not a picture.');
    }
    return bytes;
  }

  bool _looksLikeImage(List<int> b) {
    if (b.length < 12) return false;
    final png = b[0] == 137 && b[1] == 80 && b[2] == 78 && b[3] == 71;
    final jpeg = b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF;
    final webp = b[0] == 0x52 && b[1] == 0x49 && b[8] == 0x57 && b[9] == 0x45;
    return png || jpeg || webp;
  }
}
