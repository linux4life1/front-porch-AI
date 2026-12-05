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

import 'package:front_porch_ai/services/kobold_service.dart';

class ChatLifetime {
  ChatLifetime(this._kobold);

  final KoboldService _kobold;

  bool _disposed = false;

  int _chatScreens = 0;

  bool get disposed => _disposed;

  void dispose() => _disposed = true;

  bool get chatScreenOpen => _chatScreens != 0;

  void screenOpened(String? openChat) {
    if (_chatScreens++ == 0) chatOpened(openChat);
  }

  void screenClosed() {
    if (_chatScreens > 0 && --_chatScreens == 0) chatOpened(null);
  }

  void chatOpened(String? chat) {
    try {
      _kobold.openChat(chat);
    } on Object catch (e) {
      debugPrint('[Chat] KoboldCpp could not be told which chat is open: $e');
    }
  }
}
