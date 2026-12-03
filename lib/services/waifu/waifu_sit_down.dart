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

import 'package:front_porch_ai/services/waifu/waifu_jail.dart';

enum WaifuMode { plan, build, yolo }

class WaifuPorchConsent {
  const WaifuPorchConsent({required this.pathMode, required this.honestyAccepted});

  final WaifuPathMode pathMode;
  final bool honestyAccepted;
}

bool waifuSkipHonestyQuiz(WaifuPorchConsent? consent) => consent != null && consent.honestyAccepted;

bool waifuHideHonestyForScope({required WaifuPorchConsent? consent, required WaifuPathMode pathMode}) {
  if (!waifuSkipHonestyQuiz(consent)) return false;
  if (pathMode == WaifuPathMode.folderJail) return true;
  return consent!.pathMode == WaifuPathMode.wholeDisk;
}

WaifuPorchConsent? waifuPorchConsentFromMap(Map<dynamic, dynamic> map) {
  final folder = map['folderRoot']?.toString() ?? '';
  if (folder.isEmpty) return null;
  final pathModeName = map['pathMode']?.toString() ?? '';
  if (pathModeName.isEmpty && map['honestyAccepted'] != true) return null;
  final pathMode = pathModeName == 'wholeDisk' ? WaifuPathMode.wholeDisk : WaifuPathMode.folderJail;
  if (map['honestyAccepted'] == false) return null;
  final honesty = map['honestyAccepted'] == true || pathModeName.isNotEmpty;
  if (!honesty) return null;
  return WaifuPorchConsent(pathMode: pathMode, honestyAccepted: true);
}

bool waifuCanSitDown({
  required bool honestyAccepted,
  required bool toolsSupported,
  required bool hasFolder,
  required bool hasCoworker,
}) {
  return honestyAccepted && toolsSupported && hasFolder && hasCoworker;
}

bool waifuResolveToolsSupported({required bool knownUnsupported, required bool paused}) => !knownUnsupported && !paused;
