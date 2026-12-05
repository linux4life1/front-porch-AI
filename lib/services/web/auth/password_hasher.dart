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
import 'dart:isolate';
import 'dart:math';

import 'package:hashlib/hashlib.dart';

class PasswordHasher {
  const PasswordHasher({this.security = defaultSecurity});

  static const Argon2Security defaultSecurity = Argon2Security('fpa', m: 65536, t: 3, p: 4);
  static const int _hashLength = 32;
  static const int _saltBytes = 16;

  final Argon2Security security;

  Future<String> hash(String password) {
    final rng = Random.secure();
    final salt = List<int>.generate(_saltBytes, (_) => rng.nextInt(256));
    final pwBytes = utf8.encode(password);
    final cost = security;
    return Isolate.run(() {
      return argon2id(pwBytes, salt, hashLength: _hashLength, security: cost).encoded();
    });
  }

  Future<bool> verify(String password, String encoded) {
    final pwBytes = utf8.encode(password);
    return Isolate.run(() {
      try {
        return argon2Verify(encoded, pwBytes);
      } catch (_) {
        return false;
      }
    });
  }
}
