// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

enum KoboldFailureKind { outOfMemory, unreadableModel, diedWhileAnswering, other }

class KoboldFailure {
  const KoboldFailure(this.kind, this.message);
  final KoboldFailureKind kind;

  final String message;
}

final RegExp _outOfMemory = RegExp(
  r'(CUDA|ROCm|HIP) error: out of memory|out of memory|OutOfDeviceMemory',
  caseSensitive: false,
);

final RegExp _working = RegExp(r'Processing Prompt|Generating \(');
final RegExp _done = RegExp(r'CtxLimit:\s*\d+');

KoboldFailure classifyKoboldExit({required List<String> log, required int? exitCode, required bool wasReady}) {
  final tail = log.length > 200 ? log.sublist(log.length - 200) : log;
  if (tail.any(_outOfMemory.hasMatch)) {
    return KoboldFailure(
      KoboldFailureKind.outOfMemory,
      wasReady
          ? 'KoboldCpp ran out of graphics memory while answering. Try a '
                'smaller context size, a smaller batch size, or a stronger '
                'cache compression.'
          : 'KoboldCpp ran out of graphics memory while loading the model. '
                'Try a smaller context size or a stronger cache compression.',
    );
  }
  if (!wasReady && exitCode == 2) {
    return const KoboldFailure(KoboldFailureKind.unreadableModel, 'KoboldCpp could not read the model file.');
  }
  if (wasReady && _answering(tail)) {
    return const KoboldFailure(
      KoboldFailureKind.diedWhileAnswering,
      'KoboldCpp stopped while answering, without saying why.',
    );
  }
  return KoboldFailure(
    KoboldFailureKind.other,
    wasReady
        ? 'KoboldCpp stopped (exit code $exitCode). The engine log says more.'
        : 'KoboldCpp stopped while loading the model (exit code $exitCode). '
              'The engine log says more.',
  );
}

bool _answering(List<String> log) {
  for (final line in log.reversed) {
    if (_done.hasMatch(line)) return false;
    if (_working.hasMatch(line)) return true;
  }
  return false;
}

bool kcppsRunsFlashAttention(Map<dynamic, dynamic> config) =>
    config.containsKey('noflashattention') ? config['noflashattention'] != true : config['flashattention'] != false;

bool koboldReplyFinishedIn(String output) => _done.hasMatch(output);

class KoboldOutputLines {
  String _pending = '';

  List<String> add(String chunk) {
    final lines = (_pending + chunk).split(RegExp(r'\r\n|\r|\n'));
    _pending = lines.removeLast();
    if (_pending.length > 4096) {
      _pending = _pending.substring(_pending.length - 4096);
    }
    return [...lines, if (_pending.isNotEmpty) _pending];
  }
}

bool koboldRetryWithoutFlashAttention({
  required KoboldFailure failure,
  required bool rocmWithFlashAttention,
  required bool alreadyMarked,
  bool replyFinished = false,
}) =>
    failure.kind == KoboldFailureKind.diedWhileAnswering && rocmWithFlashAttention && !alreadyMarked && !replyFinished;
