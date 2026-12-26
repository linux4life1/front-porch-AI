// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

/// Per-teammate model choice for a Waifu Coder sit-down.
///
/// A teammate can run on the workspace's shared backend, on a local managed
/// KoboldCpp file (the GPU lane borrows and restores it), or on any model of
/// any saved OpenAI-compatible backend. The choice persists as a single string
/// in the session's team settings so older saves keep loading: a bare value is
/// always a local file path, and remote choices carry an explicit prefix.
library;

enum WaifuMemberModelKind { shared, local, remote }

class WaifuMemberModel {
  const WaifuMemberModel.shared()
    : kind = WaifuMemberModelKind.shared,
      path = null,
      baseUrl = '',
      modelId = '';

  const WaifuMemberModel.local(this.path)
    : kind = WaifuMemberModelKind.local,
      baseUrl = '',
      modelId = '';

  const WaifuMemberModel.remote(this.baseUrl, this.modelId)
    : kind = WaifuMemberModelKind.remote,
      path = null;

  final WaifuMemberModelKind kind;

  /// Managed KoboldCpp file path when [kind] is local.
  final String? path;

  /// OpenAI-compatible base URL and model id when [kind] is remote.
  final String baseUrl;
  final String modelId;

  bool get isShared => kind == WaifuMemberModelKind.shared;

  /// The persisted form. Shared stores nothing (null), local stores the bare
  /// path exactly as older saves did, remote stores [kRemotePrefix] + payload.
  String? encode() => switch (kind) {
    WaifuMemberModelKind.shared => null,
    WaifuMemberModelKind.local => path,
    WaifuMemberModelKind.remote => '$kRemotePrefix$baseUrl|$modelId',
  };

  static WaifuMemberModel decode(String? stored) {
    final value = stored?.trim() ?? '';
    if (value.isEmpty) return const WaifuMemberModel.shared();
    if (value.startsWith(kRemotePrefix)) {
      final payload = value.substring(kRemotePrefix.length);
      final cut = payload.lastIndexOf('|');
      if (cut <= 0 || cut == payload.length - 1) {
        return const WaifuMemberModel.shared();
      }
      return WaifuMemberModel.remote(
        payload.substring(0, cut),
        payload.substring(cut + 1),
      );
    }
    return WaifuMemberModel.local(value);
  }

  @override
  bool operator ==(Object other) =>
      other is WaifuMemberModel &&
      other.kind == kind &&
      other.path == path &&
      other.baseUrl == baseUrl &&
      other.modelId == modelId;

  @override
  int get hashCode => Object.hash(kind, path, baseUrl, modelId);

  @override
  String toString() => switch (kind) {
    WaifuMemberModelKind.shared => 'shared',
    WaifuMemberModelKind.local => 'local:$path',
    WaifuMemberModelKind.remote => 'remote:$baseUrl|$modelId',
  };
}

/// Marks a stored value as a remote backend reference. A local file path can
/// never start with this, so legacy saves keep decoding as local choices.
const kRemotePrefix = 'remote-backend::';

/// OpenCode's placeholder key for hosts that need no auth, matching what the
/// shared backend mapping already sends for an empty key.
const kWaifuPlaceholderApiKey = 'x';

/// One OpenCode provider declaration derived from the team's choices.
class WaifuTeamProvider {
  const WaifuTeamProvider({
    required this.id,
    required this.name,
    required this.baseUrl,
    required this.apiKey,
    required this.models,
  });

  final String id;
  final String name;
  final String baseUrl;
  final String apiKey;

  /// Every model id the team referenced for this backend.
  final List<String> models;
}

/// The providers a sit-down's OpenCode config must declare: the shared backend
/// plus one entry per distinct remote backend any teammate chose. Ids are
/// assigned by sorted URL so the config writer and the per-turn resolver agree
/// without sharing state.
class WaifuTeamProviderPlan {
  const WaifuTeamProviderPlan({
    required this.sharedProviderId,
    required this.providers,
  });

  final String sharedProviderId;
  final List<WaifuTeamProvider> providers;

  /// Resolves one teammate's stored choice to an OpenCode provider/model pair.
  /// Shared and local choices ride the shared provider exactly as before: a
  /// local managed-Kobold file is swapped onto the lane by [WaifuModelRoute],
  /// so OpenCode keeps asking the shared backend for its slot.
  ({String providerId, String modelId}) resolve(
    WaifuMemberModel choice,
    String sharedModelId,
  ) {
    if (choice.kind != WaifuMemberModelKind.remote) {
      return (providerId: sharedProviderId, modelId: sharedModelId);
    }
    final provider = providers
        .where((p) => p.baseUrl == choice.baseUrl)
        .firstOrNull;
    if (provider == null || !provider.models.contains(choice.modelId)) {
      throw StateError(
        'Backend ${choice.baseUrl} is not configured for this sit-down — its API key may be missing. '
        'Add the key in Model Manager or choose Shared model in this teammate\'s settings.',
      );
    }
    return (providerId: provider.id, modelId: choice.modelId);
  }
}

/// Builds the provider plan for [choices] (member slot -> stored value).
/// [keyFor] resolves the API key of a saved backend URL. A backend without a
/// key is skipped here; the teammate who chose it gets the guidance error from
/// [WaifuTeamProviderPlan.resolve] at turn time, so one missing key never
/// blocks the rest of the team's sit-down.
WaifuTeamProviderPlan buildWaifuTeamProviderPlan({
  required String sharedProviderId,
  required Map<int, String> choices,
  required String Function(String url) keyFor,
  required String Function(String url) nameFor,
}) {
  final remotes = <String, Set<String>>{};
  for (final stored in choices.values) {
    final choice = WaifuMemberModel.decode(stored);
    if (choice.kind != WaifuMemberModelKind.remote) continue;
    remotes.putIfAbsent(choice.baseUrl, () => <String>{}).add(choice.modelId);
  }
  final urls = remotes.keys.toList()..sort();
  final providers = <WaifuTeamProvider>[];
  for (var i = 0; i < urls.length; i++) {
    final url = urls[i];
    final key = keyFor(url);
    if (key.trim().isEmpty) continue;
    providers.add(
      WaifuTeamProvider(
        id: 'porch_team$i',
        name: nameFor(url),
        baseUrl: url,
        apiKey: key.trim(),
        models: remotes[url]!.toList()..sort(),
      ),
    );
  }
  return WaifuTeamProviderPlan(
    sharedProviderId: sharedProviderId,
    providers: providers,
  );
}

/// A stable label for a saved backend URL: the host (and port) when it has one.
String waifuBackendLabelFor(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null || uri.host.isEmpty) return url.trim();
  final port = uri.hasPort ? ':${uri.port}' : '';
  return '${uri.host}$port';
}

/// A short roster-card label for a teammate's model choice: what backend and
/// model they actually run on, without the picker chrome.
String waifuMemberModelLabel(WaifuMemberModel choice) {
  switch (choice.kind) {
    case WaifuMemberModelKind.shared:
      return 'Shared';
    case WaifuMemberModelKind.local:
      final path = choice.path ?? '';
      return path.isEmpty ? 'Local' : path.split('/').last;
    case WaifuMemberModelKind.remote:
      final lane = waifuBackendLabelFor(choice.baseUrl);
      return choice.modelId.trim().isEmpty ? lane : '$lane · ${choice.modelId}';
  }
}
