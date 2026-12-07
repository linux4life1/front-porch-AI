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
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/chat/time_skip/time_skip.dart' show PendingSkip;
import 'package:front_porch_ai/services/image/image.dart';
import 'package:front_porch_ai/services/web/facade/chat/chance_time_wire.dart';
import 'package:front_porch_ai/services/web/facade/facades.dart';
import 'package:front_porch_ai/services/web/facade/settings/settings.dart';
import 'package:front_porch_ai/services/web/host/web_host_services.dart';
import 'package:front_porch_ai/services/web/streaming/stream_hub.dart';

class WebLiveRelays {
  WebLiveRelays(this._storage, this._services);

  final StorageService _storage;

  final WebHostServices _services;

  VoidCallback? _realismListener;
  bool _wasEvaluatingRealism = false;
  bool _wasAwaitingChanceTime = false;
  bool _wasPendingImageReview = false;
  (PendingSkip?, String?) _lastSkipAndCard = (null, null); // skip; card (§7)
  bool _wasTurnBusy = false;
  DateTime _lastProcessingSent = DateTime.fromMillisecondsSinceEpoch(0);
  int _lastProcessingTextLen = -1;
  bool _lastProcessingVerifying = false;
  bool _lastProcessingObjective = false;

  VoidCallback? _imageProgressListener;
  bool _wasImageGenerating = false;
  DateTime _lastImageProgressSent = DateTime.fromMillisecondsSinceEpoch(0);

  VoidCallback? _genStatusListener;
  VoidCallback? _llmReadyListener;
  VoidCallback? _packBoardListener;
  VoidCallback? _speedTestListener;
  bool? _lastLlmReady;
  String? _lastLlmHint;
  Timer? _genStatusTicker;
  bool _wasBroadcastingGenStatus = false;
  DateTime _lastGenStatusSent = DateTime.fromMillisecondsSinceEpoch(0);

  VoidCallback? _libraryListener;
  Timer? _libraryDebounce;
  VoidCallback? _settingsListener;
  VoidCallback? _modelListener;
  Timer? _settingsDebounce;

  void attachLive(StreamHub? streamHub) {
    final chatService = _services.chat;
    if (chatService != null && streamHub != null) {
      chatService.skipConfirmWebAsker = () => streamHub.hasClients;
      void onProcessing() {
        final realism = chatService.isEvaluatingRealism;
        final objective = chatService.isCheckingCompletion;
        final active = realism || objective;
        if (active) {
          final verifying = chatService.isVerifyingRealism;
          final text = chatService.realismEvalStreamTextClean;
          final now = DateTime.now();
          final transition = !_wasEvaluatingRealism || verifying != _lastProcessingVerifying || objective != _lastProcessingObjective;
          final textChanged = text.length != _lastProcessingTextLen;
          if (transition || (textChanged && now.difference(_lastProcessingSent).inMilliseconds >= 300)) {
            _lastProcessingSent = now;
            _lastProcessingTextLen = text.length;
            _lastProcessingVerifying = verifying;
            _lastProcessingObjective = objective;
            streamHub.broadcastProcessing({
              'event': 'processing',
              'active': true,
              'realism': realism,
              'objective': objective,
              'greeting': chatService.isProcessingGreeting,
              'verifying': verifying,
              'text': text,
            });
          }
        } else if (_wasEvaluatingRealism) {
          _lastProcessingTextLen = -1;
          streamHub.broadcastProcessing({'event': 'processing', 'active': false});
        }
        _wasEvaluatingRealism = active;

        final awaitingChance = chatService.isAwaitingChanceTime;
        if (awaitingChance != _wasAwaitingChanceTime) {
          streamHub.broadcast(
            awaitingChance
                ? {'event': 'chance_time', 'pending': true, 'data': ?chatService.webChanceTimeDisplay, ...chanceTimeKindWire(chatService)}
                : {'event': 'chance_time', 'pending': false},
          );
          _wasAwaitingChanceTime = awaitingChance;
        }
        final pendingReview = chatService.pendingImagePromptReview != null;
        if (pendingReview != _wasPendingImageReview) {
          streamHub.broadcast({'event': 'chat_updated'});
          _wasPendingImageReview = pendingReview;
        }
        final now = (chatService.pendingSkip, chatService.milestoneShowing?.id);
        if (now != _lastSkipAndCard) {
          _lastSkipAndCard = now;
          streamHub.broadcast({'event': 'chat_updated'});
        }
        final turnBusy = chatService.isGenerating || chatService.isSettlingTurn;
        if (_wasTurnBusy && !turnBusy) streamHub.broadcastChatUpdate();
        _wasTurnBusy = turnBusy;
      }

      _realismListener = onProcessing;
      chatService.addListener(onProcessing);
    }

    final kobold = _services.kobold;
    if (streamHub != null && chatService != null) {
      void onGenStatus() {
        final generating = chatService.isGenerating;
        if (!generating) {
          if (_wasBroadcastingGenStatus) {
            _wasBroadcastingGenStatus = false;
            streamHub.broadcast({'event': 'gen_status', 'active': false});
          }
          return;
        }
        final now = DateTime.now();
        if (now.difference(_lastGenStatusSent).inMilliseconds < 400) return;
        _lastGenStatusSent = now;
        _wasBroadcastingGenStatus = true;
        final live = chatService.activeLiveProgress;
        final fresh = live != null && live.isFresh;
        final measured = chatService.prefillMetricsAreMeasured;
        final speed = chatService.lastPerfData?['last_process_speed'];
        final perfSpeed = (measured && speed is num && speed > 0) ? speed.toDouble() : null;
        final ownElapsed =
            (chatService.isSummaryGenerating || chatService.isGrowthPassRunning || live?.heldBy != null || chatService.prefillElapsedSeconds <= 0)
            ? null
            : Duration(milliseconds: (chatService.prefillElapsedSeconds * 1000).round());
        final estFraction = fresh ? live.estimatedPromptFraction(tokensPerSecond: perfSpeed, requestElapsed: ownElapsed) : null;
        final secondsLeft = fresh ? live.estimatedPromptSecondsLeft(tokensPerSecond: perfSpeed, requestElapsed: ownElapsed) : null;
        streamHub.broadcast({
          'event': 'gen_status',
          'active': true,
          'phase': chatService.generationPhase.name,
          'elapsed': chatService.prefillElapsedSeconds,
          'busyWith': chatService.isSummaryGenerating ? 'journal' : (chatService.isGrowthPassRunning ? 'growth' : live?.heldBy),
          'queued': fresh ? live.waitingCount : 0,
          'promptCur': fresh ? live.promptCurrent : null,
          'promptTotal': fresh ? live.promptTotal : null,
          'promptConfirmed': fresh ? live.promptConfirmed : null,
          'promptDone': fresh && (live.confirmedFraction() ?? 0) >= 1.0,
          'estFraction': estFraction,
          'secondsLeft': secondsLeft?.round(),
          'genCur': fresh ? live.genCurrent : null,
          'genTotal': fresh ? live.genTotal : null,
        });
      }

      _genStatusListener = onGenStatus;
      chatService.addListener(onGenStatus);
      kobold?.addListener(onGenStatus);
      _genStatusTicker = Timer.periodic(const Duration(seconds: 1), (_) => onGenStatus());
    }

    final llm = _services.llm;
    if (streamHub != null && llm != null) {
      void onLlmReady() {
        final ready = llm.composerConnectionReady;
        final hint = llm.composerConnectionHint;
        if (_lastLlmReady == ready && _lastLlmHint == hint) return;
        _lastLlmReady = ready;
        _lastLlmHint = hint;
        streamHub.broadcastChatUpdate();
      }

      _llmReadyListener = onLlmReady;
      _lastLlmReady = llm.composerConnectionReady;
      _lastLlmHint = llm.composerConnectionHint;
      llm.addListener(onLlmReady);
      llm.openRouterService.addListener(onLlmReady);

      final test = llm.koboldSpeedTest;
      if (test != null) {
        void onSpeedTest() => streamHub.broadcast({'event': 'speed_test', 'speedTest': test.toJson()});
        _speedTestListener = onSpeedTest;
        test.addListener(onSpeedTest);
      }
    }

    final imageGen = _services.imageGen;
    if (streamHub != null && imageGen != null) {
      void onPackChanged() => streamHub.broadcast({'event': 'expression_pack_changed'});
      _packBoardListener = onPackChanged;
      expressionPackBoard.addListener(onPackChanged);
      void onImageProgress() {
        final generating = imageGen.isGenerating;
        if (!generating && !_wasImageGenerating) return;
        if (!generating) {
          streamHub.broadcast({'event': 'image_progress', 'generating': false});
          _wasImageGenerating = false;
          return;
        }
        final now = DateTime.now();
        if (_wasImageGenerating && now.difference(_lastImageProgressSent).inMilliseconds < 700) {
          return;
        }
        _lastImageProgressSent = now;
        final preview = imageGen.genPreview;
        String? previewUrl;
        if (preview != null && preview.length > 2) {
          final mime = (preview[0] == 0xFF && preview[1] == 0xD8) ? 'image/jpeg' : 'image/png';
          previewUrl = 'data:$mime;base64,${base64Encode(preview)}';
        }
        streamHub.broadcast({'event': 'image_progress', 'generating': true, 'progress': ?imageGen.genProgress, 'preview': ?previewUrl});
        _wasImageGenerating = true;
      }

      _imageProgressListener = onImageProgress;
      imageGen.addListener(onImageProgress);
    }
  }

  void attachLibrary(CharacterFacade characterFacade, StreamHub streamHub) {
    void onLibraryChanged() {
      characterFacade.invalidateAvatarVersions();
      _libraryDebounce?.cancel();
      _libraryDebounce = Timer(const Duration(milliseconds: 150), () {
        streamHub.broadcast({'event': 'library_changed'});
      });
    }

    _libraryListener = onLibraryChanged;
    characterFacade.onPlaceholderPortraitsFound = onLibraryChanged;
    _services.characters?.addListener(onLibraryChanged);
    _services.folders?.addListener(onLibraryChanged);
    _services.groups?.addListener(onLibraryChanged);
  }

  void attachSettings(StreamHub streamHub) {
    void onSettingsChanged() {
      _settingsDebounce?.cancel();
      _settingsDebounce = Timer(const Duration(milliseconds: 150), () {
        final picks = appearanceWire(_storage.appearance, _storage.uiSettings);
        streamHub.broadcast({
          'event': 'settings_changed',
          'theme': webThemeWire(_storage.appearance),
          'bubbleOpacity': _storage.uiSettings.bubbleOpacity,
          ..._storage.uiSettings.sidebarWireFields, // live sidebar orders
          'appearance': picks,
        });
      });
    }

    if (_services.tts case final tts?) {
      var phase = tts.zonosModelStatus.phase;
      void onModelChanged() {
        final current = tts.zonosModelStatus.phase;
        if (current == phase) return;
        phase = current;
        streamHub.broadcast({'event': 'voice_models_changed'});
      }

      _modelListener = onModelChanged;
      tts.addListener(onModelChanged);
    }
    _settingsListener = onSettingsChanged;
    _storage.addListener(onSettingsChanged);
  }

  bool get isWired =>
      _realismListener != null ||
      _genStatusListener != null ||
      _llmReadyListener != null ||
      _speedTestListener != null ||
      _imageProgressListener != null ||
      _packBoardListener != null ||
      _libraryListener != null ||
      _settingsListener != null ||
      _modelListener != null ||
      _genStatusTicker != null ||
      _libraryDebounce != null ||
      _settingsDebounce != null;

  void detach() {
    final chat = _services.chat;
    final llm = _services.llm;
    if (_realismListener != null) {
      chat?.removeListener(_realismListener!);
      _realismListener = null;
    }
    _wasEvaluatingRealism = false;
    _wasTurnBusy = false;
    _lastSkipAndCard = (null, null);
    chat?.skipConfirmWebAsker = () => false;
    if (_genStatusListener != null) {
      chat?.removeListener(_genStatusListener!);
      _services.kobold?.removeListener(_genStatusListener!);
      _genStatusListener = null;
    }
    _genStatusTicker?.cancel();
    _genStatusTicker = null;
    _wasBroadcastingGenStatus = false;
    if (_llmReadyListener != null) {
      llm?.removeListener(_llmReadyListener!);
      llm?.openRouterService.removeListener(_llmReadyListener!);
      _llmReadyListener = null;
    }
    if (_speedTestListener case final l?) {
      llm?.koboldSpeedTest?.removeListener(l);
      _speedTestListener = null;
    }
    _lastLlmReady = null;
    if (_packBoardListener != null) {
      expressionPackBoard.removeListener(_packBoardListener!);
      _packBoardListener = null;
    }
    _lastLlmHint = null;
    if (_imageProgressListener != null) {
      _services.imageGen?.removeListener(_imageProgressListener!);
      _imageProgressListener = null;
    }
    _wasImageGenerating = false;
    if (_settingsListener != null) {
      _storage.removeListener(_settingsListener!);
      _settingsListener = null;
    }
    _settingsDebounce?.cancel();
    _settingsDebounce = null;
    if (_modelListener case final listener?) {
      _services.tts?.removeListener(listener);
      _modelListener = null;
    }
    if (_libraryListener != null) {
      _services.characters?.removeListener(_libraryListener!);
      _services.folders?.removeListener(_libraryListener!);
      _services.groups?.removeListener(_libraryListener!);
      _libraryListener = null;
    }
    _libraryDebounce?.cancel();
    _libraryDebounce = null;
  }
}
