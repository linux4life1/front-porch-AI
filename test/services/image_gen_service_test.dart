// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/image_gen_service.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/storage/settings/image_gen_settings.dart';

void main() {
  group('ImageGenBackend', () {
    test('fromKey maps the known keys and falls back to remote', () {
      expect(ImageGenBackend.fromKey('a1111'), ImageGenBackend.a1111);
      expect(ImageGenBackend.fromKey('drawthings'), ImageGenBackend.drawThings);
      expect(ImageGenBackend.fromKey('unknown'), ImageGenBackend.remote);
      expect(ImageGenBackend.fromKey('openrouter'), ImageGenBackend.remote);
      expect(ImageGenBackend.fromKey(''), ImageGenBackend.remote);
      // fromKey is case-sensitive: only the exact keys resolve.
      expect(ImageGenBackend.fromKey('A1111'), ImageGenBackend.remote);
      expect(ImageGenBackend.fromKey('DRAWTHINGS'), ImageGenBackend.remote);
    });

    test('each backend exposes its key and label', () {
      expect(ImageGenBackend.a1111.key, 'a1111');
      expect(ImageGenBackend.drawThings.key, 'drawthings');
      expect(ImageGenBackend.remote.key, 'remote');
      expect(ImageGenBackend.a1111.label, 'AUTOMATIC1111');
      expect(ImageGenBackend.drawThings.label, 'Draw Things');
      expect(ImageGenBackend.remote.label, 'Remote API');
    });
  });

  group('ImageGenSettings scheduler', () {
    test(
      'defaults to Automatic (backend decides) and the setter moves it', () async {
        // prefs is null in tests, so the setter only moves the in-memory value.
        final s = ImageGenSettings();
        expect(s.imageGenScheduler, 'Automatic');
        await s.setImageGenScheduler('karras');
        expect(s.imageGenScheduler, 'karras');
      },
    );
  });

  group('ImageGenSettings denoise (img2img strength)', () {
    test(
      'defaults to 0.5, the setter moves it and it clamps to the 0.0–1.0 fraction', () async {
        final s = ImageGenSettings();
        expect(s.imageGenDenoise, 0.5);
        await s.setImageGenDenoise(0.7);
        expect(s.imageGenDenoise, 0.7);
        await s.setImageGenDenoise(2.5);
        expect(s.imageGenDenoise, 1.0);
        await s.setImageGenDenoise(-1.0);
        expect(s.imageGenDenoise, 0.0);
      },
    );
  });

  group('ImageGenService.buildA1111Payload', () {
    Map<String, dynamic> build({String? refB64, double denoise = 0.5}) =>
        ImageGenService.buildA1111Payload(
          prompt: 'a porch at dusk', negativePrompt: 'blurry', width: 1024, height: 1216, steps: 25, cfgScale: 6.5, samplerName: 'Euler a', scheduler: 'Karras', seed: 1234, referenceImageB64: refB64,
          denoise: denoise,
        );

    test('the reference image decides init_images and denoising_strength', () {
      final txt2img = build();
      expect(txt2img.containsKey('init_images'), isFalse);
      expect(txt2img.containsKey('denoising_strength'), isFalse);
      expect(txt2img['prompt'], 'a porch at dusk');
      expect(txt2img['width'], 1024);
      expect(txt2img['height'], 1216);
      expect(txt2img['sampler_name'], 'Euler a');
      expect(txt2img['scheduler'], 'Karras');
      expect(txt2img['seed'], 1234);

      // An empty reference string is treated as txt2img.
      final emptyRef = build(refB64: '');
      expect(emptyRef.containsKey('init_images'), isFalse);
      expect(emptyRef.containsKey('denoising_strength'), isFalse);

      final img2img = build(refB64: 'QUJD', denoise: 0.42);
      expect(img2img['init_images'], ['QUJD']);
      expect(img2img['denoising_strength'], 0.42);
      // Shared params still present so img2img matches txt2img settings.
      expect(img2img['steps'], 25);
      expect(img2img['cfg_scale'], 6.5);
    });

    test("'Automatic' scheduler is omitted (server default)", () {
      final p = ImageGenService.buildA1111Payload(
        prompt: 'p', negativePrompt: 'n', width: 512, height: 512, steps: 20, cfgScale: 7.0, samplerName: 'Euler a', scheduler: 'Automatic', seed: -1,
      );
      expect(p.containsKey('scheduler'), isFalse);
    });
  });

  group('ImageGenMode', () {
    test(
      'has the 3 surviving subjects in order (visualizeScene + chatBackground retired; ' 'scene visualization folded into customPrompt)', () {
        expect(ImageGenMode.values.length, 3);
        expect(ImageGenMode.values, contains(ImageGenMode.customPrompt));
        expect(ImageGenMode.values, contains(ImageGenMode.characterPortrait));
        expect(ImageGenMode.values, contains(ImageGenMode.userAvatar));
        expect(ImageGenMode.values[0], ImageGenMode.customPrompt);
        expect(ImageGenMode.values[1], ImageGenMode.characterPortrait);
        expect(ImageGenMode.values[2], ImageGenMode.userAvatar);
      },
    );
  });

  group('ImageModelInfo', () {
    test('keeps every field it was constructed with', () {
      const info = ImageModelInfo(
        id: 'test-model', name: 'Test Model', isPaid: true, pricingInfo: r'$0.003 / $0.004 per token',
      );
      expect(info.id, 'test-model');
      expect(info.name, 'Test Model');
      expect(info.isPaid, true);
      expect(info.pricingInfo, r'$0.003 / $0.004 per token');

      const free = ImageModelInfo(
        id: 'free-model', name: 'Free Model', isPaid: false,
      );
      expect(free.id, 'free-model');
      expect(free.pricingInfo, isNull);

      const blank = ImageModelInfo(id: 'model', name: 'Model', pricingInfo: '');
      expect(blank.pricingInfo, '');
    });

    test('displayName returns the name, or the id when the name is empty', () {
      const named = ImageModelInfo(id: 'id', name: 'Custom Name');
      expect(named.displayName, 'Custom Name');

      const unnamed = ImageModelInfo(id: 'model-id-123', name: '');
      expect(unnamed.displayName, 'model-id-123');
    });

    test('description carries the pricing only when there is one', () {
      const priced = ImageModelInfo(
        id: 'model', name: 'Pro Model', pricingInfo: r'$0.01 / $0.02 per token',
      );
      expect(priced.description, 'Pro Model \u2014 \$0.01 / \$0.02 per token');

      const plain = ImageModelInfo(id: 'model', name: 'Basic Model');
      expect(plain.description, 'Basic Model');

      const blank = ImageModelInfo(
        id: 'model', name: 'Basic Model', pricingInfo: '',
      );
      expect(blank.description, 'Basic Model');
    });
  });

  // Delegation smoke for Stage 2: the public prompt thins now delegate to
  // ImagePromptBuilder (ctx construction via _buildPromptContext thin helper + call).
  // These (and the explicit customPrompt ternary test) exercise the thin paths
  // including the custom vs lastMessage mapping. Full quality + static/LLM matrix
  // in image_prompt_builder_test.dart roundtrips (which also call through thins).
  group('ImageGenService prompt delegation (Stage 2 thin)', () {
    // Use a real ImageGenSettings() (its field defaults are sufficient and give
    // correct subtype for the typed access in the thins). noSuchMethod covers
    // the rest of StorageService.
    StorageService _makePromptTestStorage() {
      return _TestStorageForPrompt(ImageGenSettings());
    }

    // The synchronous sibling of generateSmartPrompt: portrait mode plus the
    // builder's style enforcement, with no async ctx path involved.
    test(
      'buildPrompt thin produces non-empty output and includes style for portrait', () {
        final storage = _makePromptTestStorage();
        final service = ImageGenService(storage);
        final p = service.buildPrompt(
          mode: ImageGenMode.characterPortrait, characterName: 'TestChar', characterDescription: 'tall figure in a dark coat',
        );
        expect(p, isNotEmpty);
        expect(
          p.toLowerCase(), contains('photorealistic'),
        ); // default + builder enforcement
      },
    );

    test(
      'generateSmartPrompt thin carries every input shape through ctx to the builder', () async {
        final storage = _makePromptTestStorage();
        final service = ImageGenService(storage);

        // customPrompt with no typed text but recent narrative → scene distillation
        // (the folded-in former "Visualize Scene" behavior).
        final scene = await service.generateSmartPrompt(
          mode: ImageGenMode.customPrompt, style: 'watercolor', recentMessages: const [
            'The hero drew their blade as the storm broke.',
          ], characterDescription: 'armored warrior',
        );
        expect(scene, isNotEmpty);
        expect(scene.toLowerCase(), contains('watercolor'));
        // Distillation contract guard (input has no dialogue)
        expect(scene, isNot(contains('"')));

        // The customPrompt ternary in _buildPromptContext: typed text wins.
        final custom = await service.generateSmartPrompt(
          mode: ImageGenMode.customPrompt, style: 'photorealistic', customPrompt:
              'a serene mountain lake at dawn, mist rising from the water',
        );
        expect(custom, isNotEmpty);
        expect(custom.toLowerCase(), contains('serene mountain lake'));
        expect(custom.toLowerCase(), contains('photorealistic'));

        // Exercise richer fields (time/lighting/group speaker) through the service thin
        // ctx mapping and the builder's customPrompt scene distillation.
        final richer = await service.generateSmartPrompt(
          mode: ImageGenMode.customPrompt, style: 'watercolor', recentMessages: const [
            'The hero drew their blade as the storm broke under evening light.',
          ], characterDescription: 'armored warrior', timeOfDay: 'evening', lightingHint: 'storm glow', isGroupNonObserver: true, currentSpeakerId: 'Hero',
        );
        expect(richer, isNotEmpty);
        expect(richer.toLowerCase(), contains('watercolor'));
        // Consumption of richer (lighting/speaker injected in builder for the scene).
        expect(
          richer.toLowerCase(), anyOf(contains('evening'), contains('storm'), contains('hero')),
        );

        // The thin must forward userInstruction (box text) through ctx to the builder,
        // and the customPrompt scene distillation must strip <think> from recent messages.
        final instructed = await service.generateSmartPrompt(
          mode: ImageGenMode.customPrompt, style: 'photorealistic', characterDescription: 'silver hair, tall', personaName: 'User', personaText: 'the player', recentMessages: const [
            'First <think>secret</think> action here.', 'Second clean pose.', 'Third with </think> tail.',
          ], userInstruction:
              'focus on dramatic stormy lighting and her determined expression',
        );
        expect(instructed, isNotEmpty);
        expect(instructed.toLowerCase(), contains('photorealistic'));
        // userInstruction surfaced (via 'User guidance' in assembly).
        expect(
          instructed.toLowerCase(), anyOf(
            contains('dramatic stormy'), contains('determined expression'), contains('user guidance'),
          ),
        );
        // <think> content stripped, no artifacts in output.
        expect(instructed, isNot(contains('secret')));
        expect(instructed, isNot(contains('<think>')));
        expect(instructed, isNot(contains('</think>')));
        // Persona + char visual (no personality) present.
        expect(instructed, contains('User'));
        expect(instructed.toLowerCase(), contains('silver hair'));
      },
    );
  });
}

/// Storage double for prompt thin tests. Supplies *exact* concrete ImageGenSettings
/// (the subtype the thins do ` _storage.imageGenSettings.imageGen* ` on) + guard.
/// noSuchMethod for the large remainder of StorageService.
class _TestStorageForPrompt extends ChangeNotifier implements StorageService {
  final ImageGenSettings _imgSettings;
  _TestStorageForPrompt(this._imgSettings) {
    // The parameter type (ImageGenSettings) + field is the compile/runtime guard.
    // Callers passing something else won't compile against the double. This
    // prevents the subtype error from earlier gates (thins do typed access on
    // _storage.imageGenSettings.imageGen*).
  }

  @override
  ImageGenSettings get imageGenSettings => _imgSettings;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
