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

import 'package:flutter/foundation.dart';

class ImageGenStatus {
  ImageGenStatus(this.notify);

  final VoidCallback notify;

  bool isGenerating = false;

  bool packFlight = false;
  String statusMessage = '';
  Uint8List? lastGeneratedImage;
  String? lastSavedPath;

  double? genProgress;
  Uint8List? genPreview;

  void updateGenProgress(double? progress, [Uint8List? preview]) {
    genProgress = progress;
    if (preview != null) genPreview = preview;
    notify();
  }

  void say(String message) {
    statusMessage = message;
    notify();
  }

  void endGenerationLock() {
    if (packFlight) return;
    isGenerating = false;
  }
}
