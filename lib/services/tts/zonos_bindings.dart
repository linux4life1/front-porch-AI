// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:developer' as developer;
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;

typedef _Open = Pointer<Void> Function(Pointer<Utf8>);
typedef _Release = void Function(Pointer<Void>);
typedef _Start =
    Pointer<Void> Function(
      Pointer<Void>,
      Pointer<Utf8>,
      Pointer<Utf8>,
      Pointer<Utf8>,
      double,
      int,
      int,
    );
typedef _Read = int Function(Pointer<Void>, Pointer<Int16>, int);
typedef _Error = Pointer<Utf8> Function(Pointer<Void>);

class ZonosBindings {
  ZonosBindings._(DynamicLibrary library)
    : open = library.lookupFunction<_Open, _Open>('fpai_zonos3_open'),
      close = library.lookupFunction<Void Function(Pointer<Void>), _Release>(
        'fpai_zonos3_close',
      ),
      start = library
          .lookupFunction<
            Pointer<Void> Function(
              Pointer<Void>,
              Pointer<Utf8>,
              Pointer<Utf8>,
              Pointer<Utf8>,
              Float,
              Int,
              Int,
            ),
            _Start
          >('fpai_zonos3_start'),
      prepare = library
          .lookupFunction<
            Pointer<Void> Function(Pointer<Void>, Pointer<Float>, Int, Int),
            Pointer<Void> Function(Pointer<Void>, Pointer<Float>, int, int)
          >('fpai_zonos3_prepare'),
      embedding = library
          .lookupFunction<
            Int Function(Pointer<Void>, Pointer<Float>),
            int Function(Pointer<Void>, Pointer<Float>)
          >('fpai_zonos3_embedding'),
      read = library
          .lookupFunction<
            Int Function(Pointer<Void>, Pointer<Int16>, Int),
            _Read
          >('fpai_zonos3_read'),
      cancel = library.lookupFunction<Void Function(Pointer<Void>), _Release>(
        'fpai_zonos3_cancel',
      ),
      error = library.lookupFunction<_Error, _Error>('fpai_zonos3_error'),
      free = library.lookupFunction<Void Function(Pointer<Void>), _Release>(
        'fpai_zonos3_job_free',
      );

  final Pointer<Void> Function(Pointer<Utf8>) open;
  final void Function(Pointer<Void>) close;
  final Pointer<Void> Function(
    Pointer<Void>,
    Pointer<Utf8>,
    Pointer<Utf8>,
    Pointer<Utf8>,
    double,
    int,
    int,
  )
  start;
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
      Abi.macosX64 || Abi.macosArm64 => p.join(
        p.dirname(executableDir),
        'Frameworks',
        'libfpai_zonos3.dylib',
      ),
      _ => null,
    };
    if (path == null) return null;
    try {
      final library = DynamicLibrary.open(path);
      if (library.lookupFunction<Int Function(), int Function()>(
            'fpai_zonos3_abi',
          )() !=
          2) {
        developer.log(
          'ZONOS3 runtime ABI does not match the app',
          name: 'tts.zonos3',
        );
        return null;
      }
      if (library.lookupFunction<Int Function(), int Function()>(
            'fpai_zonos3_cpu_supported',
          )() ==
          0) {
        developer.log(
          'The installed ZONOS3 runtime does not support this CPU',
          name: 'tts.zonos3',
        );
        return null;
      }
      return ZonosBindings._(library);
    } on ArgumentError catch (error) {
      developer.log(
        'Unable to load the bundled ZONOS3 runtime',
        name: 'tts.zonos3',
        error: error,
      );
      return null;
    }
  }
}
