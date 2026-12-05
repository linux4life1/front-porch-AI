// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

String? stoopVerificationOf(Object? raw) {
  if (raw == 'gold' || raw == 'blue' || raw == 'silver') return raw as String;
  return null;
}

class BackporchUser {
  final String id;
  final String email;
  final String displayName;

  final String? verification;

  final String role;

  final bool ageVerified;

  final bool emailVerified;

  final bool nsfwEnabled;

  final String? acceptedPolicyVersion;

  final bool twoFactorEnabled;

  final String bio;
  final List<String> profileLinks;

  final String? avatarAssetId;

  final bool avatarLocked;

  final DateTime? createdAt;

  final String? pendingEmail;

  final bool emailVerifiedKnown;

  const BackporchUser({
    required this.id,
    required this.email,
    required this.displayName,
    this.verification,
    required this.role,
    required this.ageVerified,
    this.emailVerified = true,
    this.emailVerifiedKnown = true,
    required this.nsfwEnabled,
    required this.acceptedPolicyVersion,
    required this.twoFactorEnabled,
    this.bio = '',
    this.profileLinks = const [],
    this.avatarAssetId,
    this.avatarLocked = false,
    this.createdAt,
    this.pendingEmail,
  });

  bool get isModerator => role == 'MOD' || role == 'OWNER';

  factory BackporchUser.fromJson(Map<String, dynamic> json) => BackporchUser(
    id: json['id'] as String? ?? '',
    email: json['email'] as String? ?? '',
    displayName: json['displayName'] as String? ?? '',
    verification: stoopVerificationOf(json['verification']),
    role: json['role'] as String? ?? 'USER',
    ageVerified: json['ageVerified'] as bool? ?? false,
    emailVerified: json['emailVerified'] as bool? ?? true,
    emailVerifiedKnown: json.containsKey('emailVerified'),
    nsfwEnabled: json['nsfwEnabled'] as bool? ?? false,
    acceptedPolicyVersion: json['acceptedPolicyVersion'] as String?,
    twoFactorEnabled: json['twoFactorEnabled'] as bool? ?? false,
    bio: json['bio'] as String? ?? '',
    profileLinks: ((json['profileLinks'] as List?) ?? const []).whereType<String>().toList(),
    avatarAssetId: json['avatarAssetId'] as String?,
    avatarLocked: json['avatarLocked'] as bool? ?? false,
    createdAt: json['createdAt'] is String ? DateTime.tryParse(json['createdAt'] as String) : null,
    pendingEmail: json['pendingEmail'] as String?,
  );
}
