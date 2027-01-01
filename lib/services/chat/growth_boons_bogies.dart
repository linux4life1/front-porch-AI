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

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart' show ChatMessage, TraitKitEntry;

class BoonsBogies {
  BoonsBogies._(); // static namespace, never instantiated

  static const String kCategoryBogey = 'bogey';
  static const String kKindBoon = 'boon';
  static const String kKindBogey = 'bogey';

  static const String kBbKey = 'bb';
  static const String kKindKey = 'kind';
  static const String kSeededKey = 'seeded';
  static const String kLinkedBoonKey = 'linkedBoon';
  static const String kUndoKey = 'undo';

  // A delivered cue belongs to one swipe. Its ring gets a new database id
  // on a fork, so keep the original id for matching copied replies.
  static const String kBogeyReceipt = 'bogey_receipt';
  static const String _receiptId = 'receiptId';

  static String receiptIdOf(GrowthRingData ring) {
    final id = bbOf(ring)[_receiptId];
    return id is String && id.isNotEmpty ? id : ring.id;
  }

  static String? metadataForCopy(GrowthRingData ring) => isBogey(ring)
      ? metadataWithBb(ring, {...bbOf(ring), _receiptId: receiptIdOf(ring)})
      : ring.metadata;

  static const int kBoonSkilledPasses = 3;
  static const int kBoonMasterPasses = 8;
  static const double kBoonSkilledStrength = 0.50;
  static const double kBoonMasterStrength = 0.90;

  static const int kBogeySkilledFires = 4;
  static const int kBogeyMasterFires = 12;
  static const double kBogeyBaseStrength = 0.30;
  static const double kBogeyStrengthPerFire = 0.05;
  static const double kBogeyMaxStrength = 0.90;

  static const int kMaxKitEntries = TraitKitEntry.maxEntries;

  static const int kMaxActiveBogies = 3;

  static const int kRollBase = 3;
  static const int kRollGrowthMin = 2;
  static const int kRollGrowthMax = 6;
  static const int kRollCooldownMin = 1;
  static const int kRollCooldownMax = 3;
  static const int kRollChanceCap = 45;
  static const int kRollPressureCap = 100;

  static const int kMilestoneMinGapMessages = 8;

  static bool ownerReply(
    ChatMessage message,
    String ownerId,
    String ownerName,
  ) {
    if (message.isUser ||
        message.isDream ||
        message.isStatusBanner ||
        message.isPrivateCutaway ||
        message.isDirectorNarration) {
      return false;
    }
    final id = message.characterId;
    return id == null || id.isEmpty
        ? message.sender == ownerName
        : id == ownerId;
  }

  static bool crossesMaster(GrowthRingData ring, {double? strengthAfter}) {
    if (ring.masterDeclined || ring.retired) return false;
    if (isBogey(ring)) return ring.advanceCount == kBogeyMasterFires - 1;
    if (!isBoon(ring)) return false;
    return ring.advanceCount == kBoonMasterPasses - 1 &&
        (strengthAfter ?? ring.strength) >= kBoonMasterStrength;
  }

  static const int kBogeyMasterRearmBelow = 4;

  static bool isBoon(GrowthRingData ring) =>
      ring.category == 'skill' && kindOf(ring) == kKindBoon;

  static bool isBogey(GrowthRingData ring) => ring.category == kCategoryBogey;

  static String? kindOf(GrowthRingData ring) {
    final kind = bbOf(ring)[kKindKey];
    return kind is String ? kind : null;
  }

  static bool isBoonOrBogey(GrowthRingData ring) =>
      isBoon(ring) || isBogey(ring);

  static bool isKitSeeded(GrowthRingData ring) =>
      bbOf(ring)[kSeededKey] == true;

  static double kitSeedStrength(String tier) => switch (tier) {
    'established' => 0.80,
    'developing' => 0.60,
    _ => 0.30,
  };

  static int kitSeedAdvance(String tier, {required bool bogey}) {
    if (bogey) {
      return switch (tier) {
        'established' => 10,
        'developing' => 6,
        _ => 0,
      };
    }
    final skilled = kBoonSkilledPasses;
    const master = kBoonMasterPasses - 1;
    return switch (tier) {
      'established' => master,
      'developing' => skilled,
      _ => 0,
    };
  }

  static String tierOf(GrowthRingData ring) {
    if (isBogey(ring)) {
      if (ring.advanceCount >= kBogeyMasterFires) return 'master';
      if (ring.advanceCount >= kBogeySkilledFires) return 'skilled';
      return 'novice';
    }
    if (isBoon(ring)) {
      if (ring.advanceCount >= kBoonMasterPasses &&
          ring.strength >= kBoonMasterStrength) {
        return 'master';
      }
      if (ring.advanceCount >= kBoonSkilledPasses &&
          ring.strength >= kBoonSkilledStrength) {
        return 'skilled';
      }
      return 'novice';
    }
    return '';
  }

  static String kindLabel(GrowthRingData ring) =>
      isBogey(ring) ? 'Bogey' : 'Boon';

  static int nextBoonAdvance(int current) => current >= kBoonMasterPasses
      ? current
      : (current + 1).clamp(0, kBoonMasterPasses - 1);

  static int nextBogeyAdvance(int current) => current >= kBogeyMasterFires
      ? current
      : (current + 1).clamp(0, kBogeyMasterFires - 1);

  static int fadedBogeyAdvance(int current, {int steps = 1}) =>
      (current - steps).clamp(0, 999);

  static double bogeyStrength(int advanceCount) =>
      (kBogeyBaseStrength + kBogeyStrengthPerFire * advanceCount).clamp(
        kBogeyBaseStrength,
        kBogeyMaxStrength,
      );

  static int falterRunOf(GrowthRingData ring) {
    final raw = bbOf(ring)[kFalterRunKey];
    if (raw is int) return raw < 0 ? 0 : raw;
    if (raw is String) return int.tryParse(raw.trim()) ?? 0;
    return 0;
  }

  static const String kFalterRunKey = 'falterRun';

  static const String kQuietKey = 'quiet';

  static const String kMissesKey = 'misses';

  static int missesOf(GrowthRingData ring) {
    final raw = bbOf(ring)[kMissesKey];
    if (raw is num) return raw.toInt() < 0 ? 0 : raw.toInt();
    return 0;
  }

  /// A boon the story has actually used. A kit seed, and a boon nobody has
  /// reinforced, have no receipt and the same created and reinforced stamps.
  static bool storyHasUsed(GrowthRingData ring) {
    if (ring.lastReinforcedAt.isAfter(ring.createdAt)) return true;
    final raw = ring.sourceMessageIds;
    return raw != null && raw.isNotEmpty && raw != '[]';
  }

  /// Seed strength for a kit boon the story has never used. Null when this
  /// row is not that case, so a used boon keeps ordinary wear.
  static double? unusedKitStrength(GrowthRingData ring) {
    if (!isBoon(ring) || !isKitSeeded(ring) || storyHasUsed(ring)) return null;
    final tier = switch (ring.advanceCount) {
      0 => '',
      kBoonSkilledPasses => 'developing',
      _ when ring.advanceCount == kBoonMasterPasses - 1 => 'established',
      _ => null,
    };
    if (tier == null) return null;
    return kitSeedStrength(tier);
  }

  static bool isQuietOf(GrowthRingData ring) => bbOf(ring)[kQuietKey] == true;

  static const String kCopeAtKey = 'copeAt';
  static const String kCopeAdvanceKey = 'copeAdvance';

  static List<int> copePositionsOf(GrowthRingData ring) {
    final raw = bbOf(ring)[kCopeAtKey];
    if (raw is! List) return const [];
    return [
      for (final p in raw)
        if (p is num) p.toInt(),
    ];
  }

  static bool alreadyCoped(GrowthRingData ring, List<int> positions) {
    if (positions.isEmpty) return false;
    final prior = copePositionsOf(ring).toSet();
    if (!positions.any(prior.contains)) return false;
    final stamped = bbOf(ring)[kCopeAdvanceKey];
    if (stamped is! num) return true;
    return ring.advanceCount == stamped.toInt();
  }

  static Map<String, dynamic> bbOf(GrowthRingData ring) {
    final bb = _decodeMap(ring.metadata)[kBbKey];
    return bb is Map ? Map<String, dynamic>.from(bb) : <String, dynamic>{};
  }

  static String metadataWithBb(GrowthRingData ring, Map<String, dynamic> bb) {
    final root = _decodeMap(ring.metadata);
    root[kBbKey] = bb;
    return jsonEncode(root);
  }

  static String metadataWithUndo(GrowthRingData ring, {int at = 0}) {
    final root = _decodeMap(ring.metadata);
    final bb = Map<String, dynamic>.from(
      root[kBbKey] is Map ? root[kBbKey] as Map : const {},
    );
    bb[kUndoKey] = {
      'strength': ring.strength,
      'advance': ring.advanceCount,
      'text': ring.content,
      'at': at,
    };
    root[kBbKey] = bb;
    return jsonEncode(root);
  }

  static BbUndo? undoOf(GrowthRingData ring) {
    final raw = bbOf(ring)[kUndoKey];
    if (raw is! Map) return null;
    final strength = raw['strength'];
    final advance = raw['advance'];
    final text = raw['text'];
    if (strength is! num || advance is! num || text is! String) return null;
    return BbUndo(
      strength: strength.toDouble(),
      advance: advance.toInt(),
      text: text,
      at: raw['at'] is num ? (raw['at'] as num).toInt() : 0,
    );
  }

  static String metadataWithoutUndo(GrowthRingData ring) {
    final root = _decodeMap(ring.metadata);
    final bb = Map<String, dynamic>.from(
      root[kBbKey] is Map ? root[kBbKey] as Map : const {},
    );
    bb.remove(kUndoKey);
    root[kBbKey] = bb;
    return jsonEncode(root);
  }

  static String boonMetadata({bool seeded = false}) => jsonEncode({
    kBbKey: {kKindKey: kKindBoon, if (seeded) kSeededKey: true},
  });

  static String bogeyMetadata({bool seeded = false, String? linkedBoon}) =>
      jsonEncode({
        kBbKey: {
          kKindKey: kKindBogey,
          if (seeded) kSeededKey: true,
          kLinkedBoonKey: ?linkedBoon,
        },
      });

  static Map<String, dynamic> _decodeMap(String? raw) {
    if (raw == null || raw.isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map
          ? Map<String, dynamic>.from(decoded)
          : <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }
}

class BbUndo {
  const BbUndo({
    required this.strength,
    required this.advance,
    required this.text,
    this.at = 0,
  });

  final double strength;
  final int advance;
  final String text;

  final int at;
}
