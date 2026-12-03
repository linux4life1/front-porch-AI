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

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';
import 'package:front_porch_ai/ui/widgets/group_member_card/group_member_card.dart';
import 'package:front_porch_ai/ui/chat_components/mood/mood_look.dart';
import 'package:front_porch_ai/ui/chat_components/mood/mood_ring.dart';
import 'package:front_porch_ai/ui/chat_components/sidebar/character_state/character_state.dart';
import 'package:front_porch_ai/utils/utils.dart';

class GroupMemberCard extends StatefulWidget {
  final CharacterCard character;
  final ChatService chatService;
  final Color avatarColor;
  final bool isNextSpeaker;
  final bool isExpanded;
  final VoidCallback onTap; // promote to expanded / set next speaker
  final File? avatarFile; // pre-resolved for performance

  final int ringCount;
  final bool canRemove;
  final VoidCallback? onRemove;
  final VoidCallback? onOpenObjectives;

  final MoodLook moodLook;
  const GroupMemberCard({
    super.key,
    required this.character,
    required this.chatService,
    required this.avatarColor,
    required this.isNextSpeaker,
    required this.isExpanded,
    required this.onTap,
    this.avatarFile,
    this.ringCount = 0,
    this.canRemove = false,
    this.onRemove,
    this.onOpenObjectives,
    this.moodLook = MoodLook.off,
  });

  @override
  State<GroupMemberCard> createState() => _GroupMemberCardState();
}

class _GroupMemberCardState extends State<GroupMemberCard> {
  File? _avatarChecked;
  bool _avatarExists = false;

  bool get _hasAvatarFile {
    final file = widget.avatarFile;
    if (!identical(file, _avatarChecked)) {
      _avatarChecked = file;
      _avatarExists = file != null && file.existsSync(); // io-ok: memoized per path
    }
    return _avatarExists;
  }

  Widget _avatarLetter() {
    return Text(
      widget.character.name.isNotEmpty ? widget.character.name[0] : '?',
      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
    );
  }

  Widget _moodRing(
    BuildContext context,
    bool isRealism,
    int affection,
    int trust,
    Map<String, int> needs,
    Widget avatar,
  ) {
    if (!widget.moodLook.portraitOn || !isRealism) return avatar;
    final chat = widget.chatService;
    final mood = chat.getMoodForGroupCharacter(widget.character);
    final need = firstNeedInTrouble(
      needs,
      enjoysLowHygiene: widget.character.frontPorchExtensions?.enjoysLowHygiene ?? false,
    );
    return MoodRing(
      spec: MoodRingSpec(
        mood: mood == null ? MoodAtmosphere.none : MoodAtmosphere.of(mood, drama: widget.moodLook.drama),
        bond: affection,
        trust: trust,
        needHue: need == null ? null : RealismColors.needHueOf(context, need),
      ),
      animate: !MediaQuery.disableAnimationsOf(context),
      child: avatar,
    );
  }

  @override
  Widget build(BuildContext context) {
    final chat = widget.chatService;
    final isRealism = chat.realismEnabled && chat.isGroupMode;

    final emotion = isRealism ? (chat.getEmotionForGroupCharacter(widget.character) ?? 'neutral') : null;
    final affection = isRealism ? chat.getAffectionForGroupCharacter(widget.character) : 0;
    final longTerm = isRealism ? chat.getLongTermForGroupCharacter(widget.character) : 0;
    final trust = isRealism ? chat.getTrustForGroupCharacter(widget.character) : 0;
    final arousal = isRealism ? chat.getArousalForGroupCharacter(widget.character) : 0;
    final fixation = isRealism ? chat.getFixationForGroupCharacter(widget.character) : null;
    final fixationLife = isRealism ? chat.getFixationLifespanForGroupCharacter(widget.character) : null;
    final needsOn = isRealism && chat.needsActive;
    final needs = needsOn
        ? visibleNeedsFor(chat.getNeedsForGroupCharacter(widget.character), widget.character)
        : const <String, int>{};
    final topNeeds = needsOn
        ? chat.getTopUrgentNeedsForGroupCharacter(widget.character, count: 2)
        : const <(String, int)>[];
    final ambitions = chat.ambitionsFor(widget.character);
    final memberObjectives = chat.getObjectivesForGroupCharacter(widget.character);

    final bondTier = RelationshipService.bondTierFor(affection);
    final bondName = RelationshipService.bondTierLabel(bondTier);
    final longTermTier = RelationshipService.bondTierFor(longTerm);
    final longTermName = RelationshipService.longTermTierLabel(longTermTier);
    final bondColor = TierColors.tierColor(context, bondTier);

    final trustTier = RelationshipService.bondTierFor(trust);
    final trustName = RelationshipService.trustTierLabel(trustTier);
    final trustColor = TierColors.tierColor(context, trustTier);

    final lustOn = isRealism && chat.afterglowRunsFor(widget.character);
    final refractory = lustOn ? chat.getRefractoryForGroupCharacter(widget.character) : null;
    final arousalTier = NsfwService.arousalTierForLevel(arousal);
    final arousalName = chat.nsfwService.arousalTierNameForLevel(arousal);
    final arousalColor = arousalTier >= 6
        ? AppColors.lustDeepOf(context)
        : arousalTier <= -1
        ? AppColors.frostAccentOf(context)
        : AppColors.lustAccentOf(context);

    CharacterRepository? repo;
    try {
      repo = Provider.of<CharacterRepository>(context, listen: false);
    } on ProviderNotFoundException {
      repo = null;
    }
    final work = workFieldsForMember(widget.character, repo?.characters ?? const []);
    final where = derivePresence(
      occupation: work.occupation,
      hours: work.hours,
      clockMinutes: chat.timeService.clockMinutes,
      weekday: chat.timeService.clock.weekday,
      workDays: work.workDays,
      heldAway: chat.awayHeldForGroupCharacter(widget.character),
      inScene: inSceneForPresence(
        stance: chat.spatialStanceForGroupCharacter(widget.character),
        withUser: chat.withUserForGroupCharacter(widget.character),
      ),
    );
    final presence = PresenceWord(
      where: where,
      padTop: false,
      onToggle: chat.isTurnBusy
          ? null
          : () => chat.setGroupMemberAway(chat.characterIdFor(widget.character), away: where == PresenceWhere.withYou),
    );
    final isDirector = chat.observerMode;
    final opacity = presence.dimCard ? 0.45 : 1.0;

    final ringColor = (emotion != null && isRealism) ? emotionRingColor(emotion) : widget.avatarColor;
    final look = GroupMemberCardLook(
      character: widget.character,
      onOpenObjectives: widget.onOpenObjectives,
      chat: chat,
      isRealism: isRealism,
      affection: affection,
      longTerm: longTerm,
      trust: trust,
      arousal: arousal,
      fixation: fixation,
      fixationLife: fixationLife,
      needs: needs,
      moodLook: widget.moodLook,
      topNeeds: topNeeds,
      ambitions: ambitions,
      memberObjectives: memberObjectives,
      bondTier: bondTier,
      bondName: bondName,
      bondColor: bondColor,
      longTermTier: longTermTier,
      longTermName: longTermName,
      trustTier: trustTier,
      trustName: trustName,
      trustColor: trustColor,
      lustOn: lustOn,
      refractory: refractory,
      arousalTier: arousalTier,
      arousalName: arousalName,
      arousalColor: arousalColor,
      isDirector: isDirector,
    );

    return Opacity(
      opacity: opacity,
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: widget.isExpanded
                ? InkColors.washOf(context, 0.035, 0.04)
                : (widget.isNextSpeaker ? widget.avatarColor.withValues(alpha: 0.10) : Colors.transparent),
            borderRadius: BorderRadius.circular(10),
            border: widget.isNextSpeaker
                ? Border.all(color: widget.avatarColor.withValues(alpha: 0.45), width: 1.2)
                : (widget.isExpanded ? Border.all(color: AppColors.borderOf(context).withValues(alpha: 0.3)) : null),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onSecondaryTapUp: (details) => showGroupMemberEditMenu(context, chat, details),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _moodRing(
                        context,
                        isRealism,
                        affection,
                        trust,
                        needs,
                        Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: ringColor, width: widget.isExpanded ? 2.5 : 2.0),
                          ),
                          child: CircleAvatar(
                            radius: widget.isExpanded ? 18 : 16,
                            backgroundColor: widget.avatarColor,
                            child: RealPortrait(
                              file: _hasAvatarFile ? widget.avatarFile : null,
                              portrait: (_, file) => ClipOval(
                                child: Image.file(
                                  file,
                                  width: widget.isExpanded ? 36 : 32,
                                  height: widget.isExpanded ? 36 : 32,
                                  cacheWidth: kPortraitAvatarDecodeWidth,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => _avatarLetter(),
                                ),
                              ),
                              noPortrait: (_) => _avatarLetter(),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.character.name,
                              style: TextStyle(fontSize: widget.isExpanded ? 14 : 13, fontWeight: FontWeight.w600),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                presence,
                                if (widget.isNextSpeaker)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: widget.avatarColor.withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'NEXT',
                                      style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                if (widget.ringCount > 0)
                                  Tooltip(
                                    message:
                                        '${widget.ringCount} growth ring'
                                        '${widget.ringCount == 1 ? '' : 's'}',
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: AppColors.porchHoneyOf(context).withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        '🌱${widget.ringCount}',
                                        style: TextStyle(fontSize: 9, color: AppColors.porchHoneyOf(context)),
                                      ),
                                    ),
                                  ),
                                if (widget.character.isLite)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: AppColors.porchAmberOf(context).withValues(alpha: 0.18),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      'GUEST',
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.porchAmberOf(context),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (widget.canRemove && widget.onRemove != null)
                        IconButton(
                          icon: const Icon(Icons.close, size: 14),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                          onPressed: widget.onRemove,
                          color: AppColors.textTertiary(context),
                          tooltip: 'Remove from group',
                        ),
                    ],
                  ),
                ),

                if (widget.isExpanded && !widget.character.isLite) ...look.expandedChildren(context),
                if (!widget.isExpanded && !widget.character.isLite) ...look.compactChildren(context),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
