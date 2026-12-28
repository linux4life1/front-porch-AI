// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'package:front_porch_ai/models/models.dart';

import 'backporch_user.dart';

const String kStoopWorldTypes = 'solo,group,world';

bool stoopWorldClimateEnabled(Map<String, dynamic> envelope) =>
    readWorldClimateEnabled(envelope) ?? true;

class StoopCreatorRef {
  final String id;
  final String displayName;

  final String? verification;
  const StoopCreatorRef({
    required this.id,
    required this.displayName,
    this.verification,
  });

  factory StoopCreatorRef.fromJson(Map<String, dynamic> j) => StoopCreatorRef(
    id: j['id'] as String? ?? '',
    displayName: j['displayName'] as String? ?? '',
    verification: stoopVerificationOf(j['verification']),
  );
}

class StoopCard {
  final String id;
  final String name;
  final String summary;

  final String type;
  final bool nsfw;

  final int score;
  final int downloadCount;
  final bool modPick;
  final StoopCreatorRef? creator;

  final String? originalCreator;
  final String? primaryAssetId;

  final Map<String, dynamic> card;

  final bool? climateEnabled;

  final int? tokenCount;

  /// Server-derived card mode (bot / scenario); null or unknown = ordinary.
  final String? cardMode;

  const StoopCard({
    required this.id,
    required this.name,
    required this.summary,
    required this.type,
    required this.nsfw,
    required this.score,
    required this.downloadCount,
    required this.modPick,
    required this.creator,
    this.originalCreator,
    required this.primaryAssetId,
    this.tokenCount,
    this.cardMode,
    this.card = const {},
    this.climateEnabled,
  });

  bool get isGroup => type == 'GROUP';
  bool get isWorld => type == 'WORLD';

  StoopCard withStats({required int score, required int downloadCount}) =>
      StoopCard(
        id: id,
        name: name,
        summary: summary,
        type: type,
        nsfw: nsfw,
        score: score,
        downloadCount: downloadCount,
        modPick: modPick,
        creator: creator,
        originalCreator: originalCreator,
        primaryAssetId: primaryAssetId,
        tokenCount: tokenCount,
        cardMode: cardMode,
        card: card,
        climateEnabled: climateEnabled,
      );

  factory StoopCard.fromJson(Map<String, dynamic> j) => StoopCard(
    id: j['id'] as String? ?? '',
    name: j['name'] as String? ?? '',
    summary: j['summary'] as String? ?? '',
    type: j['type'] as String? ?? 'SOLO',
    nsfw: j['nsfw'] as bool? ?? false,
    score: (j['score'] as num?)?.toInt() ?? 0,
    downloadCount: (j['downloadCount'] as num?)?.toInt() ?? 0,
    modPick: j['modPick'] as bool? ?? false,
    creator: j['creator'] is Map<String, dynamic>
        ? StoopCreatorRef.fromJson(j['creator'] as Map<String, dynamic>)
        : null,
    originalCreator:
        (j['originalCreator'] as String?)?.trim().isNotEmpty == true
        ? (j['originalCreator'] as String).trim()
        : null,
    primaryAssetId: j['primaryAssetId'] as String?,
    tokenCount: (j['tokenCount'] as num?)?.toInt(),
    cardMode: j['cardMode'] as String?,
    card: j['card'] is Map
        ? Map<String, dynamic>.from(j['card'] as Map)
        : const {},
    climateEnabled: readWorldClimateEnabled(j),
  );
}

bool stoopCardClimateEnabled(StoopCard card) {
  final envelopeFlag = readWorldClimateEnabled(card.card);
  if (envelopeFlag != null) return envelopeFlag;
  return card.climateEnabled ?? card.card.isNotEmpty;
}

class StoopCardStats {
  final String cardId;
  final int score;
  final int downloadCount;
  const StoopCardStats({
    required this.cardId,
    required this.score,
    required this.downloadCount,
  });

  factory StoopCardStats.fromJson(Map<String, dynamic> j) => StoopCardStats(
    cardId: j['cardId'] as String? ?? '',
    score: (j['score'] as num?)?.toInt() ?? 0,
    downloadCount: (j['downloadCount'] as num?)?.toInt() ?? 0,
  );

  bool applyTo(List<StoopCard> cards) {
    var hit = false;
    for (var i = 0; i < cards.length; i++) {
      if (cards[i].id == cardId) {
        cards[i] = cards[i].withStats(
          score: score,
          downloadCount: downloadCount,
        );
        hit = true;
      }
    }
    return hit;
  }
}

class StoopBrowsePage {
  final int total;
  final int page;
  final List<StoopCard> items;
  const StoopBrowsePage({
    required this.total,
    required this.page,
    required this.items,
  });

  factory StoopBrowsePage.fromJson(Map<String, dynamic> j) => StoopBrowsePage(
    total: (j['total'] as num?)?.toInt() ?? 0,
    page: (j['page'] as num?)?.toInt() ?? 0,
    items: ((j['items'] as List?) ?? const [])
        .map((e) => StoopCard.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class StoopCardDetail {
  final String id;
  final String name;
  final String summary;
  final String type;
  final bool nsfw;
  final int score;
  final int downloadCount;
  final int version;

  final int? tokenCount;

  /// Server-derived card mode (bot / scenario); null or unknown = ordinary.
  final String? cardMode;
  final StoopCreatorRef? creator;

  final String? originalCreator;

  final Map<String, dynamic> card;
  final List<String> tags;
  final String? primaryAssetId;

  final int myVote;

  final bool commentsEnabled;

  final bool commentsLocked;

  const StoopCardDetail({
    required this.id,
    required this.name,
    required this.summary,
    required this.type,
    required this.nsfw,
    required this.score,
    required this.downloadCount,
    required this.version,
    this.tokenCount,
    this.cardMode,
    required this.creator,
    this.originalCreator,
    required this.card,
    required this.tags,
    required this.primaryAssetId,
    required this.myVote,
    this.commentsEnabled = false,
    this.commentsLocked = false,
  });

  bool get isGroup => type == 'GROUP';
  bool get isWorld => type == 'WORLD';

  factory StoopCardDetail.fromJson(Map<String, dynamic> j) => StoopCardDetail(
    id: j['id'] as String? ?? '',
    name: j['name'] as String? ?? '',
    summary: j['summary'] as String? ?? '',
    type: j['type'] as String? ?? 'SOLO',
    nsfw: j['nsfw'] as bool? ?? false,
    score: (j['score'] as num?)?.toInt() ?? 0,
    downloadCount: (j['downloadCount'] as num?)?.toInt() ?? 0,
    version: (j['version'] as num?)?.toInt() ?? 1,
    tokenCount: (j['tokenCount'] as num?)?.toInt(),
    cardMode: j['cardMode'] as String?,
    creator: j['creator'] is Map<String, dynamic>
        ? StoopCreatorRef.fromJson(j['creator'] as Map<String, dynamic>)
        : null,
    originalCreator:
        (j['originalCreator'] as String?)?.trim().isNotEmpty == true
        ? (j['originalCreator'] as String).trim()
        : null,
    card: (j['card'] as Map<String, dynamic>?) ?? const {},
    tags: ((j['tags'] as List?) ?? const []).map((e) => e.toString()).toList(),
    primaryAssetId: j['primaryAssetId'] as String?,
    myVote: (j['myVote'] as num?)?.toInt() ?? 0,
    commentsEnabled: j['commentsEnabled'] == true,
    commentsLocked: j['commentsLocked'] == true,
  );
}
