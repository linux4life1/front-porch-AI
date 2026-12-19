// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:isolate';
import 'dart:typed_data';

const zonosReferenceMaxBytes = 6 * 1024 * 1024;

typedef ZonosReference = ({Float32List samples, ByteData wave, int rate});

Future<ZonosReference> parseZonosReference(Uint8List bytes) => Isolate.run(() => readZonosReference(bytes));

ZonosReference readZonosReference(Uint8List bytes) {
  if (bytes.length < 44 || bytes.length > zonosReferenceMaxBytes) throw const FormatException('Invalid WAV file size');
  final wave = ByteData.sublistView(bytes);
  int u16(int offset) => wave.getUint16(offset, Endian.little);
  int u32(int offset) => wave.getUint32(offset, Endian.little);
  if (wave.getUint32(0) != 0x52494646 || wave.getUint32(8) != 0x57415645 || u32(4) != bytes.length - 8) {
    throw const FormatException('Choose a RIFF WAV reference');
  }

  int? format;
  int? audio;
  int? audioBytes;
  for (var at = 12; at + 8 <= bytes.length;) {
    final id = wave.getUint32(at);
    final size = u32(at + 4);
    final start = at + 8;
    at = start + size + (size.isOdd ? 1 : 0);
    if (at > bytes.length) throw const FormatException('The WAV reference has an incomplete chunk');
    if (id == 0x666d7420 && size >= 16) format ??= start;
    if (id == 0x64617461 && audio == null) {
      audio = start;
      audioBytes = size;
    }
  }
  if (format == null || audio == null || audioBytes == null) throw const FormatException('The WAV reference is missing audio data');
  final channels = u16(format + 2);
  final rate = u32(format + 4);
  final stride = channels * 2;
  if (u16(format) != 1 ||
      u16(format + 14) != 16 ||
      (channels != 1 && channels != 2) ||
      u16(format + 12) != stride ||
      rate < 8000 ||
      rate > 48000 ||
      audioBytes % stride != 0) {
    throw const FormatException('Choose a 16-bit PCM WAV at 8–48 kHz with one or two channels');
  }

  final frames = audioBytes ~/ stride;
  if (frames < rate || frames > rate * 30) throw const FormatException('Choose a recording between 1 and 30 seconds');
  final samples = Float32List(frames);
  final canonical = zonosWavHeader(frames * 2, rate, dataSize: frames * 2);
  var peak = 0;
  for (var frame = 0; frame < frames; frame++) {
    final at = audio + frame * stride;
    var sample = wave.getInt16(at, Endian.little);
    if (channels == 2) sample = (sample + wave.getInt16(at + 2, Endian.little)) ~/ 2;
    final amplitude = sample.abs();
    if (amplitude > peak) peak = amplitude;
    samples[frame] = sample / 32768;
    canonical.setInt16(44 + frame * 2, sample, Endian.little);
  }
  if (peak < 256) throw const FormatException('The WAV reference is too quiet');
  return (samples: samples, wave: canonical, rate: rate);
}

ByteData zonosWavHeader(int bytes, int rate, {int dataSize = 0}) => ByteData(44 + dataSize)
  ..setUint32(0, 0x52494646)
  ..setUint32(4, bytes + 36, Endian.little)
  ..setUint32(8, 0x57415645)
  ..setUint32(12, 0x666d7420)
  ..setUint32(16, 16, Endian.little)
  ..setUint16(20, 1, Endian.little)
  ..setUint16(22, 1, Endian.little)
  ..setUint32(24, rate, Endian.little)
  ..setUint32(28, rate * 2, Endian.little)
  ..setUint16(32, 2, Endian.little)
  ..setUint16(34, 16, Endian.little)
  ..setUint32(36, 0x64617461)
  ..setUint32(40, bytes, Endian.little);
