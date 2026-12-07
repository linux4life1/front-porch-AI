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

class ComfyWorkflow {
  ComfyWorkflow._();

  static Map<String, dynamic> buildTxt2ImgWorkflow({
    required String model,
    required String prompt,
    required String negativePrompt,
    required int width,
    required int height,
    required int steps,
    required double cfgScale,
    required int seed,
    required String samplerName,
    required String scheduler,
    String loraName = '',
    double loraWeight = 0.8,
  }) => _build(
    model: model,
    prompt: prompt,
    negativePrompt: negativePrompt,
    width: width,
    height: height,
    steps: steps,
    cfgScale: cfgScale,
    seed: seed,
    samplerName: samplerName,
    scheduler: scheduler,
    loraName: loraName,
    loraWeight: loraWeight,
  );

  static Map<String, dynamic> buildImg2ImgWorkflow({
    required String model,
    required String prompt,
    required String negativePrompt,
    required int steps,
    required double cfgScale,
    required int seed,
    required String samplerName,
    required String scheduler,
    required String initImageName,
    required double denoise,
    String loraName = '',
    double loraWeight = 0.8,
  }) => _build(
    model: model,
    prompt: prompt,
    negativePrompt: negativePrompt,
    width: 1024,
    height: 1024,
    steps: steps,
    cfgScale: cfgScale,
    seed: seed,
    samplerName: samplerName,
    scheduler: scheduler,
    loraName: loraName,
    loraWeight: loraWeight,
    initImageName: initImageName,
    denoise: denoise,
  );

  static Map<String, dynamic> _build({
    required String model,
    required String prompt,
    required String negativePrompt,
    required int width,
    required int height,
    required int steps,
    required double cfgScale,
    required int seed,
    required String samplerName,
    required String scheduler,
    String loraName = '',
    double loraWeight = 0.8,
    String initImageName = '',
    double denoise = 1.0,
  }) {
    final hasLora = loraName.isNotEmpty;
    final isImg2Img = initImageName.isNotEmpty;
    final modelSrc = hasLora ? ['lora', 0] : ['ckpt', 0];
    final clipSrc = hasLora ? ['lora', 1] : ['ckpt', 1];
    return {
      'ckpt': {
        'class_type': 'CheckpointLoaderSimple',
        'inputs': {'ckpt_name': model},
      },
      if (hasLora)
        'lora': {
          'class_type': 'LoraLoader',
          'inputs': {
            'lora_name': loraName,
            'strength_model': loraWeight,
            'strength_clip': loraWeight,
            'model': ['ckpt', 0],
            'clip': ['ckpt', 1],
          },
        },
      'pos': {
        'class_type': 'CLIPTextEncode',
        'inputs': {'text': prompt, 'clip': clipSrc},
      },
      'neg': {
        'class_type': 'CLIPTextEncode',
        'inputs': {'text': negativePrompt, 'clip': clipSrc},
      },
      if (isImg2Img) ...{
        'init_image': {
          'class_type': 'LoadImage',
          'inputs': {'image': initImageName},
        },
        'latent': {
          'class_type': 'VAEEncode',
          'inputs': {
            'pixels': ['init_image', 0],
            'vae': ['ckpt', 2],
          },
        },
      } else
        'latent': {
          'class_type': 'EmptyLatentImage',
          'inputs': {'width': width, 'height': height, 'batch_size': 1},
        },
      'sampler': {
        'class_type': 'KSampler',
        'inputs': {
          'seed': seed,
          'steps': steps,
          'cfg': cfgScale,
          'sampler_name': samplerName,
          'scheduler': scheduler,
          'denoise': isImg2Img ? denoise : 1.0,
          'model': modelSrc,
          'positive': ['pos', 0],
          'negative': ['neg', 0],
          'latent_image': ['latent', 0],
        },
      },
      'decode': {
        'class_type': 'VAEDecode',
        'inputs': {
          'samples': ['sampler', 0],
          'vae': ['ckpt', 2],
        },
      },
      'save': {
        'class_type': 'SaveImage',
        'inputs': {
          'filename_prefix': 'FrontPorchAI',
          'images': ['decode', 0],
        },
      },
    };
  }
}
