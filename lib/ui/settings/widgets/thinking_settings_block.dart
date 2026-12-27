// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Off chip + this model's real strength chips. Off is locked when the model
// cannot disable reasoning. A Nano poke at pick time fills the menu when the
// provider does not advertise it.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/services/capability/capability.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/storage/settings/remote_api_key_vault.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';
import 'package:front_porch_ai/ui/settings/widgets/thinking_strength_control.dart';

class ThinkingSettingsBlock extends StatefulWidget {
  const ThinkingSettingsBlock({
    super.key,
    required this.enabled,
    required this.onEnabledChanged,
    required this.effort,
    required this.onEffortChanged,
    this.modelId = '',
    this.compact = false,
    this.showHeading = true,
  });

  final bool enabled;
  final ValueChanged<bool> onEnabledChanged;
  final String effort;
  final ValueChanged<String> onEffortChanged;
  final String modelId;
  final bool compact;
  final bool showHeading;

  @override
  State<ThinkingSettingsBlock> createState() => _ThinkingSettingsBlockState();
}

class _ThinkingSettingsBlockState extends State<ThinkingSettingsBlock> {
  final Set<String> _unread = {};

  static const _kRetryDelays = [Duration(seconds: 5), Duration(seconds: 10), Duration(seconds: 15)];
  Timer? _retry;
  int _retries = 0;

  @override
  void initState() {
    super.initState();
    kReasoningEffortCatalogTick.addListener(_onCatalog);
    WidgetsBinding.instance.addPostFrameCallback((_) => _kickProbe());
  }

  @override
  void didUpdateWidget(ThinkingSettingsBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.modelId != widget.modelId) _kickProbe();
  }

  @override
  void dispose() {
    kReasoningEffortCatalogTick.removeListener(_onCatalog);
    _retry?.cancel();
    super.dispose();
  }

  void _onCatalog() {
    if (mounted) setState(() {});
  }

  StorageService? get _storage {
    try {
      return Provider.of<StorageService>(context, listen: false);
    } catch (_) {
      return null;
    }
  }

  bool get _isLocal {
    try {
      return Provider.of<LLMProvider>(context, listen: false).isLocal;
    } catch (_) {
      return false;
    }
  }

  bool get _isOmlx {
    try {
      return Provider.of<LLMProvider>(context, listen: false).activeBackend == BackendType.omlx;
    } catch (_) {
      return false;
    }
  }

  void _kickProbe({bool retry = false}) {
    if (!mounted) return;
    if (!retry) {
      _retry?.cancel();
      _retries = 0;
    }
    final storage = _storage;
    if (storage == null) return;
    if (_isLocal) {
      final path = _localModelPath;
      if (path.isEmpty) return;
      if (ReasoningSupportResolver.instance.isResolved(path)) return;
      unawaited(ReasoningSupportResolver.instance.resolveLocalGguf(path));
      return;
    }
    if (_isOmlx) {
      final model = widget.modelId;
      if (model.isEmpty) return;
      if (ReasoningSupportResolver.instance.isResolved(model)) return;
      _watch(
        model,
        ReasoningSupportResolver.instance.resolveOmlx(apiUrl: kOmlxApiV1, modelName: model, apiKey: storage.backendSettings.remoteApiKeyFor(kOmlxApiV1)),
        retry: retry,
      );
      return;
    }
    if (isLocalRemoteUrl(storage.backendSettings.remoteApiUrl)) {
      final model = widget.modelId;
      if (model.isEmpty) return;
      if (ReasoningSupportResolver.instance.isResolved(model)) return;
      _watch(
        model,
        ReasoningSupportResolver.instance.resolveLmStudio(
          apiUrl: storage.backendSettings.remoteApiUrl,
          modelName: model,
          apiKey: storage.backendSettings.remoteApiKeyFor(storage.backendSettings.remoteApiUrl),
        ),
        retry: retry,
      );
      return;
    }
    if (widget.modelId.isEmpty) return;
    _watch(
      widget.modelId,
      probeReasoningEfforts(model: widget.modelId, apiUrl: storage.backendSettings.remoteApiUrl, apiKey: storage.backendSettings.remoteApiKey),
    );
  }

  void _watch(String model, Future<Object?> read, {bool retry = false}) {
    if (!retry) _unread.remove(model);
    unawaited(() async {
      try {
        await read;
      } catch (e) {
        debugPrint('[Thinking] reading $model\'s thinking mode failed: $e');
      }
      if (!mounted) return;
      final missed = _stillReading(model);
      setState(() {
        if (missed) {
          _unread.add(model);
        } else {
          _unread.remove(model);
        }
      });
      final local = _isOmlx || _isLocalRemote;
      if (!missed || !local || model != widget.modelId) return;
      if (_retries >= _kRetryDelays.length) return;
      _retry?.cancel();
      _retry = Timer(_kRetryDelays[_retries++], () => _kickProbe(retry: true));
    }());
  }

  bool _stillReading(String model) {
    if (model.isEmpty) return false;
    if (_isOmlx || _isLocalRemote) {
      return !ReasoningSupportResolver.instance.isResolved(model);
    }
    return !_isLocal && reasoningEffortMenuPending(model, apiUrl: _storage?.backendSettings.remoteApiUrl ?? '');
  }

  String get _localModelPath {
    final preset = _storage?.backendSettings.activeKcppsPath;
    if (preset != null && preset.isNotEmpty) {
      return _storage?.backendSettings.kcppsModelPath ?? '';
    }
    return _storage?.backendSettings.lastUsedModelPath ?? '';
  }

  ThinkingSupport? get _templateSupport {
    if (_isLocal) {
      final path = _localModelPath;
      return path.isEmpty ? null : ReasoningSupportResolver.instance.peek(path);
    }
    if (_isOmlx || _isLocalRemote) {
      final id = widget.modelId;
      return id.isEmpty ? null : ReasoningSupportResolver.instance.peek(id);
    }
    return null;
  }

  bool get _isLocalRemote {
    final url = _storage?.backendSettings.remoteApiUrl ?? '';
    return url.isNotEmpty && isLocalRemoteUrl(url);
  }

  @override
  Widget build(BuildContext context) {
    final local = _isLocal;
    final templateSupport = _templateSupport;
    final effectiveModelId = local ? (templateSupport == null ? '' : _localModelPath) : widget.modelId;
    final mandatory = reasoningEffortIsMandatory(effectiveModelId);
    final thinkingOn = local ? widget.enabled : reasoningEffortThinkingOn(widget.modelId, widget.enabled);
    final unanswered = _stillReading(widget.modelId);
    final unread = unanswered && _unread.contains(widget.modelId);
    final pending = unanswered && !unread;
    final localCannotThink = templateSupport == ThinkingSupport.none;
    final toggleOnly = templateSupport == ThinkingSupport.toggle || reasoningEffortIsToggleOnly(effectiveModelId);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (localCannotThink)
          Padding(
            padding: EdgeInsets.only(top: widget.compact ? 2 : 4),
            child: Text(
              'This model has no thinking mode — its chat template never '
              'produces think-steps, so there is nothing to turn on.',
              style: TextStyle(color: AppColors.textTertiary(context), fontSize: 12, height: 1.35),
            ),
          ),
        if (toggleOnly)
          Padding(
            padding: EdgeInsets.only(top: widget.compact ? 2 : 4),
            child: Text(
              'This model thinks on or off only — it has no strength levels '
              'to pick.',
              style: TextStyle(color: AppColors.textTertiary(context), fontSize: 12, height: 1.35),
            ),
          ),
        if (mandatory)
          Padding(
            padding: EdgeInsets.only(top: widget.compact ? 2 : 4),
            child: Text(
              'This model always thinks — Off is not available.',
              style: TextStyle(color: AppColors.textTertiary(context), fontSize: 12, height: 1.35),
            ),
          ),
        if (pending)
          Padding(
            padding: EdgeInsets.only(top: widget.compact ? 2 : 4),
            child: Text(
              (_isOmlx || _isLocalRemote) ? 'Reading this model\'s thinking mode…' : 'Asking this provider which thinking levels it accepts…',
              style: TextStyle(color: AppColors.textTertiary(context), fontSize: 12, height: 1.35),
            ),
          ),
        if (unread)
          Padding(
            padding: EdgeInsets.only(top: widget.compact ? 2 : 4),
            child: Text(
              'Couldn\'t read this model\'s thinking mode, so it simply '
              'follows the Off / On choice as you set it.',
              style: TextStyle(color: AppColors.textTertiary(context), fontSize: 12, height: 1.35),
            ),
          ),
        if (!localCannotThink)
          Padding(
            padding: EdgeInsets.only(top: widget.showHeading ? (widget.compact ? 4 : 8) : 0),
            child: ThinkingStrengthControl(
              compact: widget.compact,
              showHeading: widget.showHeading,
              value: widget.effort,
              modelId: effectiveModelId,
              thinkingOn: thinkingOn,
              offDisabled: mandatory,
              onTurnOff: () => widget.onEnabledChanged(false),
              onTurnOn: () => widget.onEnabledChanged(true),
              onChanged: widget.onEffortChanged,
            ),
          ),
      ],
    );
  }
}
