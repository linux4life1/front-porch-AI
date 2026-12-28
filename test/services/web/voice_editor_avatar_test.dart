// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/web/util/image_thumbnails.dart';
import 'package:shelf/shelf.dart' as shelf;

// A character can disappear after the library resolves its image path but
// before the thumbnail reaches the front of the generation queue.
class _DeleteBeforeRead extends ThumbnailCache {
  _DeleteBeforeRead(super.cacheDir);

  @override
  Future<ThumbnailBytes> bytesFor(File source, int width, [int? sourceMtime]) async {
    await source.delete();
    return super.bytesFor(source, width, sourceMtime);
  }
}

void main() {
  late Directory temp;
  late File card;
  final request = shelf.Request('GET', Uri.parse('http://localhost/api/characters/archivist/avatar?w=64'));

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('fpai-voice-avatar-');
    card = await File('${temp.path}/archivist.png').writeAsBytes([1, 2, 3]);
  });
  tearDown(() => temp.delete(recursive: true));

  test('an avatar removed after lookup gets the same fallback as an already deleted character', () async {
    final cache = _DeleteBeforeRead(temp);
    final raced = await cache.serve(request, card);
    expect(raced.statusCode, HttpStatus.notFound);
    expect(await card.exists(), isFalse);
    final absent = await cache.serve(request, card);
    expect(await raced.readAsString(), await absent.readAsString());
  });

  test('a missing card does not prevent reading a later portrait at the same path', () async {
    final cache = ThumbnailCache(temp);
    await card.delete();
    expect((await cache.serve(request, card)).statusCode, HttpStatus.notFound);
    await card.writeAsBytes([4, 5, 6]);
    final fresh = await cache.serve(request, card);
    expect(fresh.statusCode, HttpStatus.ok);
    expect(await fresh.read().expand((chunk) => chunk).toList(), [4, 5, 6]);
  });
}
