// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

class GGUFTensorInfo {
  const GGUFTensorInfo(this.name, this.dims, this.offset);
  final String name;
  final List<int> dims;
  final int offset;
}

class GGUFHeader {
  const GGUFHeader({required this.meta, required this.tensors, required this.dataStart});

  final Map<String, dynamic> meta;

  final List<GGUFTensorInfo> tensors;

  final int dataStart;

  Map<String, int> tensorSizes(int fileSize) {
    final order = [...tensors]..sort((a, b) => a.offset.compareTo(b.offset));
    final sizes = <String, int>{};
    for (var i = 0; i < order.length; i++) {
      final end = i + 1 < order.length ? order[i + 1].offset : fileSize - dataStart;
      sizes[order[i].name] = (end - order[i].offset).clamp(0, fileSize);
    }
    return sizes;
  }
}

class GGUFFileReader {
  static Map<String, dynamic>? parseMetadataBytes(Uint8List bytes) => parseHeaderBytes(bytes)?.meta;

  static const int _keptArrayLength = 4096;

  static GGUFHeader? parseHeaderBytes(Uint8List bytes, {void Function(String token)? onToken}) {
    final data = ByteData.sublistView(bytes);
    int offset = 0;

    if (bytes.length < 4) return null;
    final magic = utf8.decode(bytes.sublist(0, 4), allowMalformed: true);
    if (magic != 'GGUF') return null;
    offset += 4;

    if (offset + 4 > bytes.length) return null;
    final version = data.getUint32(offset, Endian.little);
    offset += 4;
    if (version > 3) return null;

    if (offset + 8 > bytes.length) return null;
    final tensorCount = data.getUint64(offset, Endian.little);
    offset += 8;

    if (offset + 8 > bytes.length) return null;
    final kvCount = data.getUint64(offset, Endian.little);
    offset += 8;

    final meta = <String, dynamic>{};
    var keysRead = 0;

    for (var i = 0; i < kvCount; i++) {
      if (offset + 8 > bytes.length) break;
      final keyLen = data.getUint64(offset, Endian.little);
      offset += 8;

      if (offset + keyLen > bytes.length) break;
      final key = utf8.decode(bytes.sublist(offset, offset + keyLen.toInt()), allowMalformed: true);
      offset += keyLen.toInt();

      if (offset + 4 > bytes.length) break;
      final valType = data.getUint32(offset, Endian.little);
      offset += 4;

      if (valType == 9) {
        if (offset + 4 > bytes.length) break;
        final arrType = data.getUint32(offset, Endian.little);
        offset += 4;
        if (offset + 8 > bytes.length) break;
        final arrLen = data.getUint64(offset, Endian.little).toInt();
        offset += 8;

        if (arrType == 8) {
          final isVocab = key == 'tokenizer.ggml.tokens';
          if (isVocab) meta[key] = arrLen;
          final tokenSink = isVocab ? onToken : null;
          var complete = true;
          for (var j = 0; j < arrLen; j++) {
            if (offset + 8 > bytes.length) {
              complete = false;
              break;
            }
            final len = data.getUint64(offset, Endian.little);
            if (len < 0 || len > bytes.length - offset - 8) {
              complete = false;
              break;
            }
            tokenSink?.call(utf8.decode(bytes.sublist(offset + 8, offset + 8 + len), allowMalformed: true));
            offset += 8 + len;
          }
          if (!complete || offset > bytes.length) break;
        } else {
          final elemSize = _scalarSize(arrType);
          if (elemSize == 0) break;
          if (arrLen < 0 || arrLen > (bytes.length - offset) ~/ elemSize) {
            break;
          }
          if (arrLen <= _keptArrayLength) {
            final values = <dynamic>[];
            for (var j = 0; j < arrLen; j++) {
              values.add(_readScalar(data, offset, bytes.length, arrType)!.value);
              offset += elemSize;
            }
            meta[key] = values.every((v) => v is int)
                ? List<int>.from(values)
                : values.every((v) => v is double)
                ? [for (final v in values) (v as double).toInt()]
                : values;
          } else {
            offset += arrLen * elemSize;
          }
        }
      } else {
        final result = _readScalar(data, offset, bytes.length, valType);
        if (result == null) break;
        meta[key] = result.value;
        offset = result.newOffset;
      }
      keysRead++;
    }

    final tensors = <GGUFTensorInfo>[];
    var tableComplete = keysRead == kvCount;
    if (tableComplete) {
      for (var i = 0; i < tensorCount; i++) {
        if (offset + 8 > bytes.length) {
          tableComplete = false;
          break;
        }
        final nameLen = data.getUint64(offset, Endian.little).toInt();
        offset += 8;
        if (offset + nameLen + 4 > bytes.length) {
          tableComplete = false;
          break;
        }
        final name = utf8.decode(bytes.sublist(offset, offset + nameLen), allowMalformed: true);
        offset += nameLen;
        final nDims = data.getUint32(offset, Endian.little);
        offset += 4;
        if (offset + 8 * nDims + 12 > bytes.length) {
          tableComplete = false;
          break;
        }
        final dims = [for (var d = 0; d < nDims; d++) data.getUint64(offset + 8 * d, Endian.little)];
        offset += 8 * nDims;
        offset += 4;
        tensors.add(GGUFTensorInfo(name, dims, data.getUint64(offset, Endian.little)));
        offset += 8;
      }
    }
    if (!tableComplete) tensors.clear();

    final alignment = toInt(meta['general.alignment'] ?? 32);
    final align = alignment > 0 ? alignment : 32;
    return GGUFHeader(
      meta: meta,
      tensors: tensors,
      dataStart: tensors.isEmpty ? 0 : (offset + align - 1) ~/ align * align,
    );
  }

  static int _scalarSize(int type) => switch (type) {
    0 || 1 || 7 => 1,
    2 || 3 => 2,
    4 || 5 || 6 => 4,
    10 || 11 || 12 => 8,
    _ => 0,
  };

  static _ScalarResult? _readScalar(ByteData data, int offset, int byteLength, int valType) {
    switch (valType) {
      case 0:
        if (offset + 1 > byteLength) return null;
        return _ScalarResult(data.getUint8(offset), offset + 1);
      case 1:
        if (offset + 1 > byteLength) return null;
        return _ScalarResult(data.getInt8(offset), offset + 1);
      case 2:
        if (offset + 2 > byteLength) return null;
        return _ScalarResult(data.getUint16(offset, Endian.little), offset + 2);
      case 3:
        if (offset + 2 > byteLength) return null;
        return _ScalarResult(data.getInt16(offset, Endian.little), offset + 2);
      case 4:
        if (offset + 4 > byteLength) return null;
        return _ScalarResult(data.getUint32(offset, Endian.little), offset + 4);
      case 5:
        if (offset + 4 > byteLength) return null;
        return _ScalarResult(data.getInt32(offset, Endian.little), offset + 4);
      case 6:
        if (offset + 4 > byteLength) return null;
        return _ScalarResult(data.getFloat32(offset, Endian.little), offset + 4);
      case 7:
        if (offset + 1 > byteLength) return null;
        return _ScalarResult(data.getUint8(offset) != 0, offset + 1);
      case 8:
        {
          if (offset + 8 > byteLength) return null;
          final strLen = data.getUint64(offset, Endian.little).toInt();
          offset += 8;
          if (offset + strLen > byteLength) return null;
          return _ScalarResult(
            utf8.decode(data.buffer.asUint8List(data.offsetInBytes + offset, strLen), allowMalformed: true),
            offset + strLen,
          );
        }
      case 10:
        if (offset + 8 > byteLength) return null;
        return _ScalarResult(data.getUint64(offset, Endian.little), offset + 8);
      case 11:
        if (offset + 8 > byteLength) return null;
        return _ScalarResult(data.getInt64(offset, Endian.little), offset + 8);
      case 12:
        if (offset + 8 > byteLength) return null;
        return _ScalarResult(data.getFloat64(offset, Endian.little), offset + 8);
    }
    return null;
  }

  static int toInt(dynamic v) => v is int ? v : int.tryParse(v.toString()) ?? 0;

  static List<int> toIntList(dynamic v) {
    if (v is List<int>) return v;
    if (v is List) {
      if (v.every((e) => e is int)) return List<int>.from(v);
      return v.map((e) => e is int ? e : int.tryParse(e.toString()) ?? 0).toList();
    }
    return [];
  }
}

class _ScalarResult {
  final dynamic value;
  final int newOffset;
  const _ScalarResult(this.value, this.newOffset);
}
