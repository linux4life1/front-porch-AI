// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/kobold/kobold.dart';
import 'package:front_porch_ai/utils/utils.dart';

void main() {
  group('VramEstimator', () {
    group('estimateVramNeeded', () {
      test(
        'weights, explicit KV bytes and context growth all move the estimate', () {
          final fileSize = 4 * 1024 * 1024 * 1024; // 4 GB

          final vramMb = VramEstimator.estimateVramNeeded(
            fileSizeBytes: fileSize, paramCountB: 7.0,
          );
          expect(vramMb, greaterThan(4000));
          expect(vramMb, lessThan(5000));

          // 2 GB weights + 8192 tokens at 1KB each.
          final withKv = VramEstimator.estimateVramNeeded(
            fileSizeBytes: 2 * 1024 * 1024 * 1024, contextSize: 8192, kvBytesPerToken: 1024,
          );
          expect(withKv, closeTo(2110, 50));

          final small = VramEstimator.estimateVramNeeded(
            fileSizeBytes: fileSize, contextSize: 4096, kvBytesPerToken: 1024,
          );
          final large = VramEstimator.estimateVramNeeded(
            fileSizeBytes: fileSize, contextSize: 32768, kvBytesPerToken: 1024,
          );
          expect(large, greaterThan(small));
        },
      );
    });

    group('getFitStatus', () {
      // The 2GB-headroom boundary is the interesting edge: exactly 2048MB of
      // headroom still fits, one MB less than that is tight.
      test(
        'headroom decides fits, tight or exceeds, including the 2GB edge', () {
          expect(
            VramEstimator.getFitStatus(neededMb: 4000, availableMb: 8192), equals(VramFitStatus.fits),
          );
          expect(
            VramEstimator.getFitStatus(neededMb: 6500, availableMb: 8192), equals(VramFitStatus.tight),
          );
          expect(
            VramEstimator.getFitStatus(neededMb: 10000, availableMb: 8192), equals(VramFitStatus.exceeds),
          );
          expect(
            VramEstimator.getFitStatus(neededMb: 4000, availableMb: 0), equals(VramFitStatus.exceeds),
          );
          expect(
            VramEstimator.getFitStatus(neededMb: 6144, availableMb: 8192), equals(VramFitStatus.fits),
          );
          expect(
            VramEstimator.getFitStatus(neededMb: 6145, availableMb: 8192), equals(VramFitStatus.tight),
          );
        },
      );
    });

    group('VramFitStatus descriptions', () {
      test('each status names its own condition', () {
        expect(VramFitStatus.fits.description(4000, 8192), contains('GB free'));
        expect(VramFitStatus.tight.description(7000, 8192), contains('tight'));
        expect(
          VramFitStatus.exceeds.description(10000, 8192), contains('over'),
        );
      });
    });

    group('formatVramEstimate', () {
      test('switches units at the GB boundary', () {
        expect(VramEstimator.formatVramEstimate(512), equals('512 MB'));
        expect(VramEstimator.formatVramEstimate(4096), equals('4.00 GB'));
      });
    });
  });

  group('QuantType', () {
    test('reads the quant out of a filename and prices it per param', () {
      expect(
        QuantType.fromFilename('model-Q4_K_M.gguf'), equals(QuantType.q4K),
      );
      expect(
        QuantType.fromFilename('model-Q5_K_S.gguf'), equals(QuantType.q5K),
      );
      expect(QuantType.fromFilename('model-Q8_0.gguf'), equals(QuantType.q8_0));
      expect(QuantType.fromFilename('model-Q2_K.gguf'), equals(QuantType.q2K));
      expect(
        QuantType.fromFilename('model-IQ2_XXS.gguf'), equals(QuantType.iq2XXS),
      );
      expect(QuantType.fromFilename('model-FP16.gguf'), equals(QuantType.fp16));
      expect(
        QuantType.fromFilename('model-unknown.gguf'), equals(QuantType.unknown),
      );

      expect(QuantType.q4K.bytesPerParam, closeTo(0.56, 0.01));
      expect(QuantType.q8_0.bytesPerParam, closeTo(0.99, 0.01));
      expect(QuantType.fp16.bytesPerParam, closeTo(2.0, 0.01));
    });
  });

  group('GGUFModelInfo', () {
    test('offloading experts moves the GPU weight ratio with the vocabulary', () {
      // A dense model keeps every weight on the card.
      final dense = GGUFModelInfo(
        nLayers: 32, nHeads: 32, nKvHeads: 8, nEmbd: 4096, kvBytesPerToken: 8192,
      );
      expect(dense.gpuWeightRatioWhenOffloadingExperts, equals(1.0));

      GGUFModelInfo moe({int? nVocab}) => GGUFModelInfo(
        nLayers: 28, nHeads: 16, nKvHeads: 4, nEmbd: 2560, kvBytesPerToken: 3584, expertCount: 64, expertUsedCount: 4, expertFfnDim: 6912, nVocab: nVocab,
      );

      // A large vocabulary stays on the GPU, so the ratio beats the per-layer one.
      final perLayer = moe().gpuWeightRatioWhenOffloadingExperts;
      final gpuRatio = moe(nVocab: 32768).gpuWeightRatioWhenOffloadingExperts;
      expect(gpuRatio, greaterThan(perLayer));
      expect(gpuRatio, greaterThan(0.06));

      // With a tiny vocabulary the embedding is negligible and the ratio
      // converges on the per-layer figure.
      GGUFModelInfo mixtral({int? nVocab}) => GGUFModelInfo(
        nLayers: 32, nHeads: 32, nKvHeads: 8, nEmbd: 4096, kvBytesPerToken: 8192, expertCount: 8, expertUsedCount: 2, expertFfnDim: 14336, nVocab: nVocab,
      );
      final mixPerLayer = mixtral().gpuWeightRatioWhenOffloadingExperts;
      expect(mixPerLayer, closeTo(0.272, 0.001));
      expect(
        mixtral(nVocab: 100).gpuWeightRatioWhenOffloadingExperts, closeTo(mixPerLayer, 0.01),
      );
    });
  });

  group('koboldLoad', () {
    final gemmaLayers = [
      ...List.filled(25, const GGUFKvLayer(4096, 4096, sliding: true)), ...List.filled(5, const GGUFKvLayer(2048, 2048)),
    ];
    GGUFModelInfo gemmaLike() => GGUFModelInfo(
      nLayers: 30, nHeads: 16, nKvHeads: 8, nEmbd: 2816, kvBytesPerToken: 46080, expertCount: 128, expertUsedCount: 8, expertFfnDim: 1792, slidingWindow: 1024, keyLength: 512, swaHeadDim: 256,
      kvLayers: gemmaLayers,
    );

    int kvMb(GGUFModelInfo info, {required int context, required bool swa}) =>
        koboldLoad(
          info: info, fileSizeBytes: 17 * 1024 * 1024 * 1024, contextSize: context, batchSize: 512, cacheSizeFactor: KvQuant.f16.sizeFactor, slidingWindowOn: swa, flashAttention: true,
          backend: KoboldMemoryBackend.cuda,
        ).cacheMb;

    // Sliding layers hold the window plus one batch and 128 cells; full layers
    // hold the whole context plus 128, rounded up to 256.
    test('a sliding-window model caches the window on sliding layers only', () {
      expect(kvMb(gemmaLike(), context: 8192, swa: true), 490);
      expect(kvMb(gemmaLike(), context: 8192, swa: false), 1815);
      // Growing the context grows only the full layers.
      expect(kvMb(gemmaLike(), context: 24576, swa: true), 810);
    });

    GGUFModelInfo qwenHybrid() => GGUFModelInfo(
      nLayers: 24, nHeads: 16, nKvHeads: 4, nEmbd: 2560, kvBytesPerToken: 6 * 2048, expertCount: 64, expertUsedCount: 4, expertFfnDim: 5120, nVocab: 151936, keyLength: 128,
      kvLayers: List.filled(6, const GGUFKvLayer(1024, 1024)),
    );

    test(
      'a hybrid model caches only its attention layers and ignores sliding', () {
        expect(kvMb(qwenHybrid(), context: 8192, swa: false), 99);
        expect(kvMb(qwenHybrid(), context: 8192, swa: true), 99);
      },
    );

    test('uses gpuWeightRatioWhenOffloadingExperts when moeExpertsOnCpu', () {
      final info = GGUFModelInfo(
        nLayers: 28, nHeads: 16, nKvHeads: 4, nEmbd: 2560, kvBytesPerToken: 3584, expertCount: 64, expertUsedCount: 4, expertFfnDim: 6912, nVocab: 32768,
      );

      KoboldLoad load({required bool expertsOnCpu}) => koboldLoad(
        info: info, fileSizeBytes: 12 * 1024 * 1024 * 1024, contextSize: 8192, batchSize: 512, cacheSizeFactor: KvQuant.f16.sizeFactor, slidingWindowOn: false, flashAttention: true,
        backend: KoboldMemoryBackend.cuda, moeCpuBlocks: expertsOnCpu ? info.nLayers : 0,
      );
      int weightsOnCard(KoboldLoad l) => l.modelMb + l.expertsMb;

      final resultWithOffload = load(expertsOnCpu: true);
      final resultNoOffload = load(expertsOnCpu: false);

      expect(
        weightsOnCard(resultWithOffload), lessThan(weightsOnCard(resultNoOffload)),
      );
      expect(resultWithOffload.cardMb, lessThan(resultNoOffload.cardMb));
    });
  });

  group('DownloadTaskState', () {
    test('each state reports its own lifecycle flags', () {
      expect(DownloadTaskState.downloading.isActive, isTrue);
      expect(DownloadTaskState.verifying.isActive, isTrue);
      expect(DownloadTaskState.pending.isActive, isFalse);
      expect(DownloadTaskState.paused.isActive, isFalse);

      expect(DownloadTaskState.completed.isTerminal, isTrue);
      expect(DownloadTaskState.failed.isTerminal, isTrue);
      expect(DownloadTaskState.cancelled.isTerminal, isTrue);
      expect(DownloadTaskState.downloading.isTerminal, isFalse);

      expect(DownloadTaskState.paused.canResume, isTrue);
      expect(DownloadTaskState.failed.canResume, isTrue);
      expect(DownloadTaskState.completed.canResume, isFalse);
      expect(DownloadTaskState.downloading.canResume, isFalse);
    });
  });
}
