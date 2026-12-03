// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/services.dart';

import 'dt_native/draw_things_native_client.dart';
import 'dt_native/dt_fpzip.dart';
import 'dt_native/dt_local_loras.dart';

class DrawThingsGrpcService {
  final String host;
  final int port;

  DrawThingsGrpcService({required this.host, this.port = 7859}) {
    debugPrint('DrawThingsGrpcService: host=$host port=$port (native gRPC)');
  }

  Future<bool> testConnection() async {
    final native = DrawThingsNativeClient(host: host, port: port);
    try {
      await native.echo();
      debugPrint('[DT-Native] testConnection OK');
      EngineHealth.instance.reportNative(EngineHealth.drawThings);
      return true;
    } catch (e) {
      debugPrint('[DT-Native] testConnection failed: $e');
      EngineHealth.instance.reportFailure(EngineHealth.drawThings, 'connection failed: $e');
      return false;
    } finally {
      unawaited(native.shutdown());
    }
  }

  static List<String> _filterCheckpoints(List<String> raw) {
    const encoderKeywords = [
      'clip',
      't5',
      'text_encoder',
      'encoder',
      'gemma',
      'llama',
      'mistral',
      'ministral',
      'qwen',
      'phi',
      'vicuna',
      'alpaca',
    ];
    const skip = [
      'vae',

      'safety',

      'lora',

      'controlnet',
      'openpose',
      'dwpose',
      'pose',
      'depth',
      'canny',
      'normal',
      'lineart',
      'softedge',
      'seg',
      'inpaint',
      'ip2p',
      'shuffle',
      'mlsd',
      'tile',
      'blur',
      'hed',
      'parsenet',

      '4x_',
      '2x_',
      'realesrgan',
      'esrgan',
      'ultrasharp',
      'swinir',
      'hat_',
      'real_esrgan',
      'upscaler',
      'restoreformer',
      'gfpgan',
      'codeformer',

      'i2v',
      'video',
      'wan_',
      'svd',
      'motion',
      'ltx',
    ];
    return raw.where((f) {
      final lower = f.toLowerCase();
      if (skip.any((k) => lower.contains(k))) return false;
      if (!lower.contains('image') && encoderKeywords.any((k) => lower.contains(k))) {
        return false;
      }
      return true;
    }).toList();
  }

  Future<List<String>> fetchModels() async {
    final native = DrawThingsNativeClient(host: host, port: port);
    try {
      final models = _filterCheckpoints(await native.listFiles());
      debugPrint('[DT-Native] Fetched ${models.length} models (filtered)');
      return models;
    } catch (e) {
      debugPrint('[DT-Native] fetchModels failed: $e');
      return [];
    } finally {
      unawaited(native.shutdown());
    }
  }

  Future<List<DrawThingsLoraEntry>> fetchLoras() async {
    final native = DrawThingsNativeClient(host: host, port: port);
    var echoed = <DrawThingsLoraEntry>[];
    try {
      echoed = (await native.listFiles())
          .where((f) => f.toLowerCase().contains('lora'))
          .map(drawThingsLoraBasename)
          .where((f) => f.isNotEmpty)
          .map(DrawThingsLoraEntry.new)
          .toList();
    } catch (e) {
      debugPrint('[DT-Native] fetchLoras echo failed: $e');
    } finally {
      unawaited(native.shutdown());
    }
    if (!drawThingsHostIsLocal(host)) {
      debugPrint('[DT-Native] Fetched ${echoed.length} LoRAs');
      return echoed;
    }
    final dir = drawThingsDefaultModelsDirectory();
    if (dir == null) return echoed;
    final combined = drawThingsCombineLoras(echoed: echoed, local: await drawThingsLoraFilesIn(dir));
    debugPrint('[DT-Native] Fetched ${combined.length} LoRAs');
    return combined;
  }

  Future<Map<String, String>> fetchModelVersions() async {
    if (!drawThingsHostIsLocal(host)) return const {};
    final dir = drawThingsDefaultModelsDirectory();
    if (dir == null) return const {};
    return drawThingsModelVersionsIn(dir);
  }

  @visibleForTesting
  static int effectiveSeed(int seed) => seed == -1 ? Random().nextInt(1 << 31) : seed;

  Future<Uint8List> generateImage({
    required String prompt,
    String negativePrompt = '',
    String model = '',
    int width = 1024,
    int height = 1024,
    int steps = 20,
    double cfgScale = 7.0,
    int seed = -1,
    double strength = 1.0,
    double shift = 3.0,
    int sampler = 16, // Sampler.DDIM_TRAILING default
    int seedMode = 2, // SeedMode.SCALE_ALIKE
    bool teaCache = false,
    double teaCacheThreshold = 0.15,
    bool cfgZeroStar = false,
    List<Map<String, dynamic>> loras = const [],
    Uint8List? referenceImageBytes,
    void Function(int step, int totalSteps)? onProgress,
  }) async {
    final cfg = {
      'model': model,
      'start_width': width ~/ 64,
      'start_height': height ~/ 64,
      'seed': effectiveSeed(seed),
      'steps': steps,
      'guidance_scale': cfgScale,
      'strength': strength,
      'shift': shift,
      'sampler': sampler,
      'seed_mode': seedMode,
      'tea_cache': teaCache,
      'tea_cache_threshold': teaCacheThreshold,
      'cfg_zero_star': cfgZeroStar,
      'resolution_dependent_shift': false,
      'mask_blur': 1.5,
      'sharpness': 0.0,
      if (loras.isNotEmpty) 'loras': loras,
    };

    debugPrint(
      'DrawThingsGrpcService: generate (model=$model, '
      'loras=${loras.isEmpty ? "none" : loras.map((l) => l['file']).join(',')})',
    );

    if (!DtFpzip.instance.isAvailable) {
      EngineHealth.instance.reportFailure(
        EngineHealth.drawThings,
        'libfpzip not found — cannot decode generated images',
      );
      throw Exception(
        'libfpzip is missing from this build — Draw Things images cannot '
        'be decoded (dev checkouts: run scripts/build-fpzip-macos.sh).',
      );
    }

    final native = DrawThingsNativeClient(host: host, port: port);
    try {
      final bytes = await native.generate(
        prompt: prompt,
        negativePrompt: negativePrompt,
        cfg: cfg,
        referenceImageBytes: referenceImageBytes,
        onStep: onProgress == null ? null : (step) => onProgress(step, steps),
      );
      debugPrint('[DT-Native] Generated ${bytes.length} bytes');
      EngineHealth.instance.reportNative(EngineHealth.drawThings);
      return bytes;
    } catch (e) {
      debugPrint('[DT-Native] generate failed: $e');
      EngineHealth.instance.reportFailure(EngineHealth.drawThings, 'generation failed: $e');
      rethrow;
    } finally {
      unawaited(native.shutdown());
    }
  }
}
