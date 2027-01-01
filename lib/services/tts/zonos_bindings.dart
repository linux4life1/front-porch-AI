// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

typedef _Open = Pointer<Void> Function(Pointer<Utf8>);
typedef _Release = void Function(Pointer<Void>);
typedef _Start = Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, double, int, int);
typedef _Read = int Function(Pointer<Void>, Pointer<Int16>, int);
typedef _Error = Pointer<Utf8> Function(Pointer<Void>);

typedef ZonosStartEmbedding = Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>, Pointer<Float>, Pointer<Utf8>, double);
typedef ZonosPlayEmbedding = Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>, Pointer<Float>, Pointer<Utf8>, double, int, int);

ZonosStartEmbedding? _optionalEmbedding(DynamicLibrary library) {
  if (!library.providesSymbol('fpai_zonos3_start_embedding')) return null;
  return library.lookupFunction<Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>, Pointer<Float>, Pointer<Utf8>, Float), ZonosStartEmbedding>(
    'fpai_zonos3_start_embedding',
  );
}

ZonosPlayEmbedding? _optionalEmbeddingPlayback(DynamicLibrary library) {
  const symbol = 'fpai_zonos3_play_embedding';
  if (!library.providesSymbol(symbol)) return null;
  return library.lookupFunction<Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>, Pointer<Float>, Pointer<Utf8>, Float, Int, Int), ZonosPlayEmbedding>(
    symbol,
  );
}

typedef ZonosDirected = Pointer<Void> Function(
  Pointer<Void>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Float>,
  Pointer<Utf8>,
  double,
  int,
  int,
  Pointer<Utf8>,
  double,
);

ZonosDirected? _optionalDirected(DynamicLibrary library) {
  const symbol = 'fpai_zonos3_directed';
  if (!library.providesSymbol(symbol)) return null;
  return library.lookupFunction<
    Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Float>, Pointer<Utf8>, Float, Int, Int, Pointer<Utf8>, Float),
    ZonosDirected
  >(symbol);
}

class ZonosBindings {
  final ZonosDirected? directed;

  final DynamicLibrary library;

  ZonosBindings._(this.library)
    : directed = _optionalDirected(library),
      startEmbedding = _optionalEmbedding(library),
      playEmbedding = _optionalEmbeddingPlayback(library),
      open = library.lookupFunction<_Open, _Open>('fpai_zonos3_open'),
      close = library.lookupFunction<Void Function(Pointer<Void>), _Release>('fpai_zonos3_close'),
      start = library.lookupFunction<Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, Float, Int, Int), _Start>(
        'fpai_zonos3_start',
      ),
      prepare = library
          .lookupFunction<Pointer<Void> Function(Pointer<Void>, Pointer<Float>, Int, Int), Pointer<Void> Function(Pointer<Void>, Pointer<Float>, int, int)>(
            'fpai_zonos3_prepare',
          ),
      embedding = library.lookupFunction<Int Function(Pointer<Void>, Pointer<Float>), int Function(Pointer<Void>, Pointer<Float>)>('fpai_zonos3_embedding'),
      read = library.lookupFunction<Int Function(Pointer<Void>, Pointer<Int16>, Int), _Read>('fpai_zonos3_read'),
      cancel = library.lookupFunction<Void Function(Pointer<Void>), _Release>('fpai_zonos3_cancel'),
      error = library.lookupFunction<_Error, _Error>('fpai_zonos3_error'),
      free = library.lookupFunction<Void Function(Pointer<Void>), _Release>('fpai_zonos3_job_free');

  final ZonosStartEmbedding? startEmbedding;
  final ZonosPlayEmbedding? playEmbedding;
  final Pointer<Void> Function(Pointer<Utf8>) open;
  final void Function(Pointer<Void>) close;
  final Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, double, int, int) start;
  final Pointer<Void> Function(Pointer<Void>, Pointer<Float>, int, int) prepare;
  final int Function(Pointer<Void>, Pointer<Float>) embedding;
  final int Function(Pointer<Void>, Pointer<Int16>, int) read;
  final void Function(Pointer<Void>) cancel;
  final Pointer<Utf8> Function(Pointer<Void>) error;
  final void Function(Pointer<Void>) free;

  static ZonosBindings? load() {
    final executableDir = p.dirname(Platform.resolvedExecutable);
    final path = switch (Abi.current()) {
      Abi.linuxX64 => p.join(executableDir, 'lib', 'libfpai_zonos3.so'),
      Abi.windowsX64 => p.join(executableDir, 'fpai_zonos3.dll'),
      Abi.macosX64 || Abi.macosArm64 => p.join(p.dirname(executableDir), 'Frameworks', 'libfpai_zonos3.dylib'),
      _ => null,
    };
    if (path == null) return null;
    try {
      final library = DynamicLibrary.open(path);
      if (library.lookupFunction<Int Function(), int Function()>('fpai_zonos3_abi')() != 2) {
        debugPrint('[ZONOS3] Runtime ABI does not match the app');
        return null;
      }
      if (library.lookupFunction<Int Function(), int Function()>('fpai_zonos3_cpu_supported')() == 0) {
        debugPrint('[ZONOS3] The installed runtime does not support this CPU');
        return null;
      }
      return ZonosBindings._(library);
    } on ArgumentError catch (error) {
      debugPrint('[ZONOS3] Could not load the bundled runtime: $error');
      return null;
    }
  }
}
