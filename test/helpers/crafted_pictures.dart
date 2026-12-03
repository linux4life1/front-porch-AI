// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'huge_png.dart';

const List<int> _pngSignature = [137, 80, 78, 71, 13, 10, 26, 10];

Uint8List _u32(int v) => (ByteData(4)..setUint32(0, v)).buffer.asUint8List();

List<int> pngChunk(String type, List<int> data) {
  final body = [...type.codeUnits, ...data];
  return [..._u32(data.length), ...body, ..._u32(pngCrc32(body))];
}

List<int> pngHeader(int width, int height, {int depth = 8, int color = 6, int interlace = 0}) =>
    pngChunk('IHDR', [..._u32(width), ..._u32(height), depth, color, 0, 0, interlace]);

Uint8List zeroZlib(int size) {
  final out = BytesBuilder(copy: false);
  final sink = ZLibEncoder(level: 9).startChunkedConversion(ByteConversionSinkAdapter(out));
  final block = Uint8List(1 << 20);
  var left = size;
  while (left > 0) {
    final n = left < block.length ? left : block.length;
    sink.add(n == block.length ? block : Uint8List(n));
    left -= n;
  }
  sink.close();
  return out.toBytes();
}

class ByteConversionSinkAdapter extends ByteConversionSinkBase {
  ByteConversionSinkAdapter(this.out);

  final BytesBuilder out;

  @override
  void add(List<int> chunk) => out.add(chunk);

  @override
  void close() {}
}

Uint8List pngBomb({int width = 64, int height = 64, required int inflated}) => Uint8List.fromList([
  ..._pngSignature,
  ...pngHeader(width, height),
  ...pngChunk('IDAT', zeroZlib(inflated)),
  ...pngChunk('IEND', const []),
]);

Uint8List pngWithExtra(int width, int height, {int extra = 0}) =>
    pngBomb(width: width, height: height, inflated: height * (1 + width * 4) + extra);

Uint8List apng({int frames = 1, int frameWidth = 4, int frameHeight = 4, int width = 4, int height = 4}) {
  final out = <int>[
    ..._pngSignature,
    ...pngHeader(width, height),
    ...pngChunk('acTL', [..._u32(frames), ..._u32(0)]),
  ];
  for (var i = 0; i < frames; i++) {
    out.addAll(
      pngChunk('fcTL', [
        ..._u32(i * 2),
        ..._u32(frameWidth),
        ..._u32(frameHeight),
        ..._u32(0),
        ..._u32(0),
        0,
        0,
        0,
        0,
        1,
        0,
        0,
      ]),
    );
  }
  out
    ..addAll(pngChunk('IDAT', zeroZlib(height * (1 + width * 4))))
    ..addAll(pngChunk('IEND', const []));
  return Uint8List.fromList(out);
}

Uint8List pngWithTwoHeaders({
  int firstWidth = 4,
  int firstHeight = 4,
  int secondWidth = 16000,
  int secondHeight = 16000,
}) => Uint8List.fromList([
  ..._pngSignature,
  ...pngHeader(firstWidth, firstHeight),
  ...pngHeader(secondWidth, secondHeight),
  ...pngChunk('IDAT', zeroZlib(firstHeight * (1 + firstWidth * 4))),
  ...pngChunk('IEND', const []),
]);

Uint8List _u32le(int v) => (ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List();

Uint8List tinyJpeg(int width, int height) => Uint8List.fromList([
  0xFF, 0xD8, //
  0xFF, 0xE0, 0x00, 0x08, 0x4A, 0x46, 0x49, 0x46, 0x00, 0x00, //
  0xFF, 0xC0, 0x00, 0x11, 0x08, height >> 8, height & 0xFF, width >> 8,
  width & 0xFF, 0x03, 0x01, 0x22, 0x00, 0x02, 0x11, 0x01, 0x03, 0x11, 0x01,
  0xFF, 0xD9,
]);

Uint8List jpegWithHiddenFrame(Uint8List jpeg, int width, int height) {
  final hiddenBody = [
    0x11, 0x08, height >> 8, height & 0xFF, width >> 8, width & 0xFF, //
    0x03, 0x01, 0x22, 0x00, 0x02, 0x11, 0x01, 0x03, 0x11, 0x01,
  ];
  return Uint8List.fromList([
    0xFF, 0xD8, //
    0xFF, 0xF0, 0x00, 0x05, 0xFF, 0xC0, 0x00, //
    ...hiddenBody,
    ...jpeg.sublist(2),
  ]);
}

List<int> _riffChunk(String type, List<int> data) => [
  ...type.codeUnits,
  ..._u32le(data.length),
  ...data,
  if (data.length.isOdd) 0,
];

Uint8List _riff(List<int> chunks) =>
    Uint8List.fromList([...'RIFF'.codeUnits, ..._u32le(4 + chunks.length), ...'WEBP'.codeUnits, ...chunks]);

List<int> vp8l(int width, int height) => _riffChunk('VP8L', [
  0x2F,
  ..._u32le((width - 1) | ((height - 1) << 14)),
  ...List.filled(7, 0), // the bit reader reads ahead of the header
]);

Uint8List webpChunks(List<List<int>> chunks) => _riff([for (final c in chunks) ...c]);

Uint8List webpLossyTopBits(int width, int height) => _riff(
  _riffChunk('VP8 ', [
    0x10, 0, 0, 0x9D, 0x01, 0x2A, //
    width & 0xFF, width >> 8, height & 0xFF, height >> 8,
    ...List.filled(44, 0),
  ]),
);

Uint8List webpAnimated() => _riff([
  ..._riffChunk('VP8X', [0x02, 0, 0, 0, 63, 0, 0, 63, 0, 0]),
  ..._riffChunk('ANIM', [0, 0, 0, 0, 0, 0]),
  ..._riffChunk('ANMF', List.filled(16, 0)),
]);
