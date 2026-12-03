// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Part of" picker, climate inherit/own pair, live-chat impact note and the
// Setting-prose preview (locations slice 3, mockup p2). Mounted by
// WorldBasicsSection between the description field and the climate
// controls; every decision it edits lives on the draft.

import 'package:flutter/material.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/prompt_injection.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/world_chain.dart';
import 'package:front_porch_ai/ui/pages/worlds/worlds.dart';
import 'package:front_porch_ai/ui/theme/theme.dart';
import 'world_climate_section.dart';
import 'world_dialog_wording.dart';
import 'world_edit_draft.dart';
import 'world_weather_note.dart';

class WorldParentSection extends StatelessWidget {
  const WorldParentSection({
    super.key,
    required this.repo,
    required this.draft,
    required this.draftEditingId,
    required this.setDialogState,
    required this.wording,
  });

  final WorldRepository repo;
  final WorldDialogWording wording;
  final WorldEditDraft draft;
  final String draftEditingId;
  final StateSetter setDialogState;

  World _draftWorld() =>
      World(
          id: draftEditingId.isEmpty ? null : draftEditingId,
          name: draft.nameController.text.trim(),
          description: draft.descController.text.trim(),
          lorebook: Lorebook(entries: []),
          climateEnabled: draft.climateEnabled,
          parentWorldId: draft.parentWorldId,
          injectDescription: draft.injectDescription,
        )
        ..atmosphere = draft.atmosphere
        ..gravity = draft.gravity;

  @override
  Widget build(BuildContext context) {
    final all = repo.placeWorlds;
    final self = draftEditingId.isEmpty ? null : repo.worldById(draftEditingId);
    final candidates = parentPickCandidates(self, all, (id) => repo.worldById(id));
    final parent = draft.parentWorldId == null ? null : repo.worldById(draft.parentWorldId!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Part of',
          style: TextStyle(
            color: AppColors.textSecondary(context),
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.3,
          ),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<String?>(
          key: const Key('world-part-of-picker'),
          // ignore: deprecated_member_use
          value: draft.parentWorldId,
          isExpanded: true,
          decoration: InputDecoration(
            filled: true,
            fillColor: AppColors.surfaceContainerOf(context),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(
                color: draft.parentError != null ? StatusColors.alertFill : AppColors.borderOf(context),
              ),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            errorText: draft.parentError,
          ),
          dropdownColor: AppColors.surfaceOf(context),
          items: [
            const DropdownMenuItem<String?>(child: Text('Not inside anything (its own world)')),
            if (draft.parentWorldId != null && !candidates.any((c) => c.id == draft.parentWorldId))
              DropdownMenuItem<String?>(
                value: draft.parentWorldId,
                child: Text(
                  parent == null
                      ? 'Missing place (no longer in the library)'
                      : '${_pathLabel(parent)} — invalid here, pick a new '
                            'parent',
                  style: TextStyle(color: AppColors.textSecondary(context)),
                ),
              ),
            for (final c in candidates)
              DropdownMenuItem<String?>(
                value: c.id,
                child: Text(_pathLabel(c), style: TextStyle(color: AppColors.textPrimary(context))),
              ),
          ],
          onChanged: (v) => setDialogState(() {
            draft.parentWorldId = v;
            draft.parentError = null;
          }),
        ),
        const SizedBox(height: 6),
        Text(
          'A place inside another world shares its parent\'s lore and '
          'description. Rooms can go two levels deep '
          '(town › building › room).',
          style: TextStyle(color: AppColors.textTertiary(context), fontSize: 11, height: 1.35),
        ),
        if (parent != null) ...[
          const SizedBox(height: 12),
          _climatePair(context, parent),
          if (draft.willReparent && draftEditingId.isNotEmpty) ...[
            const SizedBox(height: 12),
            _impactNote(context, parent),
          ],
          const SizedBox(height: 12),
          _prosePreview(context),
        ],
      ],
    );
  }

  String _pathLabel(World c) {
    final p = c.parentWorldId == null ? null : repo.worldById(c.parentWorldId!);
    return p == null ? c.name : '${c.name} · inside ${p.name}';
  }

  Widget _climatePair(BuildContext context, World parent) {
    final own = draft.climateEnabled;
    final parentBiome = Biome.resolve(biomeId: parent.biomeId, biomeJson: parent.biomeJson);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'CLIMATE',
          style: TextStyle(
            color: AppColors.textSecondary(context),
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(height: 6),
        if (wording.isWeatherOff) ...[
          WorldWeatherNote(
            key: const Key('world-weather-off-note'),
            title: wording.weatherOffTitle,
            body: wording.weatherOffBody(ownsClimate: own),
          ),
          const SizedBox(height: 8),
        ],
        Row(
          children: [
            Expanded(
              child: _modeCard(
                context,
                selected: !own,
                title: 'Inherit from ${parent.name}',
                strongBody: wording.isWeatherOff,
                body: wording.isWeatherOff
                    ? wording.inheritWeatherOffBody
                    : parent.climateEnabled
                    ? '${parentBiome.displayName} · Weather, atmosphere and '
                          'gravity come from the parent.'
                    : 'Nothing above this place authors a climate yet — '
                          'weather stays off until one does.',
                onTap: () => setDialogState(() => draft.climateEnabled = false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _modeCard(
                context,
                selected: own,
                title: 'Own climate',
                body:
                    'This place authors its own weather, for itself and the '
                    'places inside it.',
                tag: wording.isWeatherOff ? wording.ownWeatherOffTag(ownsClimate: own) : null,
                onTap: () => setDialogState(() => draft.climateEnabled = true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          own
              ? "This place's climate also reaches the places inside it."
              : 'Pick Own climate for a continent on Earth or a greenhouse in '
                    'the tundra. The climate editor opens right here when it '
                    'is on.',
          style: TextStyle(color: AppColors.textTertiary(context), fontSize: 10.5, height: 1.35),
        ),
        if (own) ...[
          const SizedBox(height: 10),
          if (wording.isWeatherOff) ...[_tag(context, 'Paused'), const SizedBox(height: 8)],
          Opacity(
            opacity: wording.isWeatherOff ? 0.72 : 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                WorldClimateSection(draft: draft, setDialogState: setDialogState),
                const SizedBox(height: 16),
                PlaceTraitsEditor(
                  atmosphere: draft.atmosphere,
                  gravity: draft.gravity,
                  onAtmosphere: (v) => setDialogState(() => draft.atmosphere = v),
                  onGravity: (v) => setDialogState(() => draft.gravity = v),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _modeCard(
    BuildContext context, {
    required bool selected,
    required String title,
    required String body,
    required VoidCallback onTap,
    String? tag,
    bool strongBody = false,
  }) {
    return InkWell(
      key: Key(selected ? 'climate-mode-selected' : 'climate-mode-${title.hashCode}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerOf(context).withValues(alpha: selected ? 0.9 : 0.4),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppColors.formAccentOf(context) : AppColors.borderOf(context).withValues(alpha: 0.4),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  selected ? Icons.radio_button_checked : Icons.radio_button_off,
                  size: 16,
                  color: selected ? AppColors.formAccentOf(context) : AppColors.textTertiary(context),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      color: AppColors.textPrimary(context),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              body,
              style: TextStyle(
                color: strongBody ? AppColors.textPrimary(context) : AppColors.textSecondary(context),
                fontSize: 11,
                height: 1.35,
              ),
            ),
            if (tag != null) ...[const SizedBox(height: 6), _tag(context, tag)],
          ],
        ),
      ),
    );
  }

  Widget _tag(BuildContext context, String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(color: AppColors.surfaceContainerOf(context), borderRadius: BorderRadius.circular(10)),
    child: Text(
      text,
      style: TextStyle(color: AppColors.textPrimary(context), fontSize: 11, fontWeight: FontWeight.w600),
    ),
  );

  Widget _impactNote(BuildContext context, World parent) {
    final inheritClause = draft.climateEnabled ? '' : ', and its weather if this place inherits';
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.formAccentOf(context).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 15, color: AppColors.formAccentOf(context)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Chats set here will get ${parent.name}\'s lore$inheritClause.',
              style: TextStyle(color: AppColors.textSecondary(context), fontSize: 11, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _prosePreview(BuildContext context) {
    final chain = [_draftWorld(), ...repo.chainFor(draft.parentWorldId ?? '')];
    final text = buildWorldInjection(chain);
    final body = text.startsWith('Setting — where you are:\n')
        ? text.substring('Setting — where you are:\n'.length)
        : text;
    final count = body.length;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerOf(context).withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'SETTING PROSE PREVIEW',
                style: TextStyle(
                  color: AppColors.textSecondary(context),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
              Text(
                '$count / $kWorldInjectionMaxChars characters',
                style: TextStyle(
                  color: count > kWorldInjectionMaxChars ? StatusColors.alertFill : AppColors.textTertiary(context),
                  fontSize: 11,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            body.isEmpty ? 'Nothing injected yet — write the place first.' : body,
            style: TextStyle(
              color: AppColors.textSecondary(context),
              fontSize: 11.5,
              height: 1.45,
              fontFamily: 'monospace',
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'What the model reads when this place is the Setting. This '
            'place comes first; the parent fills what is left of the budget.',
            style: TextStyle(color: AppColors.textTertiary(context), fontSize: 10.5, height: 1.35),
          ),
        ],
      ),
    );
  }
}
