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

import 'settings_base.dart';

class WebServerSettings with SettingsBase {
  bool _webServerEnabled = false;

  bool _webServerStarting = false;
  int _webServerPort = 8085;

  bool _webServerAllowLan = false;

  String _webServerNgrokAuthToken = '';

  bool _webServerAutoRemote = false;

  bool get webServerEnabled => _webServerEnabled;
  bool get webServerStarting => _webServerStarting;
  int get webServerPort => _webServerPort;
  bool get webServerAllowLan => _webServerAllowLan;
  String get webServerNgrokAuthToken => _webServerNgrokAuthToken;
  bool get webServerAutoRemote => _webServerAutoRemote;

  void load() {
    _webServerEnabled = prefs?.getBool(k('web_server_enabled')) ?? false;
    _webServerStarting = prefs?.getBool(k('web_server_starting')) ?? false;
    _webServerPort = prefs?.getInt(k('web_server_port')) ?? 8085;
    _webServerAllowLan = prefs?.getBool(k('web_server_allow_lan')) ?? false;
    _webServerNgrokAuthToken = prefs?.getString(k('web_server_ngrok_authtoken')) ?? '';
    _webServerAutoRemote = prefs?.getBool(k('web_server_auto_remote')) ?? false;
  }

  Future<void> setWebServerEnabled(bool value) async {
    _webServerEnabled = value;
    await prefs?.setBool(k('web_server_enabled'), value);
    notify();
  }

  Future<void> setWebServerStarting(bool value) async {
    _webServerStarting = value;
    await prefs?.setBool(k('web_server_starting'), value);
  }

  Future<void> setWebServerPort(int value) async {
    _webServerPort = value;
    await prefs?.setInt(k('web_server_port'), value);
    notify();
  }

  Future<void> setWebServerAllowLan(bool value) async {
    _webServerAllowLan = value;
    await prefs?.setBool(k('web_server_allow_lan'), value);
    notify();
  }

  Future<void> setWebServerNgrokAuthToken(String value) async {
    _webServerNgrokAuthToken = value;
    await prefs?.setString(k('web_server_ngrok_authtoken'), value);
    notify();
  }

  Future<void> setWebServerAutoRemote(bool value) async {
    _webServerAutoRemote = value;
    await prefs?.setBool(k('web_server_auto_remote'), value);
    notify();
  }
}
