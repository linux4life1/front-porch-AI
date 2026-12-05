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

import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

const kDataBankTextExtensions = ['txt', 'md', 'json', 'csv', 'log', 'xml', 'html', 'yml', 'yaml'];
const kDataBankPdfExtensions = ['pdf'];

List<String> chunkDataBankText(String text, {int maxWords = 500}) {
  final normalized = text.replaceAll('\r\n', '\n').trim();

  final wordCount = normalized.split(RegExp(r'\s+')).length;
  if (wordCount <= maxWords) return [normalized];

  final paragraphs = normalized.split(RegExp(r'\n\s*\n'));
  final chunks = <String>[];
  final currentChunk = StringBuffer();
  int currentWords = 0;

  for (final para in paragraphs) {
    final paraWords = para.trim().split(RegExp(r'\s+')).length;

    if (currentWords > 0 && currentWords + paraWords > maxWords) {
      chunks.add(currentChunk.toString().trim());
      currentChunk.clear();
      currentWords = 0;
    }

    if (paraWords > maxWords) {
      final sentences = para.split(RegExp(r'(?<=[.!?])\s+'));
      for (final sentence in sentences) {
        final sentenceWords = sentence.trim().split(RegExp(r'\s+')).length;
        if (currentWords > 0 && currentWords + sentenceWords > maxWords) {
          chunks.add(currentChunk.toString().trim());
          currentChunk.clear();
          currentWords = 0;
        }
        if (currentChunk.isNotEmpty) currentChunk.write(' ');
        currentChunk.write(sentence.trim());
        currentWords += sentenceWords;
      }
    } else {
      if (currentChunk.isNotEmpty) currentChunk.write('\n\n');
      currentChunk.write(para.trim());
      currentWords += paraWords;
    }
  }

  if (currentChunk.isNotEmpty) {
    chunks.add(currentChunk.toString().trim());
  }

  return chunks.isEmpty ? [normalized] : chunks;
}

Future<String> extractDataBankPdfText(String filePath) async {
  final bytes = await File(filePath).readAsBytes();
  final text = await Isolate.run(() {
    final doc = PdfDocument(inputBytes: bytes);
    try {
      return PdfTextExtractor(doc).extractText();
    } finally {
      doc.dispose();
    }
  });
  debugPrint('[DataBank] PDF extracted: ${text.length} chars');
  return text;
}
