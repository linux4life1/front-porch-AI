// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Unit tests for the phase-#12 CREATE/EDIT model-slot split: the
// looksLikeEditModel name heuristic (warning + migration seed), the
// ImageGenSettings edit slot (persistence, one-time migration), and the ONE
// shared expression-pack edit-mode decision both hosts route through.

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/services/capability/image_reference_role.dart';
import 'package:front_porch_ai/services/capability/image_reference_resolver.dart';
import 'package:front_porch_ai/services/storage/settings/image_gen_settings.dart';

Future<ImageGenSettings> _loadedSettings(Map<String, Object> values) async {
  // Keys must ride the beta-aware prefix exactly as production writes them.
  final probe = ImageGenSettings();
  SharedPreferences.setMockInitialValues({
    for (final e in values.entries) probe.k(e.key): e.value,
  });
  final prefs = await SharedPreferences.getInstance();
  final settings = ImageGenSettings();
  settings.initializeBase(prefs, () {});
  settings.load();
  return settings;
}

void main() {
  group('looksLikeEditModel (create-slot warning heuristic)', () {
    test('the strict local, remote-allowlist and loose inpaint/instruct tiers '
        'hit; plain checkpoints and empty names do not', () {
      expect(looksLikeEditModel('qwen_image_edit_2509_f16.ckpt'), isTrue);
      expect(looksLikeEditModel('flux1-kontext-dev'), isTrue);
      expect(looksLikeEditModel('qwen-image-max-edit'), isTrue);
      expect(looksLikeEditModel('nano-banana-edit'), isTrue);
      expect(looksLikeEditModel('sd15_inpainting.safetensors'), isTrue);
      expect(looksLikeEditModel('instruct-pix2pix'), isTrue);
      expect(looksLikeEditModel('juggernautXL_v9.safetensors'), isFalse);
      expect(looksLikeEditModel('qwen_image_1.0_q6p.ckpt'), isFalse);
      expect(looksLikeEditModel('flux1-dev'), isFalse);
      expect(looksLikeEditModel(''), isFalse);
      expect(looksLikeEditModel('   '), isFalse);
    });
  });

  group('ImageGenSettings edit slot', () {
    test(
      'defaults empty and stays independent of the create slot, persists ' 'through a reload, and the one-time migration seeds it from an '
      'edit-named create model only and never overwrites a set slot', () async {
        final s = await _loadedSettings({'image_gen_model': 'sdxl_base'});
        expect(s.imageGenModel, 'sdxl_base');
        expect(s.imageGenEditModel, isEmpty);

        await s.setImageGenEditModel('qwen_image_edit_2511');
        expect(s.imageGenEditModel, 'qwen_image_edit_2511');
        expect(s.imageGenModel, 'sdxl_base', reason: 'slots must not couple');

        final writing = await _loadedSettings({});
        await writing.setImageGenEditModel('flux1-kontext-dev');

        final reloaded = ImageGenSettings();
        reloaded.initializeBase(await SharedPreferences.getInstance(), () {});
        reloaded.load();
        expect(reloaded.imageGenEditModel, 'flux1-kontext-dev');

        final seeded = await _loadedSettings({
          'image_gen_model': 'qwen-image-edit',
        });
        expect(seeded.imageGenEditModel, 'qwen-image-edit');
        // Create slot keeps the value — the non-blocking warning nudges instead.
        expect(seeded.imageGenModel, 'qwen-image-edit');
        // And the seed was written through, so a reload keeps it.
        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getString(seeded.k('image_gen_edit_model')), 'qwen-image-edit',
        );

        final fromPlain = await _loadedSettings({
          'image_gen_model': 'sd_xl_base_1.0',
        });
        expect(fromPlain.imageGenEditModel, isEmpty);

        final kept = await _loadedSettings({
          'image_gen_model': 'qwen-image-edit', 'image_gen_edit_model': 'flux1-kontext-dev',
        });
        expect(kept.imageGenEditModel, 'flux1-kontext-dev');
      },
    );
  });

  group('ImageReferenceResolver.packEditMode (the ONE shared decision)', () {
    test('the EDIT slot decides for Draw Things and an allowlisted remote id; '
        'the CREATE slot, A1111 and a ComfyUI with unfilled model slots never ' 'do', () async {
      final drawThingsEdit = await _loadedSettings({
        'image_gen_backend': 'drawthings', 'image_gen_edit_model': 'qwen_image_edit_2509_f16.ckpt',
      });
      expect(ImageReferenceResolver.packEditMode(drawThingsEdit), isTrue);

      final drawThingsPlain = await _loadedSettings({
        'image_gen_backend': 'drawthings', 'image_gen_edit_model': 'anything_xl_v5.ckpt',
      });
      expect(ImageReferenceResolver.packEditMode(drawThingsPlain), isFalse);

      final createSlot = await _loadedSettings({
        'image_gen_backend': 'drawthings',
        'image_gen_model': 'sd_xl_base_1.0', // non-edit create model...
        'image_gen_edit_model': 'flux1-kontext-dev', // ...edit slot decides
      });
      expect(ImageReferenceResolver.packEditMode(createSlot), isTrue);

      final remoteEdit = await _loadedSettings({
        'image_gen_backend': 'remote', 'image_gen_edit_model': 'qwen-image-max-edit',
      });
      expect(ImageReferenceResolver.packEditMode(remoteEdit), isTrue);

      final remotePlain = await _loadedSettings({
        'image_gen_backend': 'remote', 'image_gen_edit_model': 'dall-e-3',
      });
      expect(ImageReferenceResolver.packEditMode(remotePlain), isFalse);

      final a1111 = await _loadedSettings({
        'image_gen_backend': 'a1111', 'image_gen_edit_model': 'qwen-image-edit',
      });
      expect(ImageReferenceResolver.packEditMode(a1111), isFalse);

      final comfyUnfilled = await _loadedSettings({
        'image_gen_backend': 'comfyui',
      });
      expect(ImageReferenceResolver.packEditMode(comfyUnfilled), isFalse);
    });
  });
}
