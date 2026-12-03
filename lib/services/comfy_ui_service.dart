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
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'comfy_ui/comfy_ui.dart';
import 'comfy_workflow.dart';
import 'image/image.dart';

export 'image/comfy_run_ledger.dart' show ComfyRunCancelled;

class ComfyUiService {
  ComfyUiService({required this.baseUrl});

  final String baseUrl;

  String get _root => ensureHttpScheme(baseUrl);

  final ComfyRunLedger _runs = ComfyRunLedger();

  late final ComfyCatalogReader _catalog = ComfyCatalogReader(_root);

  Future<void> cancelRun({bool beforePost = false}) => _runs.cancel(_root, beforePost: beforePost);

  void clearCancel() => _runs.clearStop();

  bool get cancelIsPending => _runs.stopIsPending;

  static String ensureHttpScheme(String url) => normalizeImageServerUrl(url);

  static String normalizeSampler(String stored, List<String> available) => normalizeComfySampler(stored, available);

  static String schedulerFor(String storedSampler) => comfySchedulerFor(storedSampler);

  Future<String> uploadImage(Uint8List bytes) async {
    final req = http.MultipartRequest('POST', Uri.parse('$_root/upload/image'))
      ..fields['overwrite'] = 'true'
      ..files.add(
        http.MultipartFile.fromBytes('image', bytes, filename: 'fpai_ref_${DateTime.now().microsecondsSinceEpoch}.png'),
      );
    final streamed = await req.send().timeout(const Duration(seconds: 30));
    final resp = await http.Response.fromStream(streamed);
    if (resp.statusCode != 200) {
      throw Exception('ComfyUI rejected the reference image (HTTP ${resp.statusCode})');
    }
    final body = jsonDecode(resp.body) as Map<String, dynamic>;
    final name = body['name']?.toString() ?? '';
    final subfolder = body['subfolder']?.toString() ?? '';
    if (name.isEmpty) {
      throw Exception('ComfyUI upload returned no filename');
    }
    return subfolder.isEmpty ? name : '$subfolder/$name';
  }

  static List<String> optionsFromObjectInfo(Map<String, dynamic> objectInfo, String nodeType, String inputName) =>
      comfyOptionsFromObjectInfo(objectInfo, nodeType, inputName);

  Future<bool> testConnection() async {
    try {
      final r = await http.get(Uri.parse('$_root/system_stats')).timeout(const Duration(seconds: 5));
      return r.statusCode == 200;
    } catch (e) {
      debugPrint('ComfyUI: testConnection failed: $e');
      return false;
    }
  }

  Future<void> freeMemory() async {
    try {
      await http
          .post(
            Uri.parse('$_root/free'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'unload_models': true, 'free_memory': true}),
          )
          .timeout(const Duration(seconds: 5));
    } catch (e) {
      debugPrint('ComfyUI: freeMemory nudge failed (ignored): $e');
    }
  }

  Future<List<String>> fetchLoras() async {
    final info = await _catalog.objectInfo(fresh: true);
    if (info == null) return const [];
    return optionsFromObjectInfo(info, 'LoraLoader', 'lora_name');
  }

  Future<Map<String, dynamic>> fetchLoraMetadata(String filename) async {
    try {
      final uri = Uri.parse('$_root/view_metadata/loras').replace(queryParameters: {'filename': filename});
      final r = await http.get(uri).timeout(const Duration(seconds: 8));
      if (r.statusCode != 200 || r.body.isEmpty) return const {};
      final decoded = jsonDecode(r.body);
      return decoded is Map<String, dynamic> ? decoded : const {};
    } catch (e) {
      debugPrint('ComfyUI: fetchLoraMetadata($filename) failed: $e');
      return const {};
    }
  }

  Future<List<String>> fetchSamplers() async {
    final info = await _catalog.objectInfo();
    if (info == null) return const [];
    return optionsFromObjectInfo(info, 'KSampler', 'sampler_name');
  }

  Future<List<String>> fetchSchedulers() async {
    final info = await _catalog.objectInfo();
    if (info == null) return const [];
    return optionsFromObjectInfo(info, 'KSampler', 'scheduler');
  }

  Future<List<String>> fetchModels() => _catalog.fetchModels();

  Future<Map<String, dynamic>?> fetchObjectInfo() => _catalog.objectInfo(fresh: true);

  Future<Map<String, dynamic>?> objectInfoForRun() => _catalog.objectInfo();

  Future<ComfyFileCatalog> fetchCatalog() => _catalog.fetchCatalog();

  Future<ComfyFileCatalog?> fetchCatalogIfUp() => _catalog.fetchCatalogIfUp();

  Future<List<String>> fetchModelFilesFor(String loaderClass, String inputName) =>
      _catalog.fetchModelFilesFor(loaderClass, inputName);

  Future<List<ComfyTemplateEntry>> fetchCreateTemplates() => _catalog.fetchCreateTemplates();

  Future<List<ComfyTemplateEntry>> fetchEditTemplates() => _catalog.fetchEditTemplates();

  Future<List<ComfyTemplateEntry>> fetchUserWorkflows() => _catalog.fetchUserWorkflows();

  Future<Map<String, dynamic>?> fetchTemplateJson(String name, {bool preferUserdata = false}) =>
      _catalog.fetchTemplateJson(name, preferUserdata: preferUserdata);

  Future<Map<String, dynamic>?> fetchWorkflowTemplate(String workflowId) => _catalog.fetchWorkflowTemplate(workflowId);

  Future<Uint8List> generateImage({
    required String prompt,
    String negativePrompt = '',
    String model = '',
    int width = 1024,
    int height = 1024,
    int steps = 20,
    double cfgScale = 7.0,
    int seed = -1,
    String samplerName = 'euler',
    String scheduler = 'normal',
    String loraName = '',
    double loraWeight = 0.8,
    Uint8List? referenceImageBytes,
    double denoise = 0.5,
    void Function(double? progress, Uint8List? preview)? onProgress,
  }) async {
    if (model.isEmpty) {
      throw Exception('Select a checkpoint model for ComfyUI first.');
    }
    final effectiveSeed = seed == -1 ? Random().nextInt(1 << 31) : seed;
    final hasRef = referenceImageBytes != null && referenceImageBytes.isNotEmpty;
    final workflow = hasRef
        ? ComfyWorkflow.buildImg2ImgWorkflow(
            model: model,
            prompt: prompt,
            negativePrompt: negativePrompt,
            steps: steps,
            cfgScale: cfgScale,
            seed: effectiveSeed,
            samplerName: samplerName,
            scheduler: scheduler,
            loraName: loraName,
            loraWeight: loraWeight,
            initImageName: await uploadImage(referenceImageBytes),
            denoise: denoise,
          )
        : ComfyWorkflow.buildTxt2ImgWorkflow(
            model: model,
            prompt: prompt,
            negativePrompt: negativePrompt,
            width: width,
            height: height,
            steps: steps,
            cfgScale: cfgScale,
            seed: effectiveSeed,
            samplerName: samplerName,
            scheduler: scheduler,
            loraName: loraName,
            loraWeight: loraWeight,
          );

    return _runWorkflow(workflow, onProgress);
  }

  Future<Uint8List> runPromptGraph(
    Map<String, dynamic> workflow, {
    void Function(double? progress, Uint8List? preview)? onProgress,
    String primaryFile = '',
    bool uploaded = false,
  }) async {
    final posted = await _catalog.graphReadyToPost(workflow: workflow, primaryFile: primaryFile, uploaded: uploaded);
    await City96Gate.instance.ensureOrThrow(comfyUrl: _root, graph: posted);
    return _runWorkflow(posted, onProgress);
  }

  Future<Uint8List> generateImageEdit({
    required Uint8List referenceImageBytes,
    required Map<String, dynamic> workflowTemplate,
    required Map<String, Object?> tokenValues,
    void Function(double? progress, Uint8List? preview)? onProgress,
    String primaryFile = '',
    bool uploaded = false,
  }) async {
    final imageName = await uploadImage(referenceImageBytes);
    final graph = substituteComfyWorkflow(workflowTemplate, {...tokenValues, ComfyEditTokens.image: imageName});
    final leftover = unresolvedComfyTokens(graph);
    if (leftover.isNotEmpty) {
      throw Exception(
        'This edit workflow still has unfilled placeholders '
        '(${leftover.join(', ')}). Pick a model for each slot, or fix the '
        'uploaded workflow.',
      );
    }
    return runPromptGraph(graph, onProgress: onProgress, primaryFile: primaryFile, uploaded: uploaded);
  }

  Future<Uint8List> _runWorkflow(
    Map<String, dynamic> workflow,
    void Function(double? progress, Uint8List? preview)? onProgress,
  ) async {
    final clientId = 'frontporch-${DateTime.now().microsecondsSinceEpoch.toRadixString(16)}';
    _runs.submitting();
    http.Response submit;
    try {
      submit = await http
          .post(
            Uri.parse('$_root/prompt'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'prompt': workflow, 'client_id': clientId}),
          )
          .timeout(const Duration(seconds: 30));
    } catch (_) {
      await _runs.submitted(_root, null);
      rethrow;
    }
    if (submit.statusCode != 200) {
      await _runs.submitted(_root, null);
      final refused = parseComfySubmitFailure(_root, submit.body);
      throw Exception(
        refused?.banner ??
            'ComfyUI at $_root rejected the workflow '
                '(HTTP ${submit.statusCode}).',
      );
    }
    final promptId = (jsonDecode(submit.body) as Map<String, dynamic>)['prompt_id']?.toString();
    if (promptId == null || promptId.isEmpty) {
      await _runs.submitted(_root, null);
      throw Exception('ComfyUI did not return a prompt_id');
    }
    await _runs.submitted(_root, promptId);

    final ws = onProgress == null ? null : await openComfyProgress(_root, clientId, onProgress);

    final deadline = DateTime.now().add(const Duration(minutes: 10));
    Map<String, dynamic>? outputs;
    try {
      while (DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(seconds: 1));
        if (_runs.isCancelled(promptId)) throw const ComfyRunCancelled();
        try {
          final h = await http.get(Uri.parse('$_root/history/$promptId')).timeout(const Duration(seconds: 10));
          if (h.statusCode != 200) continue;
          final hist = jsonDecode(h.body) as Map<String, dynamic>;
          final entry = hist[promptId];
          if (entry is! Map) continue;
          final status = entry['status'];
          if (status is Map && status['status_str'] == 'error') {
            throw Exception(comfyHistoryFailureMessage(_root, status));
          }
          final out = entry['outputs'];
          if (out is Map && out.isNotEmpty) {
            outputs = Map<String, dynamic>.from(out);
            break;
          }
        } on TimeoutException { /* no-op */ }
      }
    } finally {
      _runs.finished(promptId);
      unawaited(ws?.close());
    }
    if (outputs == null) {
      throw Exception('ComfyUI generation timed out');
    }

    for (final nodeOut in outputs.values) {
      final images = (nodeOut is Map) ? nodeOut['images'] : null;
      if (images is List && images.isNotEmpty && images.first is Map) {
        final img = images.first as Map;
        final uri = Uri.parse('$_root/view').replace(
          queryParameters: {
            'filename': img['filename']?.toString() ?? '',
            'subfolder': img['subfolder']?.toString() ?? '',
            'type': img['type']?.toString() ?? 'output',
          },
        );
        final r = await http.get(uri).timeout(const Duration(seconds: 60));
        if (r.statusCode == 200 && r.bodyBytes.isNotEmpty) {
          return r.bodyBytes;
        }
        throw Exception('ComfyUI produced an image but /view failed to serve it');
      }
    }
    throw Exception('ComfyUI finished without producing an image');
  }
}
