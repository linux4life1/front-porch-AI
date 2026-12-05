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

import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:front_porch_ai/services/llm_service.dart';

class OpenRouterClients {
  final Map<http.Client, Zone> _active = {};

  void add(http.Client client, GenerationParams params) {
    _active[client] = Zone.current;
    params.cancel?.whenCancelled.then((_) => _close(client));
  }

  void remove(http.Client client) => _active.remove(client);

  void abortAll() {
    for (final client in _active.keys.toList()) {
      _close(client);
    }
  }

  void _close(http.Client client) {
    final zone = _active.remove(client);
    if (zone != null) zone.run(client.close);
  }
}
