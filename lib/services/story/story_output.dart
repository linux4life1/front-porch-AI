// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:collection';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../tts/zonos_bindings.dart';
import 'story_audio.dart';

/// One device per reading session. The native ring holds one second of
/// audio. Backpressure limits synthesis to the current and prefetched clip.
class StoryOutput {
  StoryOutput._(DynamicLibrary lib, this._handle, this.rate)
    : _write = lib.lookupFunction<Int Function(Pointer<Void>, Pointer<Int16>, Int), int Function(Pointer<Void>, Pointer<Int16>, int)>(
        'fpai_zonos3_output_write',
      ),
      _position = lib.lookupFunction<Int64 Function(Pointer<Void>), int Function(Pointer<Void>)>('fpai_zonos3_output_position'),
      _pause = lib.lookupFunction<Void Function(Pointer<Void>, Int), void Function(Pointer<Void>, int)>('fpai_zonos3_output_pause'),
      _close = lib.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>('fpai_zonos3_output_close');

  final Pointer<Void> _handle;
  final int rate;
  final int Function(Pointer<Void>, Pointer<Int16>, int) _write;
  final int Function(Pointer<Void>) _position;
  final void Function(Pointer<Void>, int) _pause;
  final void Function(Pointer<Void>) _close;
  final _timeline = Queue<({int frame, void Function() notify})>();
  int _submitted = 0;
  Timer? _timer;

  static StoryOutput? open(int rate) {
    final lib = ZonosBindings.load()?.library;
    if (lib == null || !lib.providesSymbol('fpai_zonos3_output_open')) return null;
    final open = lib.lookupFunction<Pointer<Void> Function(Int), Pointer<Void> Function(int)>('fpai_zonos3_output_open');
    final handle = open(rate);
    if (handle == nullptr) throw StateError('Could not open the narration audio device.');
    return StoryOutput._(lib, handle, rate);
  }

  void pause(bool paused) => _pause(_handle, paused ? 1 : 0);

  int _tick() {
    final frame = _position(_handle);
    while (_timeline.isNotEmpty && _timeline.first.frame <= frame) {
      _timeline.removeFirst().notify();
    }
    return frame;
  }

  Future<void> append(StoryAudio clip, bool Function() active, void Function(StoryCue?) notify) async {
    final bytes = await clip.file.readAsBytes();
    if (!active()) return;
    if (ByteData.sublistView(bytes).getUint32(24, Endian.little) != rate) throw StateError('Speech speed changed. Restart narration.');
    final samples = Int16List.sublistView(bytes, 44);
    _timeline.add((frame: _submitted, notify: () => notify(null)));
    for (final cue in clip.cues) {
      _timeline.add((frame: _submitted + cue.ms * rate ~/ 1000, notify: () => notify(cue)));
    }
    _timer ??= Timer.periodic(const Duration(milliseconds: 16), (_) => _tick());
    final data = malloc<Int16>(samples.length);
    try {
      data.asTypedList(samples.length).setAll(0, samples);
      var sent = 0;
      while (sent < samples.length && active()) {
        final n = _write(_handle, data + sent, samples.length - sent);
        if (n < 0) throw StateError('The narration device stopped.');
        sent += n;
        _submitted += n;
        if (n == 0) await Future<void>.delayed(const Duration(milliseconds: 16));
      }
    } finally {
      malloc.free(data);
    }
  }

  Future<void> drain(bool Function() active) async {
    while (active()) {
      final position = _tick();
      if (position < 0) throw StateError('The narration device stopped.');
      if (position >= _submitted) {
        await Future<void>.delayed(const Duration(milliseconds: 60));
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 16));
    }
  }

  void close() {
    _timer?.cancel();
    _close(_handle);
  }
}
