// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../tts/zonos_reference.dart';

// Zonos returns independent utterances with padding at both ends. Keep
// consonant attack and decay, but do not stack two long quiet tails.
// Only incremental playback uses this. Audiobook exports are unchanged.
Stream<Uint8List> trimReadingEdges(Stream<Uint8List> input, int rate) async* {
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in input) {
    bytes.add(chunk);
  }
  final pcm = bytes.takeBytes();
  final samples = Int16List.sublistView(pcm);
  var peak = 0;
  for (final sample in samples) {
    peak = math.max(peak, sample.abs());
  }
  final gate = math.max(2, peak ~/ 100);
  final first = samples.indexWhere((v) => v.abs() >= gate);
  if (first < 0) {
    yield pcm;
    return;
  }
  final last = samples.lastIndexWhere((v) => v.abs() >= gate);
  final start = math.max(0, first - rate * 30 ~/ 1000);
  final end = math.min(samples.length, last + 1 + rate * 65 ~/ 1000);
  yield Uint8List.sublistView(pcm, 2 * start, 2 * end);
}

typedef StoryCue = ({int ms, int start, int end});

class StoryAudio {
  StoryAudio(this.file, this.cues, {this.next});
  final int? next;
  final File file;
  final List<StoryCue> cues;

  StoryCue? at(int ms) {
    var low = 0, high = cues.length;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (cues[mid].ms <= ms) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low == 0 ? null : cues[low - 1];
  }
}

Future<void> discardStoryAudio(File file) async {
  try {
    if (await file.exists()) await file.delete();
  } on FileSystemException catch (error) {
    debugPrint('Could not clean up story audio: $error');
  }
}

// Only the current passage's 10 ms peak envelope is retained. Assign more
// speaking time to longer words, skipping quiet windows between phrases.
// These are estimates within a clip, never an engine-provided alignment.
class _Envelope {
  _Envelope(this.rate);
  final int rate;
  final peaks = <int>[];
  int count = 0;
  int peak = 0;

  void add(Uint8List pcm) {
    final samples = ByteData.sublistView(pcm);
    for (int i = 0; i < pcm.length; i += 2) {
      final window = count++ * 100 ~/ rate;
      if (window == peaks.length) peaks.add(0);
      final value = samples.getInt16(i, Endian.little).abs();
      if (value > peaks[window]) peaks[window] = value;
      if (value > peak) peak = value;
    }
  }

  Iterable<StoryCue> words(String text, int offset, int baseMs) sync* {
    final words = RegExp(r'\S+').allMatches(text).toList();
    if (words.isEmpty || peaks.isEmpty) return;
    final voiced = [
      for (var i = 0; i < peaks.length; i++)
        if (peaks[i] >= peak * .035) i,
    ];
    if (voiced.isEmpty) return;
    int weight(RegExpMatch word) => 2 + (word.end - word.start).clamp(1, 12);
    final total = words.fold<int>(0, (sum, w) => sum + weight(w));
    int done = 0;
    var previous = -1;
    for (final word in words) {
      final estimate = done * voiced.length ~/ total;
      var index = estimate;
      // Use a nearby onset after a measurable pause when available.
      // Stay within half a word to avoid borrowing the next word's onset.
      final radius = math.min(10, voiced.length ~/ (words.length * 2));
      for (var d = 0; d <= radius && done != 0; d++) {
        final early = estimate - d, late = estimate + d;
        if (early > previous && early > 0 && voiced[early] - voiced[early - 1] >= 5) {
          index = early;
          break;
        }
        if (late > previous && late > 0 && late < voiced.length && voiced[late] - voiced[late - 1] >= 5) {
          index = late;
          break;
        }
      }
      previous = math.max(previous, index);
      yield (ms: baseMs + voiced[previous] * 10, start: offset + word.start, end: offset + word.end);
      done += weight(word);
    }
  }
}

// Use one gain for a whole whisper. Measuring 10 ms windows keeps long
// pauses out of the level estimate and avoids pumping between syllables.
class _WhisperLevel {
  _WhisperLevel(this.rate);
  final int rate;
  final _energy = <int>[];
  int _count = 0, _peak = 0;

  void add(Uint8List pcm) {
    final samples = ByteData.sublistView(pcm);
    for (int i = 0; i < pcm.length; i += 2) {
      final sample = samples.getInt16(i, Endian.little);
      final window = _count++ * 100 ~/ rate;
      if (window == _energy.length) _energy.add(0);
      _energy[window] += sample * sample;
      _peak = math.max(_peak, sample.abs());
    }
  }

  double get gain {
    if (_peak == 0) return 1;
    final gate = _energy.reduce(math.max) * .01;
    double sum = 0;
    int windows = 0;
    for (final value in _energy) {
      if (value >= gate) {
        sum += value;
        windows++;
      }
    }
    // Aim for -21 dBFS active RMS. Limit both correction and peaks, so a
    // breath stays soft and a sharp consonant has at least 1 dB headroom.
    final rms = math.sqrt(sum / (windows * rate / 100));
    return math.min((2920 / rms).clamp(.5, 2.5), 29200 / _peak);
  }
}

/// Incremental, mono PCM16 WAV. Only publish after the header and all
/// passages have been written. The caller owns the returned temp file.
class StoryAudioWriter {
  StoryAudioWriter._(this._file, this._out, this.timed);
  final File _file;
  final RandomAccessFile _out;
  final bool timed;
  int _bytes = 0;
  int? _rate;
  final _cues = <StoryCue>[];

  static Future<StoryAudio?> render({required bool timed, required bool Function() current, required Future<void> Function(StoryAudioWriter) write}) async {
    final file = File('${Directory.systemTemp.path}/fpai-story-${DateTime.now().microsecondsSinceEpoch}-${identityHashCode(write)}.wav');
    await file.create(exclusive: true);
    bool keep = false;
    try {
      final out = await file.open(mode: FileMode.write);
      final writer = StoryAudioWriter._(file, out, timed);
      try {
        await out.setPosition(44);
        await write(writer);
        if (!current() || writer._bytes == 0) return null;
        await out.setPosition(0);
        await out.writeFrom(zonosWavHeader(writer._bytes, writer._rate!).buffer.asUint8List());
      } finally {
        await out.close();
      }
      if (!current()) return null;
      keep = true;
      return StoryAudio(writer._file, writer._cues);
    } finally {
      if (!keep) await discardStoryAudio(file);
    }
  }

  Future<void> append(Stream<Uint8List> chunks, int rate, String text, int offset, bool Function() current, {bool whisper = false}) async {
    if (rate <= 0 || (_rate != null && _rate != rate)) throw const FormatException('Voice sample rate changed during narration.');
    _rate = rate;
    final base = _bytes;
    final envelope = timed ? _Envelope(rate) : null;
    final level = whisper ? _WhisperLevel(rate) : null;
    await for (final chunk in chunks) {
      if (!current()) return;
      if (chunk.length.isOdd) throw const FormatException('Incomplete PCM sample.');
      if (_bytes + chunk.length > 0xffffffff - 36) throw const FormatException('This audiobook exceeds the WAV size limit.');
      envelope?.add(chunk);
      level?.add(chunk);
      await _out.writeFrom(chunk);
      _bytes += chunk.length;
    }
    if (!current()) return;
    if (_bytes == base) throw StateError('The speech engine returned no audio.');
    if (level != null) await _balance(base, level.gain, current);
    if (envelope != null) _cues.addAll(envelope.words(text, offset, base * 500 ~/ rate));
  }

  // Revisit only the current passage in the unpublished WAV. The reader
  // and export share this path, without retaining a scene of PCM in RAM.
  Future<void> _balance(int start, double gain, bool Function() current) async {
    if (gain == 1) return;
    for (int pos = start; pos < _bytes && current();) {
      await _out.setPosition(44 + pos);
      final size = math.min(65536, _bytes - pos);
      final bytes = await _out.read(size);
      if (bytes.length != size) throw const FormatException('Incomplete whisper audio.');
      final data = ByteData.sublistView(bytes);
      for (int i = 0; i < size; i += 2) {
        data.setInt16(i, (data.getInt16(i, Endian.little) * gain).round(), Endian.little);
      }
      await _out.setPosition(44 + pos);
      await _out.writeFrom(bytes);
      pos += size;
    }
  }

  Future<void> appendWav(File file, String text, int offset, bool Function() current) async {
    final data = ByteData.sublistView(await file.readAsBytes());
    int u16(int i) => data.getUint16(i, Endian.little);
    int u32(int i) => data.getUint32(i, Endian.little);
    if (data.lengthInBytes < 44 || data.getUint32(0) != 0x52494646 || data.getUint32(8) != 0x57415645) {
      throw const FormatException('Choose a WAV speech engine such as ZONOS3 for this audiobook.');
    }
    int fmt = 0, start = 0, size = 0;
    for (int i = 12; i + 8 <= data.lengthInBytes;) {
      final n = u32(i + 4);
      if (data.getUint32(i) == 0x666d7420 && n >= 16) fmt = i + 8;
      if (data.getUint32(i) == 0x64617461) {
        start = i + 8;
        size = n == 0xffffffff ? data.lengthInBytes - start : n;
        break;
      }
      i += 8 + n + n % 2;
    }
    if (fmt == 0 || start == 0 || size == 0 || start + size > data.lengthInBytes || u16(fmt) != 1) throw const FormatException('Invalid PCM WAV.');
    final bits = u16(fmt + 14), channels = u16(fmt + 2), stride = u16(fmt + 12);
    if ((bits != 8 && bits != 16 && bits != 24 && bits != 32) || channels < 1 || channels > 2 || stride != channels * bits ~/ 8 || size % stride != 0) {
      throw const FormatException('Unsupported PCM format.');
    }
    int sample(int i) => bits == 8 ? (data.getUint8(i) - 128) << 8 : data.getInt16(i + bits ~/ 8 - 2, Endian.little);
    final pcm = ByteData(2 * (size ~/ stride));
    for (int i = 0; i < size; i += stride) {
      final left = sample(start + i);
      pcm.setInt16(2 * (i ~/ stride), channels == 1 ? left : (left + sample(start + i + bits ~/ 8)) ~/ 2, Endian.little);
    }
    await append(Stream.value(pcm.buffer.asUint8List()), u32(fmt + 4), text, offset, current);
  }
}
