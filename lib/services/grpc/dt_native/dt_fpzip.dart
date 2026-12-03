// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Front Porch AI is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with Front Porch AI. If not, see <https://www.gnu.org/licenses/>.

import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;

class DtFpzipUnavailableException implements Exception {
  final String message;
  DtFpzipUnavailableException(this.message);
  @override
  String toString() => 'DtFpzipUnavailableException: $message';
}

class FpzipResult {
  final int nx, ny, nz, nf;
  final Float32List data;
  FpzipResult(this.nx, this.ny, this.nz, this.nf, this.data);
}

final class _FPZ extends Struct {
  @Int32()
  external int type; // 0 = float, 1 = double
  @Int32()
  external int prec;
  @Int32()
  external int nx;
  @Int32()
  external int ny;
  @Int32()
  external int nz;
  @Int32()
  external int nf;
}

typedef _ReadFromBufferC = Pointer<_FPZ> Function(Pointer<Void>);
typedef _ReadHeaderC = Int32 Function(Pointer<_FPZ>);
typedef _ReadHeaderD = int Function(Pointer<_FPZ>);
typedef _ReadC = IntPtr Function(Pointer<_FPZ>, Pointer<Void>);
typedef _ReadD = int Function(Pointer<_FPZ>, Pointer<Void>);
typedef _ReadCloseC = Void Function(Pointer<_FPZ>);
typedef _ReadCloseD = void Function(Pointer<_FPZ>);

List<String> fpzipDevCandidates(Directory start, String libName, {int hops = 12}) {
  final paths = <String>[];
  var dir = start;
  for (var i = 0; i < hops; i++) {
    paths.add(p.join(dir.path, 'tools', 'fpzip', libName));
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  return paths;
}

class DtFpzip {
  DtFpzip._();
  static final DtFpzip instance = DtFpzip._();

  DynamicLibrary? _lib;
  String? _loadError;

  static String get _libName =>
      Platform.isWindows ? 'fpzip.dll' : (Platform.isMacOS ? 'libfpzip.dylib' : 'libfpzip.so');

  static List<String> candidatePaths() {
    final paths = <String>[];
    final env = Platform.environment['FP_FPZIP_LIB'];
    if (env != null && env.isNotEmpty) paths.add(env);
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    if (Platform.isMacOS) {
      paths.add(p.join(File(exeDir).parent.path, 'Frameworks', _libName));
    }
    paths.add(p.join(exeDir, _libName));
    paths.addAll(fpzipDevCandidates(Directory(exeDir), _libName));
    paths.addAll(fpzipDevCandidates(Directory.current, _libName));
    return paths;
  }

  DynamicLibrary _load() {
    final cached = _lib;
    if (cached != null) return cached;
    if (_loadError != null) throw DtFpzipUnavailableException(_loadError!);
    for (final path in candidatePaths()) {
      if (!File(path).existsSync()) continue;
      try {
        final lib = DynamicLibrary.open(path);
        _lib = lib;
        return lib;
      } catch (e) {
        _loadError = 'Failed to load $path: $e';
      }
    }
    _loadError ??= Platform.isMacOS
        ? 'libfpzip not found (looked in FP_FPZIP_LIB, app Frameworks, '
              'executable dir, tools/fpzip). Build it with '
              'scripts/build-fpzip-macos.sh for native Draw Things decode.'
        : 'libfpzip is not shipped for ${Platform.operatingSystem} — Draw '
              'Things image decoding is macOS-only, so generation cannot '
              'succeed on this platform.';
    throw DtFpzipUnavailableException(_loadError!);
  }

  bool get isAvailable {
    try {
      _load();
      return true;
    } on DtFpzipUnavailableException {
      return false;
    }
  }

  FpzipResult decompress(Uint8List compressed) {
    final lib = _load();
    final readFromBuffer = lib.lookupFunction<_ReadFromBufferC, _ReadFromBufferC>('fpzip_read_from_buffer');
    final readHeader = lib.lookupFunction<_ReadHeaderC, _ReadHeaderD>('fpzip_read_header');
    final read = lib.lookupFunction<_ReadC, _ReadD>('fpzip_read');
    final readClose = lib.lookupFunction<_ReadCloseC, _ReadCloseD>('fpzip_read_close');

    final buf = calloc<Uint8>(compressed.length);
    Pointer<Float>? out;
    Pointer<_FPZ>? fpz;
    try {
      buf.asTypedList(compressed.length).setAll(0, compressed);
      fpz = readFromBuffer(buf.cast());
      if (fpz == nullptr) {
        throw const FormatException('fpzip_read_from_buffer failed');
      }
      if (readHeader(fpz) == 0) {
        throw const FormatException('fpzip: invalid stream header');
      }
      final f = fpz.ref;
      if (f.type != 0) {
        throw const FormatException('fpzip: expected float32 stream');
      }
      final count = f.nx * f.ny * f.nz * f.nf;
      if (count <= 0 || count > 500 * 1024 * 1024) {
        throw FormatException('fpzip: implausible element count $count');
      }
      out = calloc<Float>(count);
      final consumed = read(fpz, out.cast());
      if (consumed == 0) {
        throw const FormatException('fpzip: decompression failed');
      }
      final data = Float32List.fromList(out.asTypedList(count));
      return FpzipResult(f.nx, f.ny, f.nz, f.nf, data);
    } finally {
      if (fpz != null && fpz != nullptr) readClose(fpz);
      if (out != null) calloc.free(out);
      calloc.free(buf);
    }
  }
}
