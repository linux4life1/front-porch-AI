// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The call to the engine that is open now, so Stop can cut it.

import 'dart:async';

import 'package:http/http.dart' as http;

class KoboldWire {
  http.Client? _held;
  Zone _heldZone = Zone.root;

  void hold(http.Client client) {
    _held = client;
    _heldZone = Zone.current;
  }

  void release(http.Client? client) {
    if (identical(_held, client)) _held = null;
  }

  bool holds(http.Client client) => identical(_held, client);

  void cut() {
    final held = _held;
    _held = null;
    if (held != null) _heldZone.run(held.close);
  }
}
