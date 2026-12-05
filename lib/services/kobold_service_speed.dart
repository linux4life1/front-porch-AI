// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the speed test reads from the engine: its own speed line for each
// timing prompt, and how long each model took to load.

part of 'kobold_service.dart';

class _SpeedState {
  final KoboldSpeedLines lines = KoboldSpeedLines();
  final KoboldLoadClock loads = KoboldLoadClock();
}

final Expando<_SpeedState> _speedStates = Expando('fpai.koboldSpeed');

extension KoboldServiceSpeed on KoboldService {
  _SpeedState get _speed => _speedStates[this] ??= _SpeedState();

  Future<KoboldSpeed?> _timeTurn(int round) => _runSerialized(() async {
    final mark = _speed.lines.seen;
    await timeKoboldPrompt(_baseUrl, round, write: kKoboldTimingWrite, fullLength: true);
    return _speed.lines.after(mark);
  });

  Duration? loadTookFor(String model) => _speed.loads.lastFor(model);

  KoboldSpeed? get lastSpeed => _speed.lines.last;
}
