// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// With you / Away glance. Own post-reply pass. NEVER writes spatial stance.

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/chat/realism_tools.dart';

class WithUserEval {
  final Future<String?> Function({
    required String debugLabel,
    required List<Map<String, dynamic>> tools,
    required String Function({required bool toolsMode}) buildPrompt,
  })
  fire;

  const WithUserEval({required this.fire});

  static const kWithUserTool = kWithUserToolName;
  static List<Map<String, dynamic>> get tools => kWithUserEvalTools;

  static List<Map<String, dynamic>> toolsFor({
    required bool directing,
    bool inGroup = false,
    bool quiet = false,
  }) => directing
      ? kInSceneEvalTools
      : inGroup && quiet
      ? kGroupPulseEvalTools
      : inGroup
      ? kGroupWithUserEvalTools
      : kWithUserEvalTools;

  static String rubric(String charName, String userName) =>
      'WITH USER — "with_user": true ONLY when $charName and $userName are '
      'physically in the same place right now, close enough to share a scene '
      '(same room, same car, walking together, sitting together). '
      'False when $charName is at their own home, at work, in another room, '
      'elsewhere in town, or only talking by phone / text / video. '
      'Same city is not enough. Do not move anyone — only report whether '
      'they are together.\n\n';

  /// Regular group twin of [rubric]. The user is in the shared scene, but
  /// the judge's three-message window can be all cast lines once the user
  /// has been silent for a couple of Next turns. "Not mentioned" is not
  /// evidence they left: in a group, away means out of the shared scene.
  static String groupRubric(String charName, String userName) =>
      'WITH USER — "with_user": true when $charName is still in the scene '
      'right now, in the same place as the rest of the cast and $userName. '
      '$userName is present in this scene even when they have not spoken this '
      'turn, so a cast-only exchange is not evidence they are apart. '
      'False ONLY when the scene or last known position shows $charName has '
      'left it: gone home, walked out, at work, in another room, elsewhere in '
      'town, or only talking by phone / text / video. Same city is not '
      'enough. Do not move anyone — only report whether they are still '
      'together.\n\n';

  /// Quiet pulse twin: the member is Away and the prompt only has the last
  /// few lines. "Not mentioned" must stay Away here, or a real exit ages out
  /// of the window and the pulse schedules a rejoin nobody asked for. True
  /// only when the lines actually show them back in the scene.
  static String groupPulseRubric(String charName, String userName) =>
      'WITH USER — "with_user": true ONLY when these lines show $charName has '
      'rejoined the scene right now: back in the same place as the rest of '
      'the cast and $userName, or the last known position says they are '
      'present. False when $charName is simply not mentioned, when the lines '
      'are about someone else, or when they still show $charName away (home, '
      'work, another room, phone only). Do not move anyone — only report '
      'whether these lines show them back.\n\n';

  static String sceneRubric(String charName) =>
      'IN SCENE — "with_user": true when $charName is still in the scene '
      'right now, in the same place as the rest of the cast (the room or '
      'location where the conversation is happening). Nobody in this scene '
      'is "the user" — never answer about one. False ONLY when the scene '
      'shows $charName has left it: gone home, walked out, at work, in '
      'another room, or only talking by phone / text / video. Do not move '
      'anyone — only report whether they are still in the scene.\n\n';

  static String buildPrompt({
    required String charName,
    required String userName,
    required String reply,
    required String recentExchange,
    required String stance,
    required bool toolsMode,
    bool quiet = false,
    bool directing = false,
    bool inGroup = false,
  }) {
    final stanceLine = stance.trim().isEmpty
        ? ''
        : 'Last known position of $charName (do not change this, only use it): '
              '"$stance".\n\n';
    final sceneLabel = quiet ? 'The current scene (they have not spoken this turn)' : 'The reply that just happened';
    final sceneBody = quiet ? (recentExchange.trim().isEmpty ? '(stance only)' : recentExchange) : reply;
    final recentBlock = quiet || recentExchange.trim().isEmpty ? '' : 'Recent exchange for context:\n$recentExchange\n\n';
    return 'Read the scene below and answer one yes/no about $charName.\n\n'
        '${directing
            ? sceneRubric(charName)
            : inGroup && quiet
            ? groupPulseRubric(charName, userName)
            : inGroup
            ? groupRubric(charName, userName)
            : rubric(charName, userName)}'
        '$stanceLine'
        '$sceneLabel:\n$sceneBody\n\n'
        '$recentBlock'
        '${toolsMode ? 'Report by calling the $kWithUserTool tool with "with_user". Use ONLY the tool — no plain-text reply.' : 'Respond with ONLY a flat JSON object containing "with_user" as true or false. '
                  'Do NOT use markdown code blocks — raw JSON only.\n'
                  'Example: {"with_user": true} or {"with_user": false}'}';
  }

  static bool? parseWithUser(String? raw) {
    if (raw == null) return null;
    final m = RegExp(r'"with_user"\s*:\s*"?(true|false)"?', caseSensitive: false).firstMatch(raw);
    if (m == null) return null;
    return m.group(1)!.toLowerCase() == 'true';
  }

  Future<bool?> detect({
    required String charName,
    required String userName,
    required String reply,
    String recentExchange = '',
    String stance = '',
    bool directing = false,
    bool inGroup = false,
  }) async {
    if (reply.trim().isEmpty) return null;
    try {
      return parseWithUser(
        await fire(
          debugLabel: 'with_user',
          tools: toolsFor(directing: directing, inGroup: inGroup),
          buildPrompt: ({required bool toolsMode}) => buildPrompt(
            charName: charName,
            userName: userName,
            reply: reply,
            recentExchange: recentExchange,
            stance: stance,
            toolsMode: toolsMode,
            directing: directing,
            inGroup: inGroup,
          ),
        ),
      );
    } catch (e) {
      debugPrint('[Presence] with_user check failed, glance unchanged: $e');
      return null;
    }
  }

  Future<bool?> detectQuiet({
    required String charName,
    required String userName,
    String recentExchange = '',
    String stance = '',
    bool directing = false,
    bool inGroup = false,
  }) async {
    if (recentExchange.trim().isEmpty && stance.trim().isEmpty) return null;
    try {
      return parseWithUser(
        await fire(
          debugLabel: 'with_user_quiet',
          tools: toolsFor(
            directing: directing,
            inGroup: inGroup,
            quiet: true,
          ),
          buildPrompt: ({required bool toolsMode}) => buildPrompt(
            charName: charName,
            userName: userName,
            reply: '',
            recentExchange: recentExchange,
            stance: stance,
            toolsMode: toolsMode,
            quiet: true,
            directing: directing,
            inGroup: inGroup,
          ),
        ),
      );
    } catch (e) {
      debugPrint('[Presence] away-pulse failed, glance unchanged: $e');
      return null;
    }
  }
}
