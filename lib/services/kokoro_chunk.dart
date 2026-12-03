// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Kokoro-safe text chunking.

import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:path/path.dart' as p;

class KokoroChunk {
  final int originalIndex;
  final String text;
  final String voice;
  final double speed;
  final String lang;
  final String outputPath;
  final String modelPath;
  final String voicesPath;

  const KokoroChunk({
    required this.originalIndex,
    required this.text,
    required this.voice,
    required this.speed,
    required this.lang,
    required this.outputPath,
    required this.modelPath,
    required this.voicesPath,
  });
}

class KokoroChunker {
  static const int verbatimChunkSize = 240;

  static List<KokoroChunk> split({
    required String text,
    required String voice,
    required double speed,
    required String lang,
    required String modelPath,
    required String voicesPath,
    String? outputPathPrefix,
    int maxChars = 450,
  }) {
    if (text.trim().isEmpty) return const [];

    final prefix = outputPathPrefix ?? 'kokoro_chunk';

    final rawParts = _smartSplit(text);

    final chunks = <KokoroChunk>[];
    int chunkCounter = 0;

    debugPrint('[KokoroChunker] Splitting text of length ${text.length} into chunks (max $maxChars chars)');

    for (final part in rawParts) {
      final trimmed = part.trim();
      if (trimmed.isEmpty) continue;

      if (trimmed.length <= maxChars) {
        final chunk = _makeChunk(
          index: chunkCounter++,
          text: trimmed,
          voice: voice,
          speed: speed,
          lang: lang,
          modelPath: modelPath,
          voicesPath: voicesPath,
          prefix: prefix,
        );
        if (trimmed.length < 25) {
          debugPrint(
            '[KokoroChunker] ⚠️  Very small chunk created #${chunk.originalIndex} (len=${trimmed.length}): "${_preview(trimmed)}"',
          );
        } else {
          debugPrint(
            '[KokoroChunker] Created chunk #${chunk.originalIndex} (len=${trimmed.length}): "${_preview(trimmed)}"',
          );
        }
        chunks.add(chunk);
      } else {
        final subChunks = _forceSplit(trimmed, maxChars);
        for (final sub in subChunks) {
          if (sub.trim().isNotEmpty) {
            final chunk = _makeChunk(
              index: chunkCounter++,
              text: sub.trim(),
              voice: voice,
              speed: speed,
              lang: lang,
              modelPath: modelPath,
              voicesPath: voicesPath,
              prefix: prefix,
            );
            if (sub.length < 25) {
              debugPrint(
                '[KokoroChunker] ⚠️  Very small FORCED chunk #${chunk.originalIndex} (len=${sub.length}): "${_preview(sub)}"',
              );
            } else {
              debugPrint(
                '[KokoroChunker] Created chunk #${chunk.originalIndex} (len=${sub.length}, FORCED): "${_preview(sub)}"',
              );
            }
            chunks.add(chunk);
          }
        }
      }
    }

    debugPrint('[KokoroChunker] Finished splitting → produced ${chunks.length} chunks');
    return chunks;
  }

  static String _preview(String text) {
    const max = 80;
    if (text.length <= max) return text;
    return text.substring(0, max) + '...';
  }

  static List<String> _smartSplit(String text) {
    final sentencePattern = RegExp(r'(?<=[.!?])\s+');
    final raw = text.split(sentencePattern);

    final parts = raw.map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

    const targetMin = 40; // Try to keep chunks at least this long when possible
    const hardMin = 25; // Never leave a chunk shorter than this unless forced

    final merged = <String>[];
    int i = 0;

    while (i < parts.length) {
      String current = parts[i];
      i++;

      while (i < parts.length) {
        final next = parts[i];
        if (next.length > 40) break; // next piece is substantial, stop merging

        final combinedLen = current.length + 1 + next.length; // +1 for space
        if (combinedLen < targetMin || (current.length < hardMin && combinedLen < 80)) {
          current = '$current $next';
          i++;
        } else {
          break;
        }
      }

      merged.add(current);
    }

    return merged;
  }

  static List<KokoroChunk> splitFixedCharacterCount({
    required String text,
    required String voice,
    required double speed,
    required String lang,
    required String modelPath,
    required String voicesPath,
    String? outputPathPrefix,
    int chunkSize = verbatimChunkSize,
  }) {
    if (text.trim().isEmpty) return const [];

    final prefix = outputPathPrefix ?? 'kokoro_chunk';
    final chunks = <KokoroChunk>[];
    int index = 0;
    int start = 0;

    debugPrint('[KokoroChunker] Using smart fixed-character chunking (target $chunkSize chars) for verbatim mode');

    while (start < text.length) {
      if (start >= text.length) break;

      int idealEnd = start + chunkSize;
      int searchEnd = (idealEnd + 40).clamp(0, text.length); // small lookahead for better breaks

      int chosenEnd = text.length;

      if (idealEnd >= text.length) {
        chosenEnd = text.length;
      } else {
        final windowStart = (idealEnd - 70).clamp(start + 20, text.length);
        final window = text.substring(windowStart, searchEnd);

        final candidates = <int>[];

        final sentenceEnd = RegExp(r'[.!?]["”»]?\s+').allMatches(window).lastOrNull;
        if (sentenceEnd != null) {
          candidates.add(windowStart + sentenceEnd.end);
        }

        for (final marker in ['—', '–', '…', '...']) {
          final idx = window.lastIndexOf(marker);
          if (idx != -1) candidates.add(windowStart + idx + marker.length);
        }

        final actionBoundary = RegExp(r'\s*\*').allMatches(window).lastOrNull;
        if (actionBoundary != null) {
          candidates.add(windowStart + actionBoundary.start);
        }

        for (final marker in [', ', '; ', ': ']) {
          final idx = window.lastIndexOf(marker);
          if (idx != -1) candidates.add(windowStart + idx + marker.length);
        }

        final quoteEnd = RegExp(r'["”»]\s+').allMatches(window).lastOrNull;
        if (quoteEnd != null) {
          candidates.add(windowStart + quoteEnd.end);
        }

        final lastSpace = window.lastIndexOf(' ');
        if (lastSpace != -1) {
          candidates.add(windowStart + lastSpace);
        }

        for (final c in candidates) {
          if (c > start + 30 && c <= idealEnd + 55) {
            chosenEnd = c;
            break;
          }
        }

        if (chosenEnd == text.length) {
          final hardSpace = text.lastIndexOf(' ', idealEnd + 20);
          if (hardSpace > start + 30) {
            chosenEnd = hardSpace;
          } else {
            chosenEnd = idealEnd; // last-ditch hard cut (rare)
          }
        }
      }

      String chunkText = text.substring(start, chosenEnd).trim();

      if (chunkText.isNotEmpty) {
        final chunk = _makeChunk(
          index: index++,
          text: chunkText,
          voice: voice,
          speed: speed,
          lang: lang,
          modelPath: modelPath,
          voicesPath: voicesPath,
          prefix: prefix,
        );

        if (chunkText.length < 25) {
          debugPrint(
            '[KokoroChunker] ⚠️  Very small chunk created #${chunk.originalIndex} (len=${chunkText.length}): "${_preview(chunkText)}"',
          );
        } else {
          debugPrint(
            '[KokoroChunker] Created chunk #${chunk.originalIndex} (len=${chunkText.length}): "${_preview(chunkText)}"',
          );
        }

        chunks.add(chunk);
      }

      start = chosenEnd;

      while (start < text.length && (text[start] == ' ' || text[start] == '\n' || text[start] == '\t')) {
        start++;
      }
    }

    debugPrint('[KokoroChunker] Finished smart fixed-character splitting → produced ${chunks.length} chunks');
    return chunks;
  }

  static List<String> _forceSplit(String text, int maxChars) {
    final result = <String>[];
    String remaining = text;

    while (remaining.length > maxChars) {
      final minSearch = (maxChars * 0.65).floor().clamp(0, remaining.length - 1);
      final maxSearch = (maxChars + 60).clamp(0, remaining.length);

      final searchRegion = remaining.substring(minSearch, maxSearch);

      int breakPos = -1;

      final breakOptions = [', ', '; ', ' and ', ' but ', ' so ', ' because ', '—', '–', '…', '...', ', ', ' '];

      for (final option in breakOptions) {
        final idx = searchRegion.lastIndexOf(option);
        if (idx != -1) {
          final candidate = minSearch + idx + option.length;
          if (candidate >= 25 && candidate <= maxChars + 30) {
            breakPos = candidate;
            break;
          }
        }
      }

      if (breakPos == -1 || breakPos < 25) {
        breakPos = maxChars;
        final spaceIdx = remaining.lastIndexOf(' ', breakPos + 20);
        if (spaceIdx > breakPos - 15 && spaceIdx > 20) {
          breakPos = spaceIdx + 1;
        }
      }

      final firstPart = remaining.substring(0, breakPos).trim();
      if (firstPart.length < 20) {
        breakPos = maxChars + 30;
      }

      result.add(remaining.substring(0, breakPos).trim());
      remaining = remaining.substring(breakPos).trim();
    }

    if (remaining.isNotEmpty) {
      result.add(remaining);
    }

    return result.where((s) => s.length >= 18).toList();
  }

  static KokoroChunk _makeChunk({
    required int index,
    required String text,
    required String voice,
    required double speed,
    required String lang,
    required String modelPath,
    required String voicesPath,
    required String prefix,
  }) {
    final safeIndex = index.toString().padLeft(4, '0');
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final tempDir = Directory.systemTemp.path;
    final path = p.join(tempDir, '${prefix}_${timestamp}_$safeIndex.wav');

    return KokoroChunk(
      originalIndex: index,
      text: text,
      voice: voice,
      speed: speed,
      lang: lang,
      outputPath: path,
      modelPath: modelPath,
      voicesPath: voicesPath,
    );
  }
}
