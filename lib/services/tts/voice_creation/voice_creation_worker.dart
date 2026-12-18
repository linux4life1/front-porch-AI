// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'voice_creation_models.dart';

const _protocol = 0x31435646;
const _maxWavBytes = 44 + 24000 * 30 * 2;
const _maximumErrorBytes = 4096;

final class VoiceGenerationInterrupted implements Exception {
  const VoiceGenerationInterrupted();
}

class VoiceCreationWorker {
  VoiceCreationWorker({String? executable}) : _executable = executable ?? _bundledExecutable();

  final String? _executable;
  Future<bool>? _probe;
  _VoiceProcess? _active;

  static String? _bundledExecutable() {
    final app = p.dirname(Platform.resolvedExecutable);
    return switch (Abi.current()) {
      Abi.linuxX64 => p.join(app, 'lib', 'fpai_voice_creator'),
      Abi.windowsX64 => p.join(app, 'fpai_voice_creator.exe'),
      Abi.macosArm64 || Abi.macosX64 => p.join(app, '..', 'MacOS', 'fpai_voice_creator'),
      _ => null,
    };
  }

  Future<bool> supported() => _probe ??= _checkExecutable().then((ok) {
    if (!ok) _probe = null;
    return ok;
  });

  Future<bool> _checkExecutable() async {
    final executable = _executable;
    if (executable == null) return false;
    Process? process;
    try {
      process = await Process.start(executable, ['--version'], workingDirectory: p.dirname(executable));
      final output = _collect(process.stdout, 128);
      final error = process.stderr.drain<void>();
      final status = await process.exitCode.timeout(const Duration(seconds: 3));
      await error;
      return status == 0 && utf8.decode(await output).trim() == 'front-porch-voice-creator 2';
    } on Object {
      process?.kill(ProcessSignal.sigkill);
      await process?.exitCode;
      return false;
    }
  }

  // The app may have been updated since the last successful probe. A failed
  // launch must not leak an OS path or leave the cached result authoritative.
  Future<Process> _start(List<String> arguments) async {
    final executable = _executable!;
    try {
      return await Process.start(executable, arguments, workingDirectory: p.dirname(executable));
    } on ProcessException {
      _probe = null;
      throw StateError('Could not start the voice creator. Check the app installation and retry.');
    }
  }

  Future<({int memory, int disk})> capacity(Directory directory) async {
    if (!await supported()) throw StateError('Voice creation is unavailable on this host.');
    final process = await _start(['--capacity', directory.absolute.path]);
    final stdout = _collect(process.stdout, 128, onOverflow: () => process.kill(ProcessSignal.sigkill));
    final stderr = process.stderr.drain<void>();
    final status = await process.exitCode.timeout(
      const Duration(seconds: 3),
      onTimeout: () async {
        process.kill(ProcessSignal.sigkill);
        await process.exitCode;
        return -1;
      },
    );
    final output = await stdout;
    await stderr;
    final parts = utf8.decode(output, allowMalformed: true).trim().split(' ');
    final memory = parts.isEmpty ? null : int.tryParse(parts.first);
    final disk = parts.length == 2 ? int.tryParse(parts.last) : null;
    if (status != 0 || memory == null || disk == null || memory < 0 || disk < 0) {
      throw StateError('Could not check available system memory and disk space.');
    }
    return (memory: memory, disk: disk);
  }

  static Uint8List descriptionBytes(String description) {
    final clean = description.trim();
    final bytes = utf8.encode(clean);
    if (bytes.isEmpty || bytes.length > 1024 || clean.contains('\u0000')) {
      throw const FormatException('Describe the voice using 1 to 1,024 bytes of text.');
    }
    return bytes;
  }

  Future<Uint8List> generate(VoiceDesigner provider, File model, Uint8List description, int seed) async {
    if (_active != null) throw StateError('Another voice is being generated. Try again shortly.');
    final job = _active = _VoiceProcess();
    try {
      if (!await supported()) throw StateError('Voice creation is unavailable on this host.');
      if (job.cancelled) throw const VoiceGenerationInterrupted();
      final process = job.process = await _start([provider.name, model.absolute.path]);
      final output = _collect(process.stdout, _maxWavBytes + 8, onOverflow: () => process.kill(ProcessSignal.sigkill));
      final errors = _collect(process.stderr, _maximumErrorBytes, truncate: true);
      if (job.cancelled) process.kill(ProcessSignal.sigkill);
      final request = ByteData(12 + description.length)
        ..setUint32(0, _protocol, Endian.little)
        ..setUint32(4, seed, Endian.little)
        ..setUint32(8, description.length, Endian.little);
      request.buffer.asUint8List().setRange(12, request.lengthInBytes, description);
      if (!job.cancelled) process.stdin.add(request.buffer.asUint8List());
      // This pipe is also the worker's portable parent-death signal.
      await process.stdin.flush().catchError((Object _) {
        process.kill(ProcessSignal.sigkill);
      });
      final status = await process.exitCode.timeout(
        const Duration(minutes: 4),
        onTimeout: () async {
          process.kill(ProcessSignal.sigkill);
          await process.exitCode;
          throw StateError('Voice generation took too long. Try again.');
        },
      );
      final diagnostics = await errors;
      if (job.cancelled) throw const VoiceGenerationInterrupted();
      if (status != 0) {
        debugPrint('[Voice creation] Worker exited with status $status, diagnostic bytes: ${diagnostics.length}');
        throw StateError('The model could not produce a usable take. Try generating another.');
      }
      final response = await output;
      if (response.length < 8) throw StateError('The voice worker returned an incomplete take.');
      final header = ByteData.sublistView(response);
      if (header.getUint32(0, Endian.little) != _protocol || header.getUint32(4, Endian.little) != response.length - 8) {
        throw StateError('The voice worker returned an invalid take.');
      }
      return Uint8List.sublistView(response, 8);
    } finally {
      final process = job.process;
      if (process != null) {
        await process.stdin.close().then<void>((_) {}, onError: (Object _, StackTrace _) {});
      }
      _active = null;
      job.finished.complete();
    }
  }

  Future<void> cancel() async {
    final job = _active;
    if (job == null) return;
    job.cancelled = true;
    job.process?.kill(ProcessSignal.sigkill);
    await job.finished.future;
  }

  static Future<Uint8List> _collect(Stream<List<int>> source, int limit, {bool truncate = false, void Function()? onOverflow}) async {
    final data = BytesBuilder(copy: false);
    var overflow = false;
    await for (final bytes in source) {
      if (overflow) continue;
      final remaining = limit - data.length;
      if (bytes.length > remaining) {
        if (truncate) data.add(bytes.sublist(0, remaining));
        overflow = true;
        onOverflow?.call();
      } else {
        data.add(bytes);
      }
    }
    return overflow && !truncate ? Uint8List(0) : data.takeBytes();
  }
}

class _VoiceProcess {
  Process? process;
  bool cancelled = false;
  final finished = Completer<void>();
}
