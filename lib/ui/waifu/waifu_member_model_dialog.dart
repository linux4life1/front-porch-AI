// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

/// The teammate-scoped model picker merged into [ModelSettingsDialog].
///
/// One entry point, two scopes: opened without a member it is the workspace's
/// shared model settings; opened with one it configures that teammate — role,
/// backend lane and model — plus removing them from the team. Remote lanes
/// reuse the app's existing remote model picker; local managed-Kobold files
/// keep their file list. The stored choice is a [WaifuMemberModel] encoding,
/// so legacy bare-path saves still decode as local picks.
library;

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/waifu/waifu.dart';
import 'package:front_porch_ai/ui/dialogs/model_settings/remote_model_picker.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';

/// Everything the picker needs to know about the teammate it configures.
class WaifuMemberScope {
  const WaifuMemberScope({
    required this.session,
    required this.slot,
    this.onChanged,
  });

  final WaifuSession session;
  final int slot;
  final VoidCallback? onChanged;
}

/// Sentinel backend value for the local managed-KoboldCpp lane. It can never
/// collide with a saved URL, which always carries a scheme.
const String kWaifuLocalLane = '__local_kobold__';

/// The teammate card's settings button: opens the shared Model Settings
/// dialog scoped to one teammate. Replaces the retired Member settings popup.
class WaifuMemberModelButton extends StatelessWidget {
  const WaifuMemberModelButton({
    super.key,
    required this.session,
    required this.slot,
    this.onChanged,
  });

  final WaifuSession session;
  final int slot;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Member settings',
    icon: const Icon(Icons.manage_accounts_outlined),
    onPressed: session.teamLocked
        ? null
        : () => showDialog<void>(
            context: context,
            builder: (_) => WaifuMemberModelDialog(
              scope: WaifuMemberScope(
                session: session,
                slot: slot,
                onChanged: onChanged,
              ),
            ),
          ),
  );
}

class WaifuMemberModelDialog extends StatefulWidget {
  const WaifuMemberModelDialog({super.key, required this.scope});

  final WaifuMemberScope scope;

  @override
  State<WaifuMemberModelDialog> createState() => _WaifuMemberModelDialogState();
}

class _WaifuMemberModelDialogState extends State<WaifuMemberModelDialog> {
  late WaifuMemberModel _choice = widget.scope.session.modelChoice(
    widget.scope.slot,
  );
  late StudioRole _role = widget.scope.session.role(widget.scope.slot);
  String? _modelId;
  bool _removing = false;
  int? _successor;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    if (_choice.kind == WaifuMemberModelKind.remote) _modelId = _choice.modelId;
    final peers = widget.scope.session.roster.where(
      (i) => i != widget.scope.slot,
    );
    _successor = peers.firstOrNull;
    if (context.read<LLMProvider?>()?.isLocal == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await context.read<ModelManager?>()?.refreshModels();
      });
    }
  }

  String get _name => widget.scope.session.member(widget.scope.slot).name;

  /// The active workspace host when it is an OpenAI-compatible remote (oMLX,
  /// OpenRouter, Nano-GPT, xAI...). Offered as a lane even without a stored
  /// key: the app already reaches it, and local servers need no auth.
  String? get _workspaceHostUrl {
    final service = context.read<LLMProvider?>()?.activeService;
    if (service is! OpenRouterService) return null;
    final url = service.apiUrl.trim();
    return url.isEmpty ? null : url;
  }

  List<String> get _remoteUrls {
    final storage = context.read<StorageService?>();
    final urls = <String>{
      if (storage != null) ...storage.backendSettings.remoteApiUrlsWithKeys,
    };
    final host = _workspaceHostUrl;
    if (host != null) urls.add(host);
    return urls.toList()..sort();
  }

  List<String> get _localPaths {
    final manager = context.read<ModelManager?>();
    if (manager == null) return const [];
    return manager.models.map((file) => file.path).toList()..sort();
  }

  /// The backend dropdown value for the current choice.
  String get _lane {
    switch (_choice.kind) {
      case WaifuMemberModelKind.shared:
        return '';
      case WaifuMemberModelKind.local:
        return kWaifuLocalLane;
      case WaifuMemberModelKind.remote:
        return _choice.baseUrl;
    }
  }

  Future<void> _pickRemoteModel(String url, String currentModel) async {
    final storage = context.read<StorageService?>();
    var key = storage?.backendSettings.remoteApiKeyFor(url) ?? '';
    if (key.trim().isEmpty && url == _workspaceHostUrl) {
      key = kWaifuPlaceholderApiKey;
    }
    final picked = await pickRemoteModel(
      context,
      apiUrl: url,
      apiKey: key,
      currentModel: currentModel,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _choice = WaifuMemberModel.remote(url, picked);
      _modelId = picked;
    });
  }

  void _onLaneChanged(String lane) {
    setState(() {
      if (lane.isEmpty) {
        _choice = const WaifuMemberModel.shared();
        _modelId = null;
      } else if (lane == kWaifuLocalLane) {
        final paths = _localPaths;
        _choice = WaifuMemberModel.local(paths.isNotEmpty ? paths.first : '');
        _modelId = null;
      } else {
        _choice = WaifuMemberModel.remote(lane, _modelId ?? '');
      }
    });
  }

  void _apply() {
    final session = widget.scope.session;
    if (_submitted || session.teamLocked) return;
    _submitted = true;
    if (_removing) {
      final successor = _successor;
      if (successor == null ||
          !session.removeMember(widget.scope.slot, successor)) {
        _submitted = false;
        return;
      }
    } else {
      session.configure(widget.scope.slot, _role, _choice.encode());
    }
    widget.scope.onChanged?.call();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.scope.session;
    final laneItems = <DropdownMenuItem<String>>[
      const DropdownMenuItem(
        value: '',
        child: Text('Shared model (workspace)'),
      ),
      for (final url in _remoteUrls)
        DropdownMenuItem(
          value: url,
          child: Text(_laneLabel(url), overflow: TextOverflow.ellipsis),
        ),
      if (_localPaths.isNotEmpty)
        const DropdownMenuItem(
          value: kWaifuLocalLane,
          child: Text('Managed KoboldCpp (local)'),
        ),
      if (_choice.kind == WaifuMemberModelKind.remote &&
          !_remoteUrls.contains(_choice.baseUrl))
        DropdownMenuItem(
          value: _choice.baseUrl,
          enabled: false,
          child: Text(
            'Unavailable · ${_laneLabel(_choice.baseUrl)}',
            overflow: TextOverflow.ellipsis,
          ),
        ),
      if (_choice.kind == WaifuMemberModelKind.local &&
          _localPaths.isNotEmpty &&
          !_localPaths.contains(_choice.path))
        DropdownMenuItem(
          value: kWaifuLocalLane,
          enabled: false,
          child: Text(
            'Unavailable · ${p.basename(_choice.path ?? '')}',
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ];

    return Dialog(
      backgroundColor: AppColors.surfaceOf(context),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        width: 480,
        constraints: const BoxConstraints(maxHeight: 640),
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  _removing
                      ? Icons.person_remove_outlined
                      : Icons.memory_outlined,
                  color: AppColors.textSecondary(context),
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _removing
                        ? 'Remove $_name from this team?'
                        : '$_name · Model & role',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary(context),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  icon: Icon(
                    Icons.close,
                    color: AppColors.textSecondary(context),
                  ),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_removing)
                      ..._removingBody(session)
                    else
                      ..._settingsBody(laneItems),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _canApply ? _apply : null,
                  child: Text(_removing ? 'Transfer and remove' : 'Apply'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  bool get _canApply {
    if (_submitted) return false;
    if (_removing) return _successor != null;
    // A remote pick needs a model id before it can be applied.
    if (_choice.kind == WaifuMemberModelKind.remote) {
      return _choice.modelId.trim().isNotEmpty;
    }
    if (_choice.kind == WaifuMemberModelKind.local) {
      return (_choice.path ?? '').isNotEmpty;
    }
    return true;
  }

  List<Widget> _settingsBody(List<DropdownMenuItem<String>> laneItems) {
    final role = _role;
    return [
      DropdownButtonFormField<StudioRole>(
        initialValue: role,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Team role'),
        items: [
          for (final r in StudioRole.values)
            DropdownMenuItem(value: r, child: Text(r.label)),
        ],
        onChanged: (r) => setState(() => _role = r ?? StudioRole.general),
      ),
      const SizedBox(height: 8),
      Text(
        role == StudioRole.general
            ? 'Follow the task and character card.'
            : role.guidance,
        style: TextStyle(color: AppColors.textSecondary(context), fontSize: 12),
      ),
      const SizedBox(height: 20),
      DropdownButtonFormField<String>(
        initialValue: _lane,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Backend'),
        items: laneItems,
        onChanged: (v) => v == null ? null : _onLaneChanged(v),
      ),
      const SizedBox(height: 12),
      ..._laneDetail(),
      const Divider(height: 32),
      if (_successor != null)
        TextButton.icon(
          icon: const Icon(Icons.person_remove_outlined),
          label: const Text('Remove from team…'),
          onPressed: () => setState(() => _removing = true),
        ),
    ];
  }

  List<Widget> _laneDetail() {
    switch (_choice.kind) {
      case WaifuMemberModelKind.shared:
        return [
          Text(
            'Uses whatever the workspace backend serves. Change it under Workspace → Shared model settings.',
            style: TextStyle(
              color: AppColors.textSecondary(context),
              fontSize: 12,
            ),
          ),
        ];
      case WaifuMemberModelKind.remote:
        final url = _choice.baseUrl;
        return [
          Row(
            children: [
              Expanded(
                child: Text(
                  _choice.modelId.trim().isEmpty
                      ? 'No model chosen yet.'
                      : _choice.modelId,
                  style: TextStyle(
                    color: AppColors.textPrimary(context),
                    fontSize: 13,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton.icon(
                icon: const Icon(Icons.swap_horiz),
                label: Text(
                  _choice.modelId.trim().isEmpty
                      ? 'Choose model…'
                      : 'Change model…',
                ),
                onPressed: () => _pickRemoteModel(url, _choice.modelId),
              ),
            ],
          ),
          Text(
            'This teammate\'s coding turns route to $_laneLabel(url). Banter, lessons and questions stay on the shared model.',
            style: TextStyle(
              color: AppColors.textSecondary(context),
              fontSize: 12,
            ),
          ),
        ];
      case WaifuMemberModelKind.local:
        final paths = _localPaths;
        if (paths.isEmpty) {
          return [
            Text(
              'Add a local model in Model Manager first.',
              style: TextStyle(
                color: AppColors.textSecondary(context),
                fontSize: 12,
              ),
            ),
          ];
        }
        return [
          DropdownButtonFormField<String>(
            initialValue: paths.contains(_choice.path) ? _choice.path : null,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Local model'),
            items: [
              for (final file in paths)
                DropdownMenuItem(
                  value: file,
                  child: Tooltip(
                    message: file,
                    child: Text(
                      p.basename(file),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
            ],
            onChanged: (v) {
              if (v == null) return;
              setState(() => _choice = WaifuMemberModel.local(v));
            },
          ),
          const SizedBox(height: 8),
          Text(
            'KoboldCpp loads this model when you send work and restores the shared model afterward. Large models can take a while.',
            style: TextStyle(
              color: AppColors.textSecondary(context),
              fontSize: 12,
            ),
          ),
        ];
    }
  }

  List<Widget> _removingBody(WaifuSession session) {
    final peers = session.roster.where((i) => i != widget.scope.slot);
    final count = session.tasks
        .where((t) => t.owner == widget.scope.slot)
        .length;
    return [
      Text(
        'Transfer all $count assigned cards, including completed work. Past messages and reviews keep their original authors. The library card stays available.',
        style: TextStyle(color: AppColors.textSecondary(context)),
      ),
      const SizedBox(height: 18),
      DropdownButtonFormField<int>(
        initialValue: _successor,
        isExpanded: true,
        decoration: const InputDecoration(
          labelText: 'Transfer cards and select',
        ),
        items: [
          for (final i in peers)
            DropdownMenuItem(
              value: i,
              child: Text(
                session.member(i).name,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: (i) => setState(() => _successor = i),
      ),
    ];
  }

  String _laneLabel(String url) {
    if (url.startsWith('http://localhost:8000') ||
        url.startsWith('http://127.0.0.1:8000')) {
      return 'oMLX (localhost)';
    }
    final label = waifuBackendLabelFor(url);
    return label.isEmpty ? url : label;
  }
}
