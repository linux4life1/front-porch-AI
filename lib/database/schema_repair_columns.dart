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

// dart format off

// v76 trust split: the eight additive sessions columns. Single const shared by
// the migration ladder (`if (from < 76)`) and the schema-repair mirror below.
const List<String> kTrustSplitColumnsV76 = [
  'long_term_trust_score INTEGER NOT NULL DEFAULT 0',
  'turns_since_trust_check INTEGER NOT NULL DEFAULT 0',
  'turns_since_trust_decay_check INTEGER NOT NULL DEFAULT 0',
  'turns_since_trust_change INTEGER NOT NULL DEFAULT 0',
  'trust_cap_level INTEGER NOT NULL DEFAULT 0',
  'trust_breach_level INTEGER NOT NULL DEFAULT 0',
  'turns_since_trust_breach INTEGER NOT NULL DEFAULT 999',
  'trust_cap_hostility INTEGER NOT NULL DEFAULT 0',
];

const Map<String, List<String>> kSchemaRepairColumns = {
  'characters': [
    "memory_sources TEXT NOT NULL DEFAULT '[]'", // v5
    "evolved_personality TEXT NOT NULL DEFAULT ''", // v10
    "evolved_scenario TEXT NOT NULL DEFAULT ''", // v10
    'evolution_count INTEGER NOT NULL DEFAULT 0', // v10
    'prime_avatar_index INTEGER NOT NULL DEFAULT 1', // v24
    'lore_world_names TEXT',
  ],
  'messages': [
    'metadata TEXT',
    'swipe_metadata TEXT',
  ],
  'personas': [
    "learned_facts TEXT NOT NULL DEFAULT '[]'",
    'updated_at INTEGER NOT NULL DEFAULT 0',
    'deleted_at INTEGER',
    'birthday TEXT',
  ],
  'objectives': [
    'chat_id TEXT', // v29 — the one that was actively crashing group objective loads
    'is_primary INTEGER NOT NULL DEFAULT 1', // v20
    'injection_depth INTEGER NOT NULL DEFAULT 4', // safety (was in v8 CREATE + v9 ALTER)
    'served_ambition TEXT',
    'origin TEXT', 'status TEXT', 'ended_at INTEGER', // v58
  ],
  'message_embeddings': [
    "memory_type TEXT NOT NULL DEFAULT 'message'",
    'metadata TEXT',
  ],
  'growth_rings': [
    ...kGrowthBogeyColumnsV68,
  ],
  'growth_moments': [
    ...kGrowthMomentColumnsV71,
  ],
  'growth_state': [
    'kit_seed_state INTEGER NOT NULL DEFAULT 0',
    'kit_seen TEXT',
  ],
  'groups': [
    'default_member_realism_state TEXT NOT NULL DEFAULT "{}"',
    'chaos_mode_enabled INTEGER NOT NULL DEFAULT 0',
    'chaos_nsfw_enabled INTEGER NOT NULL DEFAULT 0',
    "group_lorebook TEXT NOT NULL DEFAULT ''",
    "world_ids TEXT NOT NULL DEFAULT '[]'",
    'inherit_character_lorebooks INTEGER NOT NULL DEFAULT 1',
    'baseline_realism_state TEXT NOT NULL DEFAULT "{}"',
    'character_system_prompts TEXT NOT NULL DEFAULT "{}"',
    'folder_id TEXT',
    'stable_id TEXT',
    'updated_at INTEGER NOT NULL DEFAULT 0',
    'deleted_at INTEGER',
    'lore_world_ids TEXT',
    ...kGroupEditorColumnsV66,
  ],
  'sessions': [
    'bb_enabled INTEGER NOT NULL DEFAULT 1',
    'author_note_enabled INTEGER NOT NULL DEFAULT 1',
    'heat_level INTEGER NOT NULL DEFAULT 0',
    'summary TEXT',
    'summary_last_index INTEGER',
    'affection_score INTEGER NOT NULL DEFAULT 0', // v12
    'relationship_tier INTEGER NOT NULL DEFAULT 0', // v12
    'realism_enabled INTEGER NOT NULL DEFAULT 0', // v13
    'short_term_mood INTEGER NOT NULL DEFAULT 0', // v13
    'mood_decay_counter INTEGER NOT NULL DEFAULT 0', // v13
    "character_emotion TEXT NOT NULL DEFAULT ''", // v13
    "emotion_intensity TEXT NOT NULL DEFAULT ''", // v13
    "emotion_cause TEXT NOT NULL DEFAULT ''", // v57
    'emotion_held_turns INTEGER NOT NULL DEFAULT 0', // v57
    'inner_life TEXT', // v81
    "time_of_day TEXT NOT NULL DEFAULT 'morning'", // v13
    'day_count INTEGER NOT NULL DEFAULT 1', // v13
    'arousal_level INTEGER NOT NULL DEFAULT 0', // v15
    'long_term_score INTEGER NOT NULL DEFAULT 0', // v16
    'long_term_tier INTEGER NOT NULL DEFAULT 0', // v16
    'turns_since_long_term_check INTEGER NOT NULL DEFAULT 0', // v16
    'short_term_deltas_summary INTEGER NOT NULL DEFAULT 0', // v16
    'trust_level INTEGER NOT NULL DEFAULT 0', // v17
    "active_fixation TEXT NOT NULL DEFAULT ''", // v17
    'fixation_lifespan INTEGER NOT NULL DEFAULT 0', // v17
    "spatial_stance TEXT NOT NULL DEFAULT ''", // v17
    'trust_repair_pending INTEGER NOT NULL DEFAULT 0', // v18
    ...kTrustSplitColumnsV76, // v76 trust split (eight columns)
    "evolved_personality TEXT NOT NULL DEFAULT ''", // v19
    "evolved_scenario TEXT NOT NULL DEFAULT ''", // v19
    'evolution_count INTEGER NOT NULL DEFAULT 0', // v19
    'group_realism_state TEXT NOT NULL DEFAULT "{}"',
    'group_evolved_personalities TEXT NOT NULL DEFAULT "{}"',
    'group_evolved_scenarios TEXT NOT NULL DEFAULT "{}"',
    'needs_sim_enabled INTEGER NOT NULL DEFAULT 0',
    'needs_vector TEXT',
    'start_day_of_week INTEGER NOT NULL DEFAULT 0',
    'chaos_mode_enabled INTEGER NOT NULL DEFAULT 0',
    'chaos_pressure INTEGER NOT NULL DEFAULT 0',
    'chaos_nsfw_enabled INTEGER NOT NULL DEFAULT 0', // v56
    'generation_settings TEXT',
    'user_persona_id TEXT',
    'passage_of_time_enabled INTEGER NOT NULL DEFAULT 1',
    'passage_of_time_gate_migrated INTEGER NOT NULL DEFAULT 0',
    'nsfw_cooldown_enabled INTEGER NOT NULL DEFAULT 0',
    'cooldown_turns_remaining INTEGER NOT NULL DEFAULT 0',
    'cooldown_turns_total INTEGER NOT NULL DEFAULT 0',
    'refractory_minutes_remaining INTEGER',
    'refractory_minutes_total INTEGER',
    'refractory_opened INTEGER',
    'refractory_soft INTEGER', // v59
    'refractory_peaks TEXT', // v59
    'refractory_tail_minutes INTEGER', // v60
    'refractory_tail_total INTEGER', // v60
    'selected_look_avatar_id TEXT', // v37 gallery look
    'theme_overrides TEXT', // per-chat theme
    'context_budget_json TEXT', // v44 Context Viewer snapshot
    'objectives_enabled INTEGER NOT NULL DEFAULT 1',
    'pockets TEXT',
    'pockets_enabled INTEGER',
    'composer_draft TEXT',
    'today_objective_id TEXT',
    'with_user INTEGER',
    'story_clock TEXT',
    'story_start_date TEXT',
    'worlds_initialized INTEGER NOT NULL DEFAULT 0',
  ],
  'worlds': [
    'cover_image TEXT',
    'format_version INTEGER NOT NULL DEFAULT 1',
    'source_id TEXT',
    'linked_character_id TEXT',
    'biome_id TEXT',
    'biome_json TEXT',
    'inject_description INTEGER NOT NULL DEFAULT 1',
    'place_traits TEXT',
    'climate_enabled INTEGER NOT NULL DEFAULT 1',
    'parent_world_id TEXT', // v61 — Locations within Worlds
  ],
  'chat_worlds': [
    'is_primary INTEGER NOT NULL DEFAULT 0',
  ],
  'group_members': [
    'group_id TEXT NOT NULL',
    'name TEXT NOT NULL',
    "description TEXT NOT NULL DEFAULT ''",
    "personality TEXT NOT NULL DEFAULT ''",
    "scenario TEXT NOT NULL DEFAULT ''",
    "first_message TEXT NOT NULL DEFAULT ''",
    "mes_example TEXT NOT NULL DEFAULT ''",
    "system_prompt TEXT NOT NULL DEFAULT ''",
    "post_history_instructions TEXT NOT NULL DEFAULT ''",
    "alternate_greetings TEXT NOT NULL DEFAULT '[]'",
    "tags TEXT NOT NULL DEFAULT '[]'",
    'avatar_filename TEXT',
    'tts_voice TEXT',
    'lorebook TEXT',
    "world_names TEXT NOT NULL DEFAULT '[]'",
    'front_porch_extensions TEXT',
    'raw_extensions TEXT',
    "member_state TEXT NOT NULL DEFAULT '{}'",
    'updated_at INTEGER NOT NULL DEFAULT 0',
    'created_at INTEGER NOT NULL DEFAULT 0',
  ],
};
// dart format on

const kGrowthBogeyColumnsV68 = [
  'advance_count INTEGER NOT NULL DEFAULT 0',
  'bogey_pressure INTEGER NOT NULL DEFAULT 0',
  'bogey_cooldown INTEGER NOT NULL DEFAULT 0',
  'bogey_pending TEXT',
  'bogey_delivered INTEGER NOT NULL DEFAULT 0',
  'master_declined INTEGER NOT NULL DEFAULT 0',
];

const kGrowthMomentColumnsV71 = ["status TEXT NOT NULL DEFAULT 'pending'", 'payload TEXT', 'shown_at INTEGER'];

const kGroupEditorColumnsV66 = [
  "personality TEXT NOT NULL DEFAULT ''",
  "post_history_instructions TEXT NOT NULL DEFAULT ''",
  "mes_example TEXT NOT NULL DEFAULT ''",
  "tags TEXT NOT NULL DEFAULT '[]'",
  'story_start_date TEXT',
  'story_start_time TEXT',
  'realism_verification_enabled INTEGER NOT NULL DEFAULT 0',
  'realism_verification_strictness INTEGER NOT NULL DEFAULT 3',
  'realism_verification_max_reprocesses INTEGER NOT NULL DEFAULT 1',
  'needs_director_authority INTEGER NOT NULL DEFAULT 0',
  "character_author_notes TEXT NOT NULL DEFAULT '{}'",
];
