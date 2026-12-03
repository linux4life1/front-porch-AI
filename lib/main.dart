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
import 'dart:ui' show AppExitResponse;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

import 'package:front_porch_ai/services/backup/pending_restore.dart';
import 'package:front_porch_ai/ui/pages/backups/backup_restart.dart';
import 'package:front_porch_ai/app/app.dart';
import 'package:front_porch_ai/app_version.dart';
import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/database/data_migration_service.dart';
import 'package:front_porch_ai/services/prefs_recovery.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/web_server_host.dart';
import 'package:front_porch_ai/ui/layout/main_layout.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';
import 'package:front_porch_ai/utils/utils.dart' show StartupTrace, formatRelativeTime;

void _mark(String step) => StartupTrace.mark(step);

void main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  _mark('binding ready');
  await windowManager.ensureInitialized();
  _mark('windowManager.ensureInitialized');

  installSignalHandlers();
  await healPrefsAndConsolidateFiles();
  final boot = await openDatabaseGuarded();
  if (boot == null) return; // DbInitErrorApp is already running
  final prefs = await SharedPreferences.getInstance();
  final background = launchBackground(prefs);
  await paintLaunchBackground(background);
  Widget root() => _buildRootWidget(boot.db, boot.needsMigration, prefs);
  if (Platform.isWindows) {
    runApp(root());
    await showMainWindow(background: background);
    return;
  }
  await showMainWindow(background: background);
  runApp(root());
}

Widget _buildRootWidget(AppDatabase db, bool needsMigration, SharedPreferences prefs) =>
    buildRootWidget(db, needsMigration, app: const MyApp(), bootPrefs: prefs);

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WindowListener, WidgetsBindingObserver {
  bool _overlaysArmed = false;
  bool _updateChecked = false;

  late final StartupRecovery _recovery = StartupRecovery(setState);
  final WindowBoundsTracker _bounds = WindowBoundsTracker();
  final AppShutdown _shutdown = AppShutdown();

  AppLifecycleListener? _appExitListener;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    WidgetsBinding.instance.addObserver(this);
    if (Platform.isMacOS) {
      _appExitListener = AppLifecycleListener(onExitRequested: _onAppExitRequested);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _mark('FIRST FRAME (user sees the app)');
      if (mounted) setState(() => _overlaysArmed = true);
      await _bounds.captureInitial();
      await _recovery.checkDbHealth(context);
      await _recovery.showStableDbImportIfNeeded(context);
      await _recovery.runMigrationIfNeeded(context);
      try {
        final db = await AppDatabase.instance();
        await db.purgeSoftDeletes();
      } catch (e) {
        debugPrint('[Startup] Soft-delete purge failed: $e');
      }
      try {
        await DataMigrationService.cleanupLegacyFiles();
      } catch (e) {
        debugPrint('[Startup] Legacy file cleanup failed: $e');
      }
    });
  }

  @override
  void dispose() {
    _appExitListener?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    windowManager.removeListener(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() {
    Provider.of<StorageService>(
      context,
      listen: false,
    ).appearance.setPlatformBrightness(WidgetsBinding.instance.platformDispatcher.platformBrightness);
  }

  @override
  void onWindowResized() async {
    await _bounds.onResized();
  }

  @override
  void onWindowMoved() async {
    await _bounds.onMoved();
  }

  @override
  void onWindowUnmaximize() async {
    await _bounds.onUnmaximized();
  }

  @override
  void onWindowClose() async {
    if (!_shutdown.started && !await UnsavedChanges.instance.confirmLeave()) {
      return;
    }
    _shutdown.run(context, _bounds);
  }

  Future<AppExitResponse> _onAppExitRequested() async {
    if (_shutdown.started) {
      return AppExitResponse.cancel;
    }
    if (!await UnsavedChanges.instance.confirmLeave()) {
      return AppExitResponse.cancel;
    }
    await _shutdown.run(context, _bounds);
    return AppExitResponse.exit; // unreachable on macOS
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<StorageService>(
      builder: (context, storage, child) {
        final appearance = storage.appearance;
        return MaterialApp(
          title: appWindowTitle,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.build(
            palettes: appearance.resolvedPalettes(),
            brightness: appearance.brightness,
            font: appearance.font,
            corners: appearance.corners,
          ),
          home: Builder(
            builder: (context) {
              if (!_updateChecked) {
                _updateChecked = true;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (PrefsRecovery.recovered) {
                    final from = PrefsRecovery.restoredFrom;
                    showWarmDialog<void>(
                      context,
                      title: from == null ? 'Your settings were reset' : 'Your settings were restored',
                      icon: Icons.settings_backup_restore_rounded,
                      content: WarmDialogText(
                        from == null
                            ? 'Front Porch AI found its settings file damaged '
                                  '(this can happen after a crash or power '
                                  'loss) and started fresh so the app could '
                                  'open. Your characters and chats are '
                                  'unaffected.\n\n'
                                  'If you had moved your storage folder, '
                                  'point the app back at it in Settings and '
                                  'everything will reappear.'
                            : 'Front Porch AI found its settings file damaged '
                                  '(this can happen after a crash or power '
                                  'loss) and put back the copy saved '
                                  '${formatRelativeTime(from)}. Settings changed '
                                  'after that may need setting again. Your '
                                  'characters and chats are unaffected.',
                      ),
                      actions: [warmDialogCancel(context, label: 'OK')],
                    );
                  }
                  final restored = PendingRestore.lastOutcome;
                  if (restored != null) showRestoreOutcome(context, restored);
                  checkForAppUpdates(context).then((_) {
                    if (context.mounted) checkKoboldEngine(context);
                  });
                  autoStartWebServer(context);
                  BackupService.startAutoBackup();
                  try {
                    final chatService = Provider.of<ChatService>(context, listen: false);
                    final tts = Provider.of<TtsService>(context, listen: false);
                    chatService.setTtsService(tts);
                  } catch (e) {
                    debugPrint('[Startup] TTS not wired into chat: $e');
                  }
                  try {
                    final chatService = Provider.of<ChatService>(context, listen: false);
                    final classifier = Provider.of<ExpressionClassifierService>(context, listen: false);
                    chatService.setExpressionClassifierService(classifier);
                  } catch (e) {
                    debugPrint('[Startup] Expression classifier not wired into chat: $e');
                  }
                  try {
                    final chatService = Provider.of<ChatService>(context, listen: false);
                    chatService.setImageGenService(Provider.of<ImageGenService>(context, listen: false));
                  } catch (e) {
                    debugPrint('[Startup] Image gen not wired into chat: $e');
                  }
                  try {
                    final updateService = Provider.of<UpdateService>(context, listen: false);
                    updateService.setShutdownCallback(() async {
                      try {
                        final kobold = Provider.of<KoboldService>(context, listen: false);
                        if (kobold.isRunning || kobold.isStarting) {
                          await kobold.stopKobold();
                        }
                      } catch (e) {
                        debugPrint('[Update] Kobold stop before exit failed: $e');
                      }
                      try {
                        final webServer = Provider.of<WebServerHost>(context, listen: false);
                        if (webServer.isRunning) await webServer.stop();
                      } catch (e) {
                        debugPrint('[Update] Web server stop before exit failed: $e');
                      }
                    });
                  } catch (e) {
                    debugPrint('[Startup] Update shutdown hook not wired: $e');
                  }
                });
              }

              final storage = Provider.of<StorageService>(context);
              final width = MediaQuery.of(context).size.width;

              final responsiveScale = (width / 1280).clamp(0.85, 1.5);

              final effectiveScale = responsiveScale * storage.uiSettings.textScale;

              return MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(effectiveScale)),
                child: Stack(
                  children: [
                    const MainLayout(),
                    if (_overlaysArmed) const SetupOverlay(),
                    if (_overlaysArmed) const RemoteLockOverlay(),
                    if (_recovery.isDbCorrupt)
                      DbCorruptionOverlay(
                        backups: _recovery.availableBackups,
                        onRestore: (backup) => _recovery.restoreBackup(this.context, backup),
                        onContinue: () => _recovery.continueWithoutRestoring(this.context),
                      ),
                    if (_recovery.isMigrating)
                      MigrationOverlay(
                        step: _recovery.migrationStep,
                        current: _recovery.migrationCurrent,
                        total: _recovery.migrationTotal,
                      ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}
