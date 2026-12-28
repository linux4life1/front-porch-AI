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

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/utils/utils.dart';

class V2CardService {
  Future<img.Image> _resolveOrCreateAvatar(CharacterCard card, String? sourceImagePath, {Uint8List? sourceImageBytes, bool requireSource = false}) async {
    img.Image? avatar;

    try {
      if (sourceImageBytes != null) {
        avatar = img.decodeImage(sourceImageBytes);
      } else if (sourceImagePath != null) {
        final bytes = await File(sourceImagePath).readAsBytes();
        avatar = img.decodeImage(bytes);
      }
    } catch (_) {
      avatar = null;
    }

    if (avatar == null) {
      if (requireSource) {
        throw const FormatException('Could not decode replacement portrait');
      }
      final name = card.name.isNotEmpty ? card.name : 'Character';
      final hash = name.codeUnits.fold(0, (a, b) => a + b);
      final r = (80 + (hash % 120)).clamp(60, 200);
      final g = (70 + ((hash * 7) % 130)).clamp(60, 200);
      final b = (90 + ((hash * 13) % 110)).clamp(70, 190);

      avatar = img.Image(width: 400, height: 600);
      img.fill(avatar, color: img.ColorRgb8(r, g, b));
    }

    if (avatar.width > 2048 || avatar.height > 2048) {
      avatar = img.copyResize(avatar, width: 1024);
    }

    return avatar;
  }

  Future<void> saveCardAsPng(CharacterCard card, String outputPath, String? sourceImagePath) async {
    final pngBytes = await encodeCharacterCardToPngBytes(card, sourceImagePath);
    await File(outputPath).writeAsBytes(pngBytes);
  }

  Future<void> replacePortraitPixels({
    required CharacterCard fallbackCard,
    required String outputPath,
    required Uint8List pixels,
    String? metadataSourcePath,
  }) async {
    final pngBytes = await encodeCharacterCardToPngBytes(fallbackCard, metadataSourcePath, portraitBytes: pixels, retainMetadata: true);
    await File(outputPath).writeAsBytes(pngBytes);
  }

  Future<List<int>> encodeCharacterCardToPngBytes(CharacterCard card, String? sourceImagePath, {Uint8List? portraitBytes, bool retainMetadata = false}) async {
    String? charaData;
    if (retainMetadata && sourceImagePath != null) {
      try {
        charaData = await _readCharaData(sourceImagePath);
      } catch (e) {
        print(
          '[V2CardService] Could not preserve portrait card metadata; '
          'using the in-memory card: $e',
        );
      }
    }

    final avatar = await _resolveOrCreateAvatar(card, sourceImagePath, sourceImageBytes: portraitBytes, requireSource: retainMetadata);
    return PngMetadataUtils.encodeWithTextChunk(avatar, 'chara', charaData ?? _encodeCharaData(card));
  }

  /// Change only the two type-related entries. Re-encoding an imported card
  /// through CharacterCard.toJson would discard unknown fields and may resize it.
  Uint8List patchCardType(CharacterCard card, Uint8List png, {bool allowPlainPortrait = false}) {
    final text = PngMetadataUtils.extractTextChunk(png, 'chara');
    if (text == null) {
      // Older groups sometimes have a plain photo. The private row is
      // authoritative, so we can attach its data without changing the pixels.
      if (allowPlainPortrait && img.decodePng(png) != null) {
        final added = PngMetadataUtils.replaceTextChunk(png, 'chara', _encodeCharaData(card), insertIfMissing: true);
        if (added != null) return added;
      }
      throw const FormatException('Missing card data.');
    }
    final envelope = jsonDecode(utf8.decode(base64Decode(text))) as Map<String, dynamic>;
    final data = envelope['data'] is Map ? envelope['data'] as Map : envelope;
    final extensions = data['extensions'] ?? envelope['extensions'] ?? (data['extensions'] = <String, dynamic>{});
    if (extensions is! Map) throw const FormatException('Unreadable card extensions.');
    for (final key in cardTypeExtensionKeys) {
      if (card.rawExtensions?.containsKey(key) == true) {
        extensions[key] = card.rawExtensions![key];
      } else {
        extensions.remove(key);
      }
    }
    final patched = PngMetadataUtils.replaceTextChunk(png, 'chara', base64Encode(utf8.encode(jsonEncode(envelope))));
    if (patched == null) throw const FormatException('Cannot safely update the original card.');
    return patched;
  }

  /// A group avatar can predate the private member edits. Prefer replacing
  /// its card chunk without resizing or recompressing the portrait.
  Future<List<int>> memberPortrait(CharacterCard card, File source) async {
    final bytes = await source.readAsBytes();
    final data = _encodeCharaData(card);
    final patched = PngMetadataUtils.replaceTextChunk(bytes, 'chara', data);
    if (patched != null) return patched;
    final avatar = await _resolveOrCreateAvatar(card, null, sourceImageBytes: bytes, requireSource: true);
    return PngMetadataUtils.encodeWithTextChunk(avatar, 'chara', data);
  }

  Future<String?> _readCharaData(String path) async {
    String? charaData = await PngMetadataUtils.extractTextChunkFromFile(path, 'chara');
    if (charaData != null) return charaData;

    final bytes = await File(path).readAsBytes();

    charaData = PngMetadataUtils.extractTextChunk(bytes, 'chara');

    if (charaData == null) {
      try {
        final avatar = img.decodePng(bytes);
        if (avatar?.textData != null && avatar!.textData!.containsKey('chara')) {
          charaData = avatar.textData!['chara']!;
        }
      } catch (e) {
        print('Image package fallback also failed: $e');
      }
    }

    return charaData;
  }

  Future<CharacterCard?> readCard(String path) async {
    final charaData = await _readCharaData(path);
    if (charaData == null) return null;

    final jsonStr = utf8.decode(base64Decode(charaData));
    return parseCardJson(jsonStr, imagePath: path);
  }

  Future<CharacterCard?> readCardFromJsonFile(String path) async {
    final jsonStr = await File(path).readAsString();
    return parseCardJson(jsonStr, imagePath: null);
  }

  Map<String, dynamic> _buildCardV2Envelope(CharacterCard card) {
    return <String, dynamic>{'spec': 'chara_card_v2', 'spec_version': '2.0', 'data': card.toJson()};
  }

  String _encodeCharaData(CharacterCard card) {
    final jsonStr = jsonEncode(_buildCardV2Envelope(card));
    return base64Encode(utf8.encode(jsonStr));
  }

  Future<void> saveCardAsJson(CharacterCard card, String outputPath) async {
    const encoder = JsonEncoder.withIndent('  ');
    final jsonStr = encoder.convert(_buildCardV2Envelope(card));
    await File(outputPath).writeAsString(jsonStr);
  }

  CharacterCard? parseCardJson(String jsonStr, {String? imagePath}) {
    try {
      final decoded = jsonDecode(jsonStr);
      if (decoded is! Map) return null;
      final jsonMap = Map<String, dynamic>.from(decoded);

      final nestedData = jsonMap['data'];
      final data = nestedData is Map ? Map<String, dynamic>.from(nestedData) : jsonMap;

      String text(Object? v) => (v == null || v is Map || v is List) ? '' : v.toString();
      List<String> strList(Object? v) {
        if (v is List) {
          return v.whereType<Object>().map((e) => e.toString()).toList();
        }
        return v is String && v.isNotEmpty ? [v] : const [];
      }

      final rawAlts = greetingSlotsFromRaw(data['alternate_greetings'] ?? jsonMap['alternate_greetings']);

      FrontPorchExtensions? fpExtensions;
      Map<String, dynamic>? rawExtensions;
      final extensionsMap = data['extensions'] ?? jsonMap['extensions'];
      if (extensionsMap is Map<String, dynamic>) {
        final fp = extensionsMap['front_porch'];
        if (fp is Map) {
          try {
            fpExtensions = FrontPorchExtensions.fromJson(Map<String, dynamic>.from(fp), alternateGreetings: rawAlts);
          } catch (e) {
            print('Card parse: ignoring malformed front_porch extensions: $e');
          }
        }
        final otherKeys = Map<String, dynamic>.from(extensionsMap)..remove('front_porch');
        if (otherKeys.isNotEmpty) rawExtensions = otherKeys;
      }

      final book = data['character_book'] ?? jsonMap['character_book'];
      Lorebook? lorebook;
      if (book is Map) {
        try {
          lorebook = Lorebook.fromJson(Map<String, dynamic>.from(book));
        } catch (e) {
          print('Card parse: ignoring malformed character_book: $e');
        }
      }
      final voice = data['tts_voice'] ?? jsonMap['tts_voice'];

      return CharacterCard(
        name: text(data['name'] ?? jsonMap['name']),
        title: text(data['title'] ?? jsonMap['title']).trim(),
        description: text(data['description'] ?? jsonMap['description']),
        personality: text(data['personality'] ?? jsonMap['personality']),
        scenario: text(data['scenario'] ?? jsonMap['scenario']),
        firstMessage: text(data['first_mes'] ?? jsonMap['first_mes']),
        mesExample: text(data['mes_example'] ?? jsonMap['mes_example']),
        systemPrompt: text(data['system_prompt'] ?? jsonMap['system_prompt']),
        postHistoryInstructions: text(data['post_history_instructions'] ?? jsonMap['post_history_instructions']),
        alternateGreetings: compactGreetingPairs(rawAlts, fpExtensions?.greetingSeeds ?? const []).greetings,
        tags: strList(data['tags'] ?? jsonMap['tags']),
        lorebook: lorebook,
        worldNames: strList(data['world_names'] ?? jsonMap['world_names']),
        loreWorldNames: switch (data['lore_world_names'] ?? jsonMap['lore_world_names']) {
          final List<dynamic> l => strList(l),
          _ => null,
        },
        ttsVoice: voice is String ? voice : null,
        creator: text(data['creator'] ?? jsonMap['creator']),
        creatorNotes: text(data['creator_notes'] ?? jsonMap['creator_notes']),
        characterVersion: text(data['character_version'] ?? jsonMap['character_version']),
        imagePath: imagePath,
        frontPorchExtensions: fpExtensions,
        rawExtensions: rawExtensions,
      );
    } catch (e) {
      print('Error parsing card data: $e');
      return null;
    }
  }
}

/// Finish the entire write before replacing a working portrait.
Future<void> replaceCardFile(File file, List<int> bytes) async {
  final temporary = await file.parent.createTemp('card_');
  try {
    final next = File.fromUri(temporary.uri.resolve('portrait.png'));
    await next.writeAsBytes(bytes, flush: true);
    await next.rename(file.path);
  } finally {
    await temporary.delete(recursive: true);
  }
}
