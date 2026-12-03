// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

class StoopCharacter {
  final String id;
  final String name;

  final String type;
  final bool nsfw;

  final String status;

  final String? rejectionNote;
  final String summary;

  final String? originalCreator;
  final int version;
  final int downloadCount;
  final String? primaryAssetId;

  final String? originStableId;

  final bool commentsEnabled;

  const StoopCharacter({
    required this.id,
    required this.name,
    required this.type,
    required this.nsfw,
    required this.status,
    required this.rejectionNote,
    required this.summary,
    this.originalCreator,
    required this.version,
    required this.downloadCount,
    required this.primaryAssetId,
    this.originStableId,
    this.commentsEnabled = false,
  });

  bool get isApproved => status == 'APPROVED';
  bool get isRejected => status == 'REJECTED' || status == 'TAKEN_DOWN';

  factory StoopCharacter.fromJson(Map<String, dynamic> json) => StoopCharacter(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? '',
    type: json['type'] as String? ?? 'SOLO',
    nsfw: json['nsfw'] as bool? ?? false,
    status: json['status'] as String? ?? 'PENDING',
    rejectionNote: json['rejectionNote'] as String?,
    summary: json['summary'] as String? ?? '',
    originalCreator: (json['originalCreator'] as String?)?.trim().isNotEmpty == true
        ? (json['originalCreator'] as String).trim()
        : null,
    version: (json['version'] as num?)?.toInt() ?? 1,
    downloadCount: (json['downloadCount'] as num?)?.toInt() ?? 0,
    primaryAssetId: json['primaryAssetId'] as String?,
    originStableId: json['originStableId'] as String?,
    commentsEnabled: json['commentsEnabled'] == true,
  );
}
