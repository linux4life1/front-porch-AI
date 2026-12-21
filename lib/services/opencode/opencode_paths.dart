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

import 'dart:io';

import 'package:path/path.dart' as p;

class OpenCodeCloset {
  OpenCodeCloset(this.rootPath);

  final String rootPath;

  String get binDir => p.join(rootPath, 'opencode-bin');

  String get binaryName => Platform.isWindows ? 'opencode.exe' : 'opencode';

  String get binaryPath => p.join(binDir, binaryName);

  String get homeDir => p.join(binDir, 'home');

  String get configDir => p.join(binDir, 'config');

  String get configFilePath => p.join(configDir, 'opencode.json');

  String get dataDir => p.join(binDir, 'data');

  String get cacheDir => p.join(binDir, 'cache');

  String get logDir => p.join(binDir, 'log');

  String get serveLogPath => p.join(logDir, 'serve.log');

  String get stateDir => p.join(binDir, 'state');

  String get unpackDir => p.join(binDir, 'unpack');

  Future<void> ensureLayout() async {
    for (final dir in [binDir, homeDir, configDir, dataDir, cacheDir, logDir, stateDir]) {
      await Directory(dir).create(recursive: true);
    }
  }
}

Map<String, String> openCodeIsolatedEnvironment(OpenCodeCloset closet, {String? pwd}) {
  return {
    // The pinned server reads XDG config before applying its disable flags.
    'HOME': closet.homeDir,
    'USERPROFILE': closet.homeDir,
    'XDG_CONFIG_HOME': closet.homeDir,
    'XDG_CACHE_HOME': closet.cacheDir,
    'XDG_STATE_HOME': closet.stateDir,
    if (pwd != null && pwd.isNotEmpty) 'PWD': pwd,
    'OPENCODE_CONFIG': closet.configFilePath,
    // CONFIG_DIR triggers an unnecessary npm install. CONFIG already
    // contains absolute plugin paths and all managed settings.
    // The history plugin is self-contained. A first-run npm install can
    // block the session before the provider even receives a request.
    'npm_config_offline': 'true',
    'FPAI_PROJECT_NPM_OFFLINE': ?Platform.environment['npm_config_offline'],
    'OPENCODE_DISABLE_DEFAULT_PLUGINS': 'true',
    'OPENCODE_DATA_DIR': closet.dataDir,
    'OPENCODE_CACHE_DIR': closet.cacheDir,
    'OPENCODE_LOG_DIR': closet.logDir,
    'OPENCODE_LOG_LEVEL': 'DEBUG',
    'XDG_DATA_HOME': closet.dataDir,
    'OPENCODE_STATE_DIR': closet.stateDir,
    'OPENCODE_DISABLE_MODELS_FETCH': 'true',
    'OPENCODE_DISABLE_GLOBAL_CONFIG': 'true',
    'OPENCODE_DISABLE_PROJECT_CONFIG': 'true',
    'OPENCODE_ENABLE_QUESTION_TOOL': 'true',
    'OPENCODE_APPNAME': 'frontporch-waifu',
  };
}

List<String> openCodeServeArgs(int port) => ['serve', '--hostname', '127.0.0.1', '--port', '$port', '--print-logs', '--log-level', 'DEBUG'];
