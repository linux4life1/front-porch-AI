// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:ffi';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:front_porch_ai/models/zonos_accent.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/tts/zonos_engine.dart';
import 'package:front_porch_ai/services/tts/voice_creation/voice_creation.dart';
import 'package:front_porch_ai/services/tts/voice_creation/voice_creation_worker.dart';
import 'package:front_porch_ai/app/startup_phases.dart'
    show installSignalHandlers;

void require(bool condition, String message) {
  if (!condition) throw StateError(message);
}

// Small hosted Macs cannot admit a full generation. In the interruption
// fixture only, supply the admission budget for a short worker startup.
// The driver records real available memory, interrupts during loading and
// rejects a completed generation. All helper and teardown code stays real.
class _StartupOnlyWorker extends VoiceCreationWorker {
  @override
  Future<({int memory, int disk})> capacity(Directory directory) async {
    final measured = await super.capacity(directory);
    final budget = VoiceDesigner.qwen.memoryGiB << 30;
    stdout.writeln(
      'Startup-only fixture: ${measured.memory} bytes available, '
      '$budget byte test budget. No full inference.',
    );
    return (memory: budget, disk: measured.disk);
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final root = Platform.environment['FPAI_ZONOS3_PROBE_ROOT'];
  final output = Platform.environment['FPAI_ZONOS3_PROBE_RESULT'];
  if (root == null || output == null) exit(2);
  final storage = StorageService.sandbox(root);
  final engine = ZonosEngine(storage);
  var result = 1;
  try {
    final mode = Platform.environment['FPAI_ZONOS3_PROBE_MODE'];
    final String message;
    if (mode == 'creator-lifetime') {
      installSignalHandlers();
      final creator = VoiceCreation(
        modelDirectory: () => storage.modelsDir,
        renderer: engine,
        worker: Platform.environment['FPAI_CREATOR_STARTUP_ONLY'] == '1'
            ? _StartupOnlyWorker()
            : null,
        liveSpeech: () => false,
        onChanged: () {},
      );
      final job = creator
          .generate(
            'probe',
            'draft',
            'take',
            VoiceDesigner.qwen,
            'A warm alto with clear diction.',
          )
          .then<void>(
            (_) {
              throw StateError('Expected shutdown during generation.');
            },
            onError: (Object error) {
              if (error is! VoiceGenerationInterrupted) throw error;
            },
          );
      final stop = File('$output.stop');
      Future<void> closeOnRequest() async {
        while (!await stop.exists()) {
          await Future<void>.delayed(const Duration(milliseconds: 30));
        }
        await VoiceCreation.stopAll();
      }

      await Future.wait<void>([job, closeOnRequest()], eagerError: true);
      require(!creator.active, 'Shutdown returned with an active creator.');
      message = 'Creator shutdown completed.';
    } else if (mode == 'missing-runtime') {
      require(
        !engine.supported,
        'The unavailable runtime was reported as supported.',
      );
      require(
        !await engine.isAvailable,
        'The unavailable runtime was reported as ready.',
      );
      message = 'release bundle safely rejected the unavailable runtime.';
    } else if (mode == 'missing-pack') {
      require(
        engine.supported,
        'The bundled runtime was not detected with the model pack absent.',
      );
      require(
        !await engine.isAvailable,
        'The missing model pack was reported as ready.',
      );
      message = 'release bundle detected the runtime and reported the model pack missing.';
    } else {
      require(
        engine.supported,
        'The release executable could not load its ZONOS3 runtime.',
      );
      require(
        await engine.isAvailable,
        'The built-in model-pack verifier did not accept the test pack.',
      );
      message = await verifyAudio(engine);
    }
    await File(output).writeAsString('${Abi.current()} $message\n');
    result = 0;
  } catch (error, stack) {
    await File(output).writeAsString('$error\n$stack\n');
  } finally {
    await engine.shutdown();
  }
  exit(result);
}

Future<String> verifyAudio(ZonosEngine engine) async {
  if (Platform.isLinux) {
    // Stop a live stream inside the Flutter process. A standalone native
    // smoke test cannot detect a collision with the engine's unwinder.
    final firstChunk = await engine
        .pcm('$zonosPreviewLine $zonosPreviewLine', 'savannah')
        .first;
    require(firstChunk.isNotEmpty, 'No audio before cancelling the preview.');
    await engine.cancel();
  }
  final neutral = await engine.generateWav(
    zonosPreviewLine,
    'savannah',
    zonosSampleRate,
  );
  final steered = await engine.generateWav(
    zonosPreviewLine,
    'savannah',
    zonosSampleRate,
    accent: (kind: ZonosAccentKind.irish, strength: 2.0),
  );
  require(
    neutral != null && steered != null,
    'Synthesis did not produce WAV output.',
  );
  try {
    final voice = await engine.importVoice(
      'Bundle smoke',
      await neutral!.readAsBytes(),
      () => true,
    );
    require(
      voice != null && voice.id.startsWith('zonos-ref-'),
      'WAV import did not produce a reusable voice.',
    );
    final clonePcm = await engine
        .pcm(zonosPreviewLine, voice!.id)
        .fold(0, (bytes, chunk) => bytes + chunk.length);
    require(
      clonePcm > zonosSampleRate * 2,
      'The imported voice did not produce a complete utterance.',
    );
    final neutralHash = await sha256.bind(neutral.openRead()).first;
    final steeredHash = await sha256.bind(steered!.openRead()).first;
    require(
      neutralHash != steeredHash,
      'The accented WAV matched the neutral WAV.',
    );
    return 'release bundle verified WAV synthesis, accent steering, and reference import.';
  } finally {
    await neutral?.delete();
    await steered?.delete();
  }
}
