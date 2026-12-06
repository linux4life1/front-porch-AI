// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

const _revision = '2921b8821772b0bd10a04456863d21abf9d2f283';
const _assets = <String, ({int bytes, String sha, String? source})>{
  'backbone-ptq.gguf': (bytes: 663150624, sha: '66fceb6d73a8c30bde80249e4112bb308380ab7f3384fa11c8e4048115e4ceec', source: null),
  'zac-keep2.gguf': (bytes: 452325440, sha: '834e5b70b88294afc3c702a478487e0664dcc6b574c16fc6167d72444aabeafd', source: null),
  'spk-encoder.gguf': (bytes: 45385728, sha: '9539f340b70be246005403b9c254732e180e85e0b3c57fb1973f0d6bc6c59bdc', source: null),
  'steer.gguf': (bytes: 204960, sha: '6e8e3f86e89a09801ce083b9286f43263ec696acfaff72e25aca537aa9efa90c', source: null),
  'savannah.embedding.npy': (
    bytes: 896,
    sha: 'dd81587e66f96fb62da47ef13d5d867de464ca386a83f01b4403cdd19629ca6c',
    source: 'voices/English/Savannah_en-American_F_1.embedding.npy',
  ),
  'wyatt.embedding.npy': (
    bytes: 896,
    sha: 'b39d377b653ebaca6bbd4ecd13c382fe16d81f0cfae27217d9b626e5589a0511',
    source: 'voices/English/Wyatt_en-American_M_1.embedding.npy',
  ),
};

class ZonosModelPack {
  ZonosModelPack(Directory models) : directory = Directory(p.join(models.path, 'zonos3-mini-$_revision'));

  final Directory directory;
  Future<bool>? _verification;
  Future<bool>? _installing;

  bool get hasFiles => _assets.keys.every((name) => File(p.join(directory.path, name)).existsSync());

  Future<bool> verify() async {
    final root = directory;
    final result = await (_verification ??= Isolate.run(() => _verify(root)));
    if (!result) _verification = null;
    return result;
  }

  Future<bool> install(void Function(double)? progress) => _installing ??= _install(progress).whenComplete(() => _installing = null);

  Future<bool> _install(void Function(double)? progress) async {
    if (await verify()) {
      progress?.call(1);
      return true;
    }
    if (await directory.exists()) {
      throw const FileSystemException('The existing ZONOS3 model pack is damaged. Move it out of the models folder and install again.');
    }
    final parent = await directory.parent.create(recursive: true);
    final stage = await parent.createTemp('.zonos3-download-');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 30);
    try {
      var completed = 0;
      var reported = 0.0;
      final total = _assets.values.fold(0, (int bytes, asset) => bytes + asset.bytes);
      for (final entry in _assets.entries) {
        final source = entry.value.source ?? entry.key;
        final request = await client.getUrl(Uri.parse('https://huggingface.co/Zyphra/ZONOS3-Mini/resolve/$_revision/gguf/$source'));
        final response = await request.close();
        if (response.statusCode != HttpStatus.ok) {
          throw HttpException('ZONOS3 download returned HTTP ${response.statusCode}');
        }
        if (response.contentLength != -1 && response.contentLength != entry.value.bytes) {
          throw const FileSystemException('Unexpected ZONOS3 model file size');
        }
        final target = File(p.join(stage.path, entry.key));
        final sink = target.openWrite();
        try {
          var received = 0;
          await for (final chunk in response.timeout(const Duration(seconds: 45))) {
            received += chunk.length;
            if (received > entry.value.bytes) throw const FileSystemException('Unexpected ZONOS3 model file size');
            sink.add(chunk);
            final fraction = (completed + received) / total;
            if (fraction - reported >= 0.005 || fraction == 1) {
              reported = fraction;
              progress?.call(fraction);
            }
          }
        } finally {
          await sink.close();
        }
        if (!await _matches(target, entry.value.bytes, entry.value.sha)) {
          throw const FileSystemException('ZONOS3 model file failed its integrity check');
        }
        completed += entry.value.bytes;
      }
      if (await directory.exists()) {
        if (await _verify(directory)) return true;
        throw const FileSystemException('The existing ZONOS3 model pack is damaged. Move it out of the models folder and install again.');
      }
      await stage.rename(directory.path);
      _verification = Future.value(true);
      return true;
    } finally {
      client.close(force: true);
      if (await stage.exists()) await stage.delete(recursive: true);
    }
  }

  static Future<bool> _verify(Directory directory) async {
    try {
      for (final entry in _assets.entries) {
        if (!await _matches(File(p.join(directory.path, entry.key)), entry.value.bytes, entry.value.sha)) return false;
      }
      return true;
    } on FileSystemException {
      return false;
    }
  }

  static Future<bool> _matches(File file, int bytes, String expected) async =>
      await file.exists() && await file.length() == bytes && (await sha256.bind(file.openRead()).first).toString() == expected;
}
