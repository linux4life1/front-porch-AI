// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;

typedef _Open = Pointer<Void> Function(Pointer<Utf8>);
typedef _Release = void Function(Pointer<Void>);
typedef _Start = Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, double, int, int);
typedef _Read = int Function(Pointer<Void>, Pointer<Int16>, int);
typedef _Error = Pointer<Utf8> Function(Pointer<Void>);

class ZonosBindings {
  ZonosBindings._(DynamicLibrary library)
    : open = library.lookupFunction<_Open, _Open>('fpai_zonos3_open'),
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
    if (!Platform.isLinux) return null;
    try {
      final library = DynamicLibrary.open(p.join(p.dirname(Platform.resolvedExecutable), 'lib', 'libfpai_zonos3.so'));
      if (library.lookupFunction<Int Function(), int Function()>('fpai_zonos3_abi')() != 2 ||
          library.lookupFunction<Int Function(), int Function()>('fpai_zonos3_cpu_supported')() == 0) {
        return null;
      }
      return ZonosBindings._(library);
    } on ArgumentError {
      return null;
    }
  }
}
