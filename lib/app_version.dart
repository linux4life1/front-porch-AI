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

const String appVersion = '1.0.0';

bool get isPreRelease {
  final lower = appVersion.toLowerCase();
  return lower.contains('-alpha') ||
      lower.contains('-beta') ||
      lower.contains('-rc') ||
      lower.contains('-dev') ||
      lower.contains('-nightly') ||
      lower.contains('rawhide');
}

bool get isNightlyBuild {
  final lower = appVersion.toLowerCase();
  return lower.contains('rawhide') || lower.contains('nightly');
}

String windowTitleForVersion(String version) {
  final lower = version.toLowerCase();
  final rawhide = lower.contains('rawhide') || lower.contains('nightly');
  return rawhide ? 'Front Porch AI Rawhide' : 'Front Porch AI';
}

String get appWindowTitle => windowTitleForVersion(appVersion);

String get stableVersionBase => appVersion.split('-').first;
