// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/story/story_audio.dart';

void main() {
  // Enough PCM to cross a 64 KiB rewrite boundary. Keep a pause and
  // negative samples to detect alignment and gain errors.
  const rate = 44100;
  Uint8List phrase(int amplitude) {
    final data = ByteData(rate * 2);
    for (int i = 0; i < rate; i++) {
      final quiet = i >= 17640 && i < 26460;
      data.setInt16(i * 2, quiet ? 0 : (i.isEven ? amplitude : -amplitude), Endian.little);
    }
    return data.buffer.asUint8List();
  }

  Future<StoryAudio> render(Uint8List line, {bool timed = true, bool whisper = true}) async {
    final audio = await StoryAudioWriter.render(
      timed: timed,
      current: () => true,
      write: (writer) async {
        await writer.append(Stream.value(phrase(4000)), rate, 'Before.', 0, () => true);
        await writer.append(Stream.fromIterable([line.sublist(0, 810), line.sublist(810)]), rate, 'Stay still.', 8, () => true, whisper: whisper);
        await writer.append(Stream.value(phrase(4400)), rate, 'After.', 20, () => true);
      },
    );
    addTearDown(() => discardStoryAudio(audio!.file));
    return audio!;
  }

  test('whisper balancing preserves the adjacent speech, pause and exact word positions in both outputs', () async {
    final input = phrase(1500);
    final original = await render(input, whisper: false);
    final scene = await render(input);
    final book = await render(input, timed: false);
    expect(scene.cues, original.cues);
    expect(scene.cues.map((c) => c.start), [0, 8, 13, 20]);
    expect(book.cues, isEmpty);
    final bytes = await scene.file.readAsBytes();
    expect(await book.file.readAsBytes(), bytes);
    expect(bytes.sublist(44), [...phrase(4000), ...phrase(2920), ...phrase(4400)]);
  });

  test('a whisper with a sharp consonant keeps headroom and never wraps signed PCM', () async {
    final line = phrase(1400);
    ByteData.sublistView(line).setInt16(222, -24000, Endian.little);
    final scene = await render(line);
    final data = ByteData.sublistView(await scene.file.readAsBytes(), 44 + rate * 2);
    expect(data.getInt16(222, Endian.little), -29200);
    expect(data.getInt16(0, Endian.little), inInclusiveRange(1401, 1800));
  });

  test('silent and almost silent whispers stay silent or within the gain limit', () async {
    for (final level in [0, 2]) {
      final scene = await render(phrase(level));
      final data = ByteData.sublistView(await scene.file.readAsBytes(), 44 + rate * 2);
      expect(data.getInt16(0, Endian.little), level == 0 ? 0 : 5);
      expect(data.getInt16(2, Endian.little), level == 0 ? 0 : -5);
      expect(data.getInt16(rate, Endian.little), 0, reason: 'The pause halfway through the whisper stays silent.');
    }
  });
}
