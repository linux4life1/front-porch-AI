// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'dart:io';
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/app_version.dart';

export 'package:file_picker/file_picker.dart' show FileType, PlatformFile;

class FilePickerResult {
  const FilePickerResult(this.files);

  final List<PlatformFile> files;

  Future<Uint8List?> firstBytes() async {
    if (files.isEmpty) return null;
    final bytes = await files.first.readAsBytes();
    return bytes.isEmpty ? null : bytes;
  }
}

base class MemoryPlatformFile extends PlatformFile {
  MemoryPlatformFile({required this.name, required Uint8List bytes}) : _bytes = bytes;

  @override
  final String name;

  final Uint8List _bytes;

  @override
  Uri get uri => Uri(scheme: 'memory', path: '/$name');

  @override
  XFile get xFile => XFile.fromData(_bytes, name: name);

  @override
  int? lengthSync() => _bytes.length;

  @override
  Future<int?> length() async => _bytes.length;

  @override
  Future<Uint8List> readAsBytes() async => _bytes;

  @override
  Stream<Uint8List> readAsByteStream() => Stream<Uint8List>.value(_bytes);
}

class PickerDialogTimeout implements Exception {
  const PickerDialogTimeout();

  @override
  String toString() => 'The file dialog did not open. The remembered folder was cleared; try again.';
}

class PickerPrefs {
  PickerPrefs._();

  static const String catImage = 'image';

  static const String catImport = 'import';

  static const String catExport = 'export';

  static const String catDirectory = 'directory';

  static const String catAudio = 'audio';

  static String _key(String category) => '${isPreRelease ? 'beta_' : ''}last_picker_dir_$category';

  static String? _read(SharedPreferences prefs, String category) => prefs.getString(_key(category));

  static Future<void> _remember(SharedPreferences prefs, String category, String? dir) async {
    if (dir != null && dir.isNotEmpty) {
      await prefs.setString(_key(category), dir);
    }
  }

  @visibleForTesting
  static String? uriToSavePath(Uri? uri) {
    if (uri == null) return null;
    if (uri.scheme == 'file' || uri.scheme.isEmpty) {
      try {
        return uri.toFilePath();
      } catch (_) {
        return uri.path;
      }
    }
    return uri.toString();
  }

  @visibleForTesting
  static Future<FilePickerResult?> Function({required String category, List<String>? allowedExtensions})?
  testPickFilesOverride;

  @visibleForTesting
  static Future<String?> Function({
    required String category,
    required Uint8List bytes,
    String? dialogTitle,
    String? fileName,
    FileType? type,
    List<String>? allowedExtensions,
  })?
  testSaveFileOverride;

  @visibleForTesting
  static Future<Object?> Function({required String op, required String? initialDirectory})? testNativePicker;

  @visibleForTesting
  static bool testForceWindowsPickerGuard = false;

  @visibleForTesting
  static Duration testWindowsPickerTimeout = const Duration(minutes: 10);

  @visibleForTesting
  static String testPrefsKey(String category) => _key(category);

  static bool _folderExists(String path) {
    try {
      return Directory(path).existsSync();
    } catch (_) {
      return false;
    }
  }

  static Future<String?> _initialDirectory(SharedPreferences prefs, String category) async {
    final remembered = _read(prefs, category);
    if (remembered == null || remembered.isEmpty) return null;
    if (_folderExists(remembered)) return remembered;
    await prefs.remove(_key(category));
    return null;
  }

  static bool get _guardHungWindowsDialog => Platform.isWindows || testForceWindowsPickerGuard;

  static Future<T> _callPicker<T>(Future<T> pending, SharedPreferences prefs, String category) {
    if (!_guardHungWindowsDialog) return pending;
    return pending.timeout(testWindowsPickerTimeout, onTimeout: () => _pickerTimedOut<T>(prefs, category));
  }

  static Future<T> _pickerTimedOut<T>(SharedPreferences prefs, String category) async {
    await prefs.remove(_key(category));
    throw const PickerDialogTimeout();
  }

  static Future<T> _native<T>({
    required String op,
    required String? initialDirectory,
    required Future<T> Function() real,
    required T Function(Object? raw) decode,
  }) {
    final hook = testNativePicker;
    if (hook == null) return real();
    return hook(op: op, initialDirectory: initialDirectory).then(decode);
  }

  static Future<FilePickerResult?> pickFiles({
    required String category,
    String? dialogTitle,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    bool allowMultiple = false,
    bool lockParentWindow = false,
  }) async {
    final override = testPickFilesOverride;
    if (override != null) {
      return override(category: category, allowedExtensions: allowedExtensions);
    }
    final prefs = await SharedPreferences.getInstance();
    final initialDirectory = await _initialDirectory(prefs, category);
    final windowsOptions = WindowsOptions(lockParentWindow: lockParentWindow);
    final linuxOptions = LinuxOptions(lockParentWindow: lockParentWindow);

    if (allowMultiple) {
      final files = await _callPicker(
        _native<List<PlatformFile>>(
          op: 'pickFiles',
          initialDirectory: initialDirectory,
          real: () => FilePicker.pickFiles(
            dialogTitle: dialogTitle,
            initialDirectory: initialDirectory,
            type: type,
            allowedExtensions: allowedExtensions,
            windowsOptions: windowsOptions,
            linuxOptions: linuxOptions,
          ),
          decode: (raw) => raw == null ? const <PlatformFile>[] : (raw as List<PlatformFile>),
        ),
        prefs,
        category,
      );
      if (files.isEmpty) return null;
      final path = files.first.path;
      if (path != null) await _remember(prefs, category, p.dirname(path));
      return FilePickerResult(files);
    }

    final file = await _callPicker(
      _native<PlatformFile?>(
        op: 'pickFile',
        initialDirectory: initialDirectory,
        real: () => FilePicker.pickFile(
          dialogTitle: dialogTitle,
          initialDirectory: initialDirectory,
          type: type,
          allowedExtensions: allowedExtensions,
          windowsOptions: windowsOptions,
          linuxOptions: linuxOptions,
        ),
        decode: (raw) => raw as PlatformFile?,
      ),
      prefs,
      category,
    );
    if (file == null) return null;
    final path = file.path;
    if (path != null) await _remember(prefs, category, p.dirname(path));
    return FilePickerResult([file]);
  }

  static final RegExp _unsafeNameChars = RegExp(r'[<>:"/\\|?*\x00-\x1F]');

  static String _safeFileName(String name) => name.replaceAll(_unsafeNameChars, '_');

  static Future<String?> saveFile({
    required String category,
    required Uint8List bytes,
    String? dialogTitle,
    String? fileName,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    bool lockParentWindow = false,
  }) async {
    if (bytes.isEmpty) {
      throw ArgumentError.value(bytes, 'bytes', 'file_picker writes these bytes; empty would wipe the chosen file');
    }
    final suggested = fileName == null ? null : _safeFileName(fileName);
    final override = testSaveFileOverride;
    if (override != null) {
      return override(
        category: category,
        bytes: bytes,
        dialogTitle: dialogTitle,
        fileName: suggested,
        type: type,
        allowedExtensions: allowedExtensions,
      );
    }
    final prefs = await SharedPreferences.getInstance();
    final initialDirectory = await _initialDirectory(prefs, category);
    final uri = await _callPicker(
      _native<Uri?>(
        op: 'saveFile',
        initialDirectory: initialDirectory,
        real: () => FilePicker.saveFile(
          dialogTitle: dialogTitle,
          fileName: suggested ?? 'untitled',
          bytes: bytes,
          initialDirectory: initialDirectory,
          type: type,
          allowedExtensions: allowedExtensions,
          windowsOptions: WindowsOptions(lockParentWindow: lockParentWindow),
          linuxOptions: LinuxOptions(lockParentWindow: lockParentWindow),
        ),
        decode: (raw) => raw as Uri?,
      ),
      prefs,
      category,
    );
    final path = uriToSavePath(uri);
    if (path != null) await _remember(prefs, category, p.dirname(path));
    return path;
  }

  static Future<String?> saveFromBuilder({
    required String category,
    required Future<void> Function(String tempPath) writeTemp,
    String? dialogTitle,
    required String fileName,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    bool lockParentWindow = false,
  }) async {
    final safeName = _safeFileName(fileName);
    final dir = await Directory.systemTemp.createTemp('fpai_export_');
    final tempPath = p.join(dir.path, safeName);
    try {
      await writeTemp(tempPath);
      final bytes = await File(tempPath).readAsBytes();
      return await saveFile(
        category: category,
        bytes: bytes,
        dialogTitle: dialogTitle,
        fileName: safeName,
        type: type,
        allowedExtensions: allowedExtensions,
        lockParentWindow: lockParentWindow,
      );
    } finally {
      try {
        await dir.delete(recursive: true);
      } catch (_) { /* no-op */ }
    }
  }

  static Future<String?> localPathOrTemp(PlatformFile file) async {
    final path = file.path;
    if (path != null) return path;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) return null;
    final dir = await Directory.systemTemp.createTemp('fpai_pick_');
    final out = File(p.join(dir.path, p.basename(file.name)));
    await out.writeAsBytes(bytes);
    return out.path;
  }

  static Future<String?> getDirectoryPath({
    required String category,
    String? dialogTitle,
    bool lockParentWindow = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final initialDirectory = await _initialDirectory(prefs, category);
    final path = await _callPicker(
      _native<String?>(
        op: 'getDirectoryPath',
        initialDirectory: initialDirectory,
        real: () => FilePicker.getDirectoryPath(
          dialogTitle: dialogTitle,
          initialDirectory: initialDirectory,
          windowsOptions: WindowsOptions(lockParentWindow: lockParentWindow),
          linuxOptions: LinuxOptions(lockParentWindow: lockParentWindow),
        ),
        decode: (raw) => raw as String?,
      ),
      prefs,
      category,
    );
    if (path != null) await _remember(prefs, category, path);
    return path;
  }
}
