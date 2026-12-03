# Tests deleted in the codebase-half refactor

Every file below is redundant: its behaviour is still asserted by the suite named in the last column. 1072 files, 129619 non-blank lines.

| File | Lines | Still asserted by |
|---|---:|---|
| `test/services/backporch/http_stoop_comments_client_test.dart` | 96 | web_ui/e2e Stoop journeys + test/live stoop pins |
| `test/services/backporch/stoop_asset_cache_test.dart` | 62 | web_ui/e2e Stoop journeys + test/live stoop pins |
| `test/services/backporch/stoop_card_completeness_test.dart` | 90 | web_ui/e2e Stoop journeys + test/live stoop pins |
| `test/services/backporch/stoop_card_stats_test.dart` | 74 | web_ui/e2e Stoop journeys + test/live stoop pins |
| `test/services/backporch/stoop_card_world_test.dart` | 79 | web_ui/e2e Stoop journeys + test/live stoop pins |
| `test/services/backporch/stoop_comment_gate_test.dart` | 824 | web_ui/e2e Stoop journeys + test/live stoop pins |
| `test/services/backporch/stoop_message_parse_test.dart` | 59 | web_ui/e2e Stoop journeys + test/live stoop pins |
| `test/services/backporch/stoop_report_gate_test.dart` | 35 | web_ui/e2e Stoop journeys + test/live stoop pins |
| `test/services/backporch/stoop_socket_auth_test.dart` | 61 | web_ui/e2e Stoop journeys + test/live stoop pins |
| `test/services/backporch/stoop_socket_keepalive_test.dart` | 62 | web_ui/e2e Stoop journeys + test/live stoop pins |
| `test/services/backporch/stoop_verification_test.dart` | 80 | web_ui/e2e Stoop journeys + test/live stoop pins |
| `test/services/chat/absence_tracker_test.dart` | 58 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/afk_clock_ownership_test.dart` | 35 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/afk_cue_speaker_test.dart` | 39 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/afk_flavor_test.dart` | 73 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/afk_skip_chip_test.dart` | 124 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/afterglow_first_turn_injection_test.dart` | 117 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/ambition_no_op_test.dart` | 59 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/ambition_service_test.dart` | 139 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/ambition_steps_test.dart` | 90 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/authored_task_import_test.dart` | 75 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/away_pulse_test.dart` | 156 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/biome_preview_test.dart` | 62 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/biome_schedule_test.dart` | 131 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/body_clock_test.dart` | 34 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/call_mode_one_shot_test.dart` | 76 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/catastrophe_clear_on_cancel_test.dart` | 146 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/chaos/chaos_spicy_persist_test.dart` | 82 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/chat_deleted_chat_db_close_test.dart` | 30 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/chat_deleted_chat_listener_test.dart` | 27 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/chat_deleted_chat_slot_test.dart` | 80 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/chat_keeper_always_saves_test.dart` | 79 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/climax_scene_context_test.dart` | 68 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/climax_swipe_metadata_pad_test.dart` | 63 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/clock_backfill_own_slot_test.dart` | 57 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/clock_backfill_slot_rules_test.dart` | 150 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/clock_chip_label_test.dart` | 55 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/clock_clamp_last_resolver_test.dart` | 58 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/clock_opening_day1_test.dart` | 108 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/clock_v14_greeting_pos2_test.dart` | 125 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/continue_after_cancelled_eval_test.dart` | 90 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/continue_glue_test.dart` | 31 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/continue_keeps_one_shots_test.dart` | 100 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/continue_space_test.dart` | 109 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/delete_message_needs_rollback_test.dart` | 123 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/delete_session_replacement_test.dart` | 81 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/depth_lore_prefix_test.dart` | 71 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/director_rewrite_omission_test.dart` | 121 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/director_rules_reachable_test.dart` | 121 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/dream_service_test.dart` | 116 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/enabled_needs_test.dart` | 71 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/enhance_copy_no_extra_chat_test.dart` | 93 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/episode_crumb_held_away_test.dart` | 73 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/eval_empty_stream_retry_test.dart` | 122 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/eval_json_string_test.dart` | 75 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/eval_orphan_think_strip_test.dart` | 52 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/eval_stream_guards_test.dart` | 23 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/eval_traffic_test.dart` | 59 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/follow_up_speaker_clock_test.dart` | 117 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/fork_journal_carry_test.dart` | 114 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/fork_pockets_carry_test.dart` | 79 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/fpchat_cast_test.dart` | 42 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/fpchat_format_test.dart` | 104 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/fpchat_inflate_cap_test.dart` | 20 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/fpchat_phase2_test.dart` | 127 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/fpchat_stamp_keys_test.dart` | 75 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/generate_reply_rescore_test.dart` | 115 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/generation_error_messages_test.dart` | 42 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/generation_error_sentence_stream_test.dart` | 91 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/group_afk_speaker_needs_stamp_test.dart` | 53 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/group_lite_test.dart` | 52 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/group_needs_empty_until_seed_test.dart` | 121 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/group_new_chat_needs_test.dart` | 104 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/group_null_avatar_needs_test.dart` | 86 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/group_objectives_migrate_export_test.dart` | 111 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/group_speaker_lore_inherit_test.dart` | 110 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/group_speaker_prompt_test.dart` | 64 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/group_speaker_resolution_test.dart` | 93 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/group_system_prompt_entry_test.dart` | 96 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/group_turn_chip_sender_needs_test.dart` | 32 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/growth_cache_scene_guest_test.dart` | 110 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/growth_distill_reject_test.dart` | 55 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/growth_refresh_race_test.dart` | 63 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/hygiene_catastrophe_persist_test.dart` | 41 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/hygiene_no_catastrophe_test.dart` | 67 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/impersonate_prefix_test.dart` | 93 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/impersonate_thinking_timer_test.dart` | 116 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/join_full_convert_test.dart` | 91 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/journal_fork_and_pickup_test.dart` | 95 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/journal_invalidation_shutdown_test.dart` | 73 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/journal_invalidation_test.dart` | 89 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/journal_off_no_recap_test.dart` | 39 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/journal_pass_epoch_test.dart` | 91 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/journal_pass_lock_test.dart` | 101 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/journal_pass_receipts_test.dart` | 18 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/journal_recap_first_test.dart` | 80 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/journal_review_session_switch_test.dart` | 90 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/keyword_lore_system_head_test.dart` | 38 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/kobold_swap_messages_test.dart` | 32 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/lite_skip_chip_test.dart` | 104 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/llm_provider_listener_guard_test.dart` | 84 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/load_session_objectives_test.dart` | 112 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/long_term_cadence_test.dart` | 40 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/lookup_force_test.dart` | 85 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/lorebook_speaker_inherit_test.dart` | 89 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/member_memory_sources_test.dart` | 79 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/member_origin_resolver_test.dart` | 119 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/milestone_burst_test.dart` | 71 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/mood_atmosphere_test.dart` | 115 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/needs_bands_v2_test.dart` | 106 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/needs_follow_card_edit_test.dart` | 104 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/needs_off_no_reprocess_test.dart` | 50 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/needs_quiet_zero_test.dart` | 102 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/needs_reason_quoted_test.dart` | 62 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/needs_tool_schema_lean_test.dart` | 61 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/needs_verifier_hunger_delta_test.dart` | 101 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/needs_wear_taken_once_test.dart` | 88 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/needs_wear_test.dart` | 104 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/neutral_character_pronouns_test.dart` | 90 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/old_card_needs_ignored_test.dart` | 26 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/one_shot_clock_required_test.dart` | 62 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/one_shot_eval_lane_locality_test.dart` | 95 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/one_shot_loopback_test.dart` | 78 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/per_turn_needs_prompt_off_guard_test.dart` | 36 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/place_mint_flow_test.dart` | 113 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/plain_card_globals_test.dart` | 101 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/plan_injection_held_away_test.dart` | 30 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/plan_injection_resolved_fields_test.dart` | 64 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/plan_injection_test.dart` | 53 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/pocket_eraser_intro_test.dart` | 114 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/pocket_journal_cards_test.dart` | 134 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/pocket_receipt_chip_test.dart` | 126 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/pockets_cache_test.dart` | 55 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/pockets_empty_persist_test.dart` | 17 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/pockets_empty_wear_test.dart` | 56 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/pockets_invert_test.dart` | 71 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/pockets_offer_accepted_test.dart` | 97 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/porch_life_off_greeting_fork_test.dart` | 92 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/pot_off_regen_no_before_test.dart` | 92 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/pre_eval_mouth_speech_test.dart` | 126 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/prefer_text_evals_test.dart` | 69 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/preference_phrases_test.dart` | 76 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/preferences_scoring_test.dart` | 136 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/presence_with_user_test.dart` | 56 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/present_body_wear_test.dart` | 21 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/promise_injection_cadence_test.dart` | 60 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/promise_manual_resolve_test.dart` | 84 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/promise_plant_dedup_test.dart` | 77 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/promise_story_day_test.dart` | 40 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/prompt_plan_section_texts_test.dart` | 39 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/recap_clear_on_rewrite_test.dart` | 126 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/recap_save_survives_reopen_test.dart` | 101 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/recap_survives_reload_test.dart` | 71 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/recap_tail_open_test.dart` | 31 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/recent_exchange_last_user_test.dart` | 22 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/recent_exchange_photo_marker_test.dart` | 68 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/regen_critique_injection_test.dart` | 66 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/regen_critique_turn_test.dart` | 103 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/regen_failed_generation_restore_test.dart` | 104 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/regen_realism_off_no_chips_test.dart` | 92 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/regen_thought_duration_test.dart` | 129 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/relationship_milestones_test.dart` | 88 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/relationship_soft_filter_test.dart` | 25 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/reprocess_feelings_guard_test.dart` | 91 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/reprocess_needs_target_test.dart` | 60 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/riverpod_providers_test.dart` | 56 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/salience_kick_from_pending_test.dart` | 28 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/salience_kick_gate_test.dart` | 71 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/scenario_fade_test.dart` | 51 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/scene_guest_prompt_test.dart` | 70 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/scene_guest_toggle_test.dart` | 53 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/scene_place_mint_test.dart` | 116 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/scene_suggestions_toggle_test.dart` | 45 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/scene/scene_backdrop_test.dart` | 70 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/scene/scene_backdrop_transition_test.dart` | 106 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/search_injection_test.dart` | 116 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/season_leap_test.dart` | 27 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/secondary_objectives_cap_test.dart` | 57 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/session_open_window_order_test.dart` | 128 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/session_open_window_test.dart` | 16 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/session_switch_overlay_first_test.dart` | 114 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/set_aside_morning_anchor_test.dart` | 47 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/start_fresh_chat_test.dart` | 111 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/stop_by_client_abort_closes_think_test.dart` | 126 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/stop_sequences_test.dart` | 71 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/story_clock_claims_appointment_test.dart` | 56 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/story_clock_claims_copula_test.dart` | 19 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/story_clock_claims_midnight_test.dart` | 43 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/story_clock_claims_test.dart` | 63 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/story_clock_claims_think_test.dart` | 44 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/story_day_persist_window_test.dart` | 31 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/structured_eval_reasoning_salvage_test.dart` | 59 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/today_line_tag_test.dart` | 65 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/token_alternatives_test.dart` | 109 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/token_count_memo_test.dart` | 36 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/tool_registry_test.dart` | 110 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/tool_skip_pause_test.dart` | 104 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/tools_copy_test.dart` | 33 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/trust_repair_regen_latch_test.dart` | 93 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/turn_speaker_resolver_test.dart` | 88 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/variant_display_text_test.dart` | 38 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/variant_kind_test.dart` | 37 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/variant_snippet_test.dart` | 57 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/wardrobe_condition_test.dart` | 97 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/wardrobe_turn_one_test.dart` | 98 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/weather_biomes_test.dart` | 35 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/weather_season_count_test.dart` | 64 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/weather_season_labels_test.dart` | 59 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/weather_season_starts_test.dart` | 75 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/weather_skins_test.dart` | 111 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/web_search_doorbell_test.dart` | 106 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/web_search_security_test.dart` | 86 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/web_search_suffix_order_test.dart` | 27 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/web_search_wiring_test.dart` | 25 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/wiki_character_default_test.dart` | 67 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/wiki_lookup_window_test.dart` | 79 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/with_user_eval_test.dart` | 62 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/with_user_pre_turn_test.dart` | 128 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/work_days_injection_test.dart` | 90 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/world_climate_injection_test.dart` | 51 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/chat/world_injection_test.dart` | 104 | retained chat contract tests (clock, needs, pockets, growth) + integration_test chat journeys |
| `test/services/image/catalog_family_test.dart` | 144 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/city96_test_loader.dart` | 21 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/city96_test_probe.dart` | 92 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/city96_windows_real_test.dart` | 154 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/city96_windows_test.dart` | 551 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/civitai_base_filter_test.dart` | 146 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/civitai_bases_parity_test.dart` | 39 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/civitai_bases_test.dart` | 30 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/civitai_client_test.dart` | 66 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/civitai_credentials_errors_test.dart` | 40 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/civitai_credentials_test.dart` | 37 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/civitai_download_routes_test.dart` | 486 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/civitai_download_safety_test.dart` | 368 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/civitai_download_transfer_test.dart` | 212 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/civitai_draw_things_test.dart` | 58 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/civitai_folder_rules_test.dart` | 350 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/civitai_key_routes_test.dart` | 234 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/civitai_live_test.dart` | 53 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/civitai_lora_tag_test.dart` | 121 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/civitai_model_detail_test.dart` | 34 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/civitai_phone_images_test.dart` | 142 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/civitai_placement_test.dart` | 87 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/civitai_plan_test.dart` | 421 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/civitai_red_key_test.dart` | 44 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/civitai_relay_test.dart` | 190 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/civitai_route_support.dart` | 64 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/civitai_search_pages_test.dart` | 252 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/civitai_search_paging_route_test.dart` | 140 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/civitai_search_route_test.dart` | 95 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/civitai_sweep_test.dart` | 164 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/civitai_test_server.dart` | 138 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/civitai_type_folders_route_test.dart` | 132 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_cancel_test.dart` | 304 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_catalog_test.dart` | 66 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_chained_edit_prompt_test.dart` | 112 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_city96_desktop_locator_test.dart` | 67 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_city96_existing_support_test.dart` | 63 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_city96_gate_test.dart` | 477 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_city96_harden_test.dart` | 577 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_city96_loader_dirs_test.dart` | 72 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_city96_normalized_support_test.dart` | 35 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_city96_patch_test.dart` | 36 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_city96_portable_locator_test.dart` | 31 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_create_presets_test.dart` | 291 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_edit_post_test.dart` | 158 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_edit_preset_schema_test.dart` | 83 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_edit_workflow_test.dart` | 271 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_error_wording_test.dart` | 105 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_image_compare_output_test.dart` | 97 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_model_roots_stale_port_test.dart` | 68 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_node_list_retry_test.dart` | 147 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_one_path_test.dart` | 129 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_posted_graph_test.dart` | 327 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_reroute_convert_test.dart` | 102 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_saved_gguf_edit_test.dart` | 55 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_shift_default_test.dart` | 262 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_shift_posted_test.dart` | 158 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_subgraph_widget_values_test.dart` | 259 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_template_prompt_order_test.dart` | 89 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_text_generate_widgets_test.dart` | 137 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_type_folders_test.dart` | 183 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_url_probe_test.dart` | 244 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_watch_test.dart` | 184 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_workflow_adapt_test.dart` | 69 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/comfy_workflow_convert_test.dart` | 139 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/dt_lora_catalog_write_test.dart` | 132 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/edit_profile_test.dart` | 69 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/expression_pack_flight_test.dart` | 210 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/fake_win32.dart` | 167 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/gguf_loader_suite_test.dart` | 277 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/gguf_review_regression_test.dart` | 210 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/gguf_uploaded_prompt_test.dart` | 89 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/gguf_workflow_compat_test.dart` | 66 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/image_job_pins_test.dart` | 288 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/image_source_test.dart` | 62 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/image_studio_remote_test.dart` | 155 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/image_submit_error_test.dart` | 46 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/image_surface_test.dart` | 183 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/local_model_roots_test.dart` | 205 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/lora_base_filter_test.dart` | 38 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/lora_slots_test.dart` | 43 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/model_family_test.dart` | 115 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/qwen_edit_full_denoise_test.dart` | 105 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/qwen_latent_edit_graph_menu_test.dart` | 159 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/remote_checkpoint_guard_test.dart` | 115 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/remote_studio_panel_test.dart` | 185 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/studio_desk_picks_test.dart` | 100 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/studio_desk_readiness_test.dart` | 340 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/studio_graph_menu_listings_test.dart` | 39 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/studio_graph_menu_load_test.dart` | 93 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/studio_graph_menu_test.dart` | 100 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/studio_graph_model_filter_test.dart` | 78 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/studio_installed_choice_test.dart` | 171 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/studio_model_roots_test.dart` | 86 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/studio_ready_service_test.dart` | 428 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/studio_ready_words_test.dart` | 255 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/studio_recent_store_test.dart` | 191 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/studio_workflow_resolve_test.dart` | 474 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/support_autofill_test.dart` | 64 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/image/support_fit_test.dart` | 109 | web_ui/e2e/sweep.spec.ts renders the Image Studio route; retained test/services/image_prompt covers prompts |
| `test/services/kobold/chat_restart_keeps_vision_test.dart` | 73 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/engine_check_race_test.dart` | 46 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kcpps_codec_test.dart` | 141 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kcpps_draft_settings_test.dart` | 63 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kcpps_editor_keys_test.dart` | 102 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kcpps_launch_map_test.dart` | 115 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kcpps_library_test.dart` | 98 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kcpps_mmq_word_test.dart` | 48 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kcpps_model_path_test.dart` | 167 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kcpps_old_names_test.dart` | 588 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kcpps_reader_agrees_with_launch_test.dart` | 38 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kcpps_reader_never_throws_test.dart` | 95 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kcpps_risky_hordeconfig_test.dart` | 74 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kcpps_risky_preset_test.dart` | 163 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kcpps_two_knob_batch_test.dart` | 171 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_admin_unload_off_test.dart` | 112 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_app_config_test.dart` | 95 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_auto_keeper_test.dart` | 191 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_auto_launch_test.dart` | 101 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_auto_tuning_test.dart` | 169 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_awaited_hardware_test.dart` | 80 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_backend_choice_test.dart` | 179 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_batch_migration_test.dart` | 26 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_card_split_test.dart` | 170 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_chat_template_test.dart` | 178 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_choose_preset_test.dart` | 64 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_context_ceiling_test.dart` | 34 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_first_reply_rule_test.dart` | 52 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_flash_attention_rule_test.dart` | 119 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_flash_cache_pair_test.dart` | 107 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_generated_preset_test.dart` | 39 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_idle_unload_test.dart` | 560 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_keep_recent_rule_test.dart` | 92 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_keeper_idle_test.dart` | 54 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_keeper_plan_test.dart` | 117 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_kept_engine_tool_test_test.dart` | 114 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_launch_failure_test.dart` | 94 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_launch_resolver_test.dart` | 169 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_listen_address_test.dart` | 90 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_measured_preset_test.dart` | 127 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_min_version_test.dart` | 27 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_mmq_learning_test.dart` | 63 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_mmq_trial_test.dart` | 136 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_model_in_use_test.dart` | 104 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_notify_after_dispose_test.dart` | 49 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_old_names_swaps_test.dart` | 93 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_own_context_comes_back_test.dart` | 126 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_own_context_upgrade_test.dart` | 124 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_preset_link_repair_test.dart` | 93 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_preset_links_at_start_test.dart` | 38 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_reload_check_test.dart` | 233 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_reload_keeps_engine_test.dart` | 217 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_reload_puts_choice_back_test.dart` | 162 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_request_queue_test.dart` | 90 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_requests_wait_test.dart` | 138 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_resident_generation_test.dart` | 56 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_risky_preset_swaps_test.dart` | 83 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_slot_api_test.dart` | 86 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_slot_keeper_engine_test.dart` | 288 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_slot_keeper_forget_test.dart` | 115 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_slot_keeper_slow_save_test.dart` | 51 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_slot_keeper_test.dart` | 338 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_speed_lines_test.dart` | 76 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_speed_plan_test.dart` | 165 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_speed_test_hold_test.dart` | 227 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_speed_test_run_test.dart` | 235 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_stage_context_test.dart` | 59 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_stage_header_cache_test.dart` | 68 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_start_batch_test.dart` | 117 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_start_recovers_test.dart` | 166 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_start_slot_test.dart` | 59 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_status_facts_backend_test.dart` | 189 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_status_facts_manual_layers_test.dart` | 101 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_stop_reason_status_test.dart` | 86 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_stop_reason_sticks_test.dart` | 94 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_stop_while_starting_test.dart` | 126 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_swap_late_answer_test.dart` | 32 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_swap_wait_test.dart` | 64 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_thinking_key_test.dart` | 79 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_threads_rule_test.dart` | 63 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_tool_crash_routing_test.dart` | 68 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_update_gate_startup_test.dart` | 45 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_update_gate_test.dart` | 79 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/kobold_wire_test.dart` | 114 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/lane_chat_host_test.dart` | 55 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/loopback_kobold.dart` | 144 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/old_engine_refused_test.dart` | 55 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/phone_stop_cancels_preparing_start_test.dart` | 103 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/prompt_context_test.dart` | 34 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/refused_start_connection_hint_test.dart` | 159 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/rocm_engine_version_test.dart` | 121 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/rocm_first_reply_only_test.dart` | 119 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/rocm_flash_attention_fallback_test.dart` | 77 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/speed_test_rig.dart` | 164 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/stale_engine_version_test.dart` | 91 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/swap_restart_test.dart` | 174 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/kobold/trial_purpose_test.dart` | 29 | integration_test/app_smoke_test.dart boots the real engine; test/live suites pin the live paths |
| `test/services/web/auth_service_test.dart` | 310 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/auth_setup_csrf_test.dart` | 101 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/backend_preview_step_up_test.dart` | 213 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/backup_routes_step_up_test.dart` | 137 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/card_look_wire_test.dart` | 61 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/cast_queue_route_test.dart` | 126 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/character_authoring_facade_test.dart` | 128 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/character_authoring_test.dart` | 136 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/character_avatar_routes_test.dart` | 131 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/character_create_test.dart` | 243 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/character_facade_avatar_memo_test.dart` | 80 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/character_facade_byaf_import_test.dart` | 276 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/character_facade_test.dart` | 72 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/character_library_bulk_move_test.dart` | 93 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/character_stats_facade_test.dart` | 54 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/character_voice_override_test.dart` | 71 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/chargen_creator_realism_test.dart` | 61 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/chargen_facade_test.dart` | 57 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/chargen_greeting_recipe_restart_test.dart` | 223 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/chargen_greeting_routes_test.dart` | 1006 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/chargen_outfit_routes_test.dart` | 140 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/chargen_portrait_seed_test.dart` | 58 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/chat_facade_needs_enabled_test.dart` | 58 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/chat_fork_test.dart` | 71 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/chat_insert_image_test.dart` | 133 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/chat_package_facade_test.dart` | 244 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/chat_regenerate_main_character_test.dart` | 205 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/chat_send_image_test.dart` | 22 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/chat_session_facade_test.dart` | 67 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/chat_tools_facade_test.dart` | 252 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/chat_tools_summary_journal_gate_test.dart` | 149 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/city96_no_ask_test.dart` | 225 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/client_ip_proxy_xff_test.dart` | 48 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/client_ip_real_ip_test.dart` | 72 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/client_ip_test.dart` | 56 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/clock_only_reply_phone_chips_test.dart` | 142 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/cors_origin_test.dart` | 56 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/desk_graphs.dart` | 71 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/engine_recheck_phone_test.dart` | 75 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/expression_intensity_routes_test.dart` | 47 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/expression_pack_routes_test.dart` | 419 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/expression_prompt_rules_routes_journey_test.dart` | 184 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/expression_workspace_routes_journey_test.dart` | 86 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/folders_preview_test.dart` | 102 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/gen_preset_routes_test.dart` | 178 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/group_cast_relay_test.dart` | 55 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/group_dynamics_snapshot_test.dart` | 109 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/group_settings_test.dart` | 1163 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/growth_action_parity_test.dart` | 34 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/gzip_middleware_test.dart` | 62 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/gzip_ndjson_test.dart` | 25 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/host_turn_route_test.dart` | 67 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/image_config_port_test.dart` | 48 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/image_config_step_up_test.dart` | 39 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/image_desk_catalog_test.dart` | 272 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/image_desk_edit_test.dart` | 109 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/image_desk_graph_test.dart` | 198 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/image_desk_harness.dart` | 212 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/image_desk_routes_test.dart` | 159 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/image_desk_write_prompt_test.dart` | 120 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/image_facade_city96_test.dart` | 89 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/image_facade_generation_guard_test.dart` | 85 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/image_facade_test.dart` | 153 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/image_installed_choice_cache_test.dart` | 64 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/image_loader_support_routes_test.dart` | 52 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/image_ready_comfy_find_test.dart` | 74 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/image_ready_comfy_shared_test.dart` | 56 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/image_studio_remote_facade_test.dart` | 58 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/image_thumbnails_test.dart` | 86 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/impersonate_hub_test.dart` | 52 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/intel_mac_phone_status_test.dart` | 81 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/intel_mac_settings_save_test.dart` | 138 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/inventory_bridge_test.dart` | 126 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/journal_web_surface_test.dart` | 109 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/kit_bridge_test.dart` | 135 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/local_context_lock_test.dart` | 97 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/local_model_facade_test.dart` | 162 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/local_model_manual_layers_test.dart` | 77 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/local_model_measured_test.dart` | 90 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/local_model_outside_preset_test.dart` | 67 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/local_model_short_model_test.dart` | 91 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/local_model_swa_test.dart` | 99 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/local_model_unreadable_test.dart` | 82 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/local_models_rescan_test.dart` | 30 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/lorebook_hand_edit_test.dart` | 47 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/lorebook_json_test.dart` | 88 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/member_switches_facade_test.dart` | 246 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/needs_bars_feed_gate_test.dart` | 178 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/needs_bars_group_gate_test.dart` | 588 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/needs_silent_card_phone_edit_test.dart` | 110 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/needs_silent_card_web_test.dart` | 35 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/no_web_folder_grant_test.dart` | 47 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/objective_check_relay_test.dart` | 171 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/objectives_off_facade_test.dart` | 44 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/old_names_preset_phone_test.dart` | 107 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/own_context_comes_back_phone_test.dart` | 83 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/pack_import_discard_test.dart` | 73 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/password_hasher_cost_test.dart` | 21 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/password_hasher_test.dart` | 29 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/persona_convert_routes_test.dart` | 63 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/persona_crud_test.dart` | 58 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/persona_files_test.dart` | 145 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/phone_lora_facts_test.dart` | 18 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/phone_names_the_running_model_test.dart` | 110 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/placeholder_portrait_relay_test.dart` | 133 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/pockets_director_phone_chips_test.dart` | 123 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/porch_routes_test.dart` | 127 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/rate_limiter_bounded_test.dart` | 72 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/rate_limiter_empty_ip_test.dart` | 30 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/rate_limiter_test.dart` | 59 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/refused_start_phone_test.dart` | 123 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/reload_refusal_phone_test.dart` | 103 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/reply_context_route_test.dart` | 55 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/reprocess_feelings_route_test.dart` | 82 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/reprocess_needs_route_test.dart` | 51 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/restart_checks_first_test.dart` | 84 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/risky_preset_pick_test.dart` | 81 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/routes/user_audio_routes_test.dart` | 141 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/saved_prompt_routes_test.dart` | 102 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/security_headers_test.dart` | 65 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/session_store_test.dart` | 54 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/set_chat_preset_reload_test.dart` | 74 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/settings_appearance_wire_test.dart` | 121 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/settings_appearance_write_test.dart` | 116 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/settings_bubble_opacity_test.dart` | 95 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/settings_context_floor_test.dart` | 70 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/settings_context_lock_test.dart` | 136 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/settings_display_output_test.dart` | 41 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/settings_idle_unload_test.dart` | 84 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/settings_keep_recent_test.dart` | 91 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/settings_relay_appearance_test.dart` | 49 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/settings_sampling_test.dart` | 78 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/settings_snapshot_appearance_test.dart` | 49 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/settings_step_up_test.dart` | 167 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/settings_worker_kobold_path_test.dart` | 55 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/settings_worker_step_up_test.dart` | 129 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/setup_gate_test.dart` | 36 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/slash_commands_route_test.dart` | 77 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/speed_test_relay_test.dart` | 165 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/starter_worlds_routes_test.dart` | 86 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/static_routes_scene_audio_test.dart` | 92 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/step_up_extra_gates_test.dart` | 38 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/stoop_asset_token_session_test.dart` | 98 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/stoop_card_query_test.dart` | 62 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/stoop_import_kind_test.dart` | 69 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/stoop_routes_test.dart` | 241 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/stoop_socket_relay_auth_test.dart` | 109 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/stop_reason_phone_test.dart` | 114 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/story_facade_progress_test.dart` | 121 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/story_facade_test.dart` | 77 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/story_reading_position_test.dart` | 54 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/story_start_bridge_test.dart` | 57 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/story_world_facade_test.dart` | 257 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/stream_hub_coalescing_test.dart` | 90 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/stream_hub_test.dart` | 110 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/support/chargen_relay.dart` | 164 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/tailscale_login_step_up_test.dart` | 82 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/thumbnail_gate_test.dart` | 70 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/token_alts_route_test.dart` | 107 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/totp_service_test.dart` | 38 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/tunnels_test.dart` | 67 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/voice_enable_test.dart` | 180 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/voice_facade_test.dart` | 47 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/web_server_abandoned_start_test.dart` | 96 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/web_server_rebind_test.dart` | 139 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/web_server_start_failure_test.dart` | 117 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/web_server_story_pipeline_test.dart` | 111 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/world_blank_name_test.dart` | 115 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/world_export_filename_test.dart` | 84 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/world_facade_climate_test.dart` | 197 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/world_facade_test.dart` | 287 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/world_from_wiki_book_fields_test.dart` | 25 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/web/world_from_wiki_tools_gate_test.dart` | 241 | web_ui/e2e/journeys.spec.ts drives the real relay end to end |
| `test/services/world_from_wiki/world_craft_mechanics_test.dart` | 141 | web_ui/e2e/sweep.spec.ts renders the wizard; retained test/services/chat covers the mint |
| `test/services/world_from_wiki/world_from_character_source_test.dart` | 419 | web_ui/e2e/sweep.spec.ts renders the wizard; retained test/services/chat covers the mint |
| `test/services/world_from_wiki/world_from_wiki_budget_test.dart` | 184 | web_ui/e2e/sweep.spec.ts renders the wizard; retained test/services/chat covers the mint |
| `test/services/world_from_wiki/world_from_wiki_depth_test.dart` | 120 | web_ui/e2e/sweep.spec.ts renders the wizard; retained test/services/chat covers the mint |
| `test/services/world_from_wiki/world_from_wiki_hold_test.dart` | 123 | web_ui/e2e/sweep.spec.ts renders the wizard; retained test/services/chat covers the mint |
| `test/services/world_from_wiki/world_from_wiki_test.dart` | 1964 | web_ui/e2e/sweep.spec.ts renders the wizard; retained test/services/chat covers the mint |
| `test/services/world_from_wiki/world_review_loop_test.dart` | 227 | web_ui/e2e/sweep.spec.ts renders the wizard; retained test/services/chat covers the mint |
| `test/ui/ambition_step_display_test.dart` | 199 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/avatar_creation/avatar_creation_controller_test.dart` | 533 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/avatar_creation/avatar_pack_plan_test.dart` | 168 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/avatar_creation/avatar_prompt_rules_test.dart` | 93 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/avatar_creation/avatar_studio_line_test.dart` | 95 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/avatar_gallery_io_test.dart` | 44 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/avatar_gallery_replace_portrait_test.dart` | 185 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/border_painters_hit_test_test.dart` | 58 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/character_creator/creator_checks_before_stopping_test.dart` | 110 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/character_creator/creator_context_box_follows_preset_test.dart` | 55 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/character_creator/creator_finish_lands_home_test.dart` | 167 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/character_creator/creator_greetings_step_test.dart` | 810 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/character_creator/creator_hint_field_debounce_test.dart` | 75 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/character_creator/creator_interview_card_test.dart` | 561 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/character_creator/creator_lore_and_concept_test.dart` | 150 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/character_creator/creator_mode_persist_test.dart` | 44 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/character_creator/creator_modes_test.dart` | 746 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/character_creator/creator_nav_lock_test.dart` | 107 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/character_creator/creator_persona_seed_test.dart` | 59 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/character_creator/creator_save_order_test.dart` | 58 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/character_creator/creator_shows_loaded_model_test.dart` | 88 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/character_creator/creator_templates_test.dart` | 451 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/character_creator/creator_typing_store_writes_test.dart` | 323 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/character_creator/guided_helper_headroom_test.dart` | 66 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/character_creator/realism_step_porch_life_ungated_test.dart` | 271 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/character_creator/setup_backend_picker_custom_test.dart` | 129 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/character_creator/setup_backend_picker_test.dart` | 77 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/character_creator/setup_step_model_pick_is_its_own_test.dart` | 93 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/character_creator/setup_step_preset_kept_for_its_model_test.dart` | 133 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/character_creator/world_from_wiki_book_test.dart` | 104 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/character_creator/world_from_wiki_gate_test.dart` | 205 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/character_creator/world_from_wiki_places_review_test.dart` | 73 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/character_creator/world_from_wiki_review_test.dart` | 127 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/character_creator/world_from_wiki_review_world_test.dart` | 280 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/character_creator/world_from_wiki_write_test.dart` | 110 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/ambient/ambient_stage_effects_test.dart` | 258 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/ambient/ambient_stage_test.dart` | 241 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/ambient/scene_backdrop_layer_test.dart` | 125 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/ambient/scene_sound_host_test.dart` | 112 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/boons_bogies_receipt_jump_test.dart` | 162 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/bubble_host_test.dart` | 168 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/cast_roster_chip_test.dart` | 81 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/chat_composer_hint_reason_test.dart` | 20 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/chat_composer_hint_test.dart` | 20 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/chat_open_late_growth_test.dart` | 109 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/chat_scroll_up_hold_test.dart` | 118 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/clock_only_reply_no_realism_chips_test.dart` | 40 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/composer_draft_keeper_test.dart` | 123 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/director_turn_buttons_test.dart` | 172 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/edit_own_message_no_thinking_test.dart` | 59 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/expandable_sidebar_text_test.dart` | 41 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/feelings_unscored_chip_test.dart` | 44 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/generation_status_held_test.dart` | 65 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/group_away_on_cast_chip_test.dart` | 291 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/group_member_switches_sidebar_test.dart` | 214 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/group_objectives_panel_test.dart` | 48 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/group_sidebar_matches_one_to_one_test.dart` | 454 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/group_think_timer_test.dart` | 54 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/impersonate_status_test.dart` | 82 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/journal_ui_test.dart` | 366 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/live_thought_body_test.dart` | 46 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/memory_panel_overflow_test.dart` | 116 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/mention_autocomplete_test.dart` | 63 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/message_bubble_chip_reachability_test.dart` | 179 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/message_bubble_reprocess_gate_test.dart` | 106 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/message_confirms_warm_test.dart` | 123 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/message_jump_test.dart` | 104 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/message_jump_top_test.dart` | 52 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/message_key_scope_test.dart` | 63 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/message_numbers_layout_test.dart` | 98 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/mood_on_character_test.dart` | 185 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/needs_bars_follow_gate_test.dart` | 75 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/needs_bars_without_realism_test.dart` | 66 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/objective_check_skip_button_test.dart` | 36 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/open_section_apply_test.dart` | 271 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/passage_of_time_settings_toggle_test.dart` | 74 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/pockets_gate_line_test.dart` | 163 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/pockets_row_test.dart` | 58 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/reading_size_test.dart` | 243 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/recap_last_read_line_test.dart` | 47 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/regen_critique_field_test.dart` | 162 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/regen_dialog_press_again_test.dart` | 70 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/regen_dialog_shortcut_test.dart` | 105 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/regen_lookup_dialog_test.dart` | 97 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/reply_inspect_prompt_test.dart` | 89 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/same_name_persona_avatar_test.dart` | 170 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/selectable_banner_test.dart` | 71 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/selectable_bubble_body_test.dart` | 102 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/settings_menu_item_theme_test.dart` | 47 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/sidebar_lock_test.dart` | 123 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/sidebar_multires_layout_test.dart` | 369 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/sidebar_reorder_test.dart` | 239 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/sidebar_width_env_test.dart` | 19 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/standalone_clock_strip_test.dart` | 59 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/stopped_reply_notice_test.dart` | 228 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/suggested_action_fills_composer_test.dart` | 122 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/thought_toggle_chat_live_test.dart` | 98 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/thought_toggle_live_test.dart` | 61 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/today_line_mount_test.dart` | 66 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/today_line_test.dart` | 65 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/token_alternatives_pick_test.dart` | 149 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/tool_calling_pill_saved_test.dart` | 156 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/transcript_auto_scroll_test.dart` | 28 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/transcript_batch_prepend_test.dart` | 102 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/transcript_follow_stream_test.dart` | 140 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/transcript_head_identity_test.dart` | 52 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/transcript_identity_rebuild_test.dart` | 136 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/transcript_same_reply_append_test.dart` | 56 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/transcript_stream_scroll_test.dart` | 214 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/transcript_window_test.dart` | 62 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/user_bubble_dialogue_contrast_test.dart` | 207 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/user_messages_on_right_test.dart` | 82 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/wiki_picker_test.dart` | 78 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_components/zero_realism_delta_chip_test.dart` | 45 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chat_evaluation_progress_test.dart` | 176 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/chip_list_editor_test.dart` | 121 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/byaf_import_dialog_portrait_test.dart` | 84 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/chat_settings_preset_row_test.dart` | 94 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/chat_to_story_dialog_test.dart` | 134 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/city96_loader_dialog_test.dart` | 75 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/climate_editor_layout_test.dart` | 152 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/data_bank_entry_word_count_test.dart` | 52 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/export_persona_button_test.dart` | 43 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/group_member_baseline_seed_test.dart` | 112 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/group_needs_reset_test.dart` | 109 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/image_crop_dialog_test.dart` | 166 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/import_character_lore_avatar_memo_test.dart` | 82 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/journal_item_category_test.dart` | 57 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/journal_timeline_tab_test.dart` | 113 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/kcpps_editor_actions_test.dart` | 163 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/kcpps_editor_batch_timing_test.dart` | 177 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/kcpps_editor_boxes_test.dart` | 136 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/kcpps_editor_context_ceiling_test.dart` | 100 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/kcpps_editor_draft_test.dart` | 114 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/kcpps_editor_flash_cache_test.dart` | 214 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/kcpps_editor_kept_reload_test.dart` | 66 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/kcpps_editor_load_test.dart` | 275 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/kcpps_editor_mmq_line_test.dart` | 119 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/kcpps_editor_mmq_save_test.dart` | 82 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/kcpps_editor_mmq_trial_test.dart` | 129 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/kcpps_editor_old_names_test.dart` | 174 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/kcpps_editor_own_moe_test.dart` | 244 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/kcpps_editor_plain_words_swa_test.dart` | 92 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/kcpps_editor_reload_refusal_test.dart` | 158 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/kcpps_editor_risky_trial_test.dart` | 81 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/kcpps_editor_save_test.dart` | 124 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/kcpps_editor_silent_stays_silent_test.dart` | 108 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/kcpps_editor_sliding_window_left_test.dart` | 194 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/kcpps_editor_sliding_window_test.dart` | 179 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/kcpps_editor_test.dart` | 207 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/kobold_update_dialog_test.dart` | 186 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/lorebook_entry_dialog_test.dart` | 253 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/message_edit_dialog_shortcut_test.dart` | 66 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/message_edit_dialog_test.dart` | 71 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/model_settings_dialog_interaction_test.dart` | 86 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/model_settings_model_list_start_test.dart` | 36 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/model_settings_preset_kept_for_its_model_test.dart` | 114 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/model_settings_signed_in_picker_test.dart` | 107 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/model_settings_start_backend_test.dart` | 151 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/model_settings_start_keeps_saved_launch_settings_test.dart` | 86 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/model_settings_worker_test.dart` | 118 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/persona_picker_dialog_test.dart` | 64 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/persona_picker_recommended_test.dart` | 66 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/piper_catalog_fixture.dart` | 57 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/place_move_dialog_test.dart` | 43 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/pocket_item_dialog_test.dart` | 131 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/reprocess_feelings_choice_test.dart` | 102 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/reprocess_needs_dialog_enabled_test.dart` | 256 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/skip_confirm_dialog_test.dart` | 118 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/tag_dialog_scroll_test.dart` | 73 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/tts_default_voice_label_test.dart` | 74 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/tts_settings_dialog_interaction_test.dart` | 81 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/ui_settings_dialog_interaction_test.dart` | 74 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/unsaved_edits_dialogs_test.dart` | 298 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/user_persona_dialog_birthday_test.dart` | 46 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/variant_kind_picker_test.dart` | 54 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/variant_picker_cards_test.dart` | 96 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/variant_picker_dialog_test.dart` | 37 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/variant_picker_original_label_test.dart` | 46 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/voice_browser_details_test.dart` | 83 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/dialogs/voice_browser_row_order_test.dart` | 89 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/evaluation_minimize_anchor_test.dart` | 40 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/gen_preset_storage.dart` | 42 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/civitai_base_picker_test.dart` | 32 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/civitai_install_test.dart` | 298 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/civitai_key_missing_test.dart` | 27 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/civitai_key_sheet_test.dart` | 37 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/civitai_key_unreadable_test.dart` | 135 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/civitai_sheet_no_timer_test.dart` | 27 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/civitai_sheet_paging_test.dart` | 216 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/civitai_sheet_stale_results_test.dart` | 120 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/civitai_sheet_test.dart` | 381 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/current_portrait_launch_test.dart` | 75 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/draw_things_desk_catalog_test.dart` | 181 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/edit_view_desk_test.dart` | 79 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/expression_pack_dialog_test.dart` | 182 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/expression_prompt_rules_editor_test.dart` | 131 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/expression_prompt_rules_pack_journey_test.dart` | 279 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/expression_workspace_review_test.dart` | 170 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/expression_workspace_test.dart` | 280 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/gguf_support_confirmation_live_test.dart` | 84 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/image_batch_expression_options_test.dart` | 60 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/image_batch_navigation_test.dart` | 95 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/image_batch_recovery_test.dart` | 122 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/image_batch_redo_source_test.dart` | 81 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/image_batch_review_regressions_test.dart` | 252 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/image_batch_workspace_test.dart` | 151 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/prompt_rules_reroll_journey_test.dart` | 97 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/remote_image_host_chips_test.dart` | 134 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/studio_comfy_address_test.dart` | 127 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/studio_desk_a1111_refresh_test.dart` | 117 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/studio_desk_comfy_find_test.dart` | 169 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/studio_desk_comfy_restart_test.dart` | 137 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/studio_desk_not_ready_test.dart` | 225 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/studio_desk_settings_test.dart` | 210 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/studio_desk_state_test.dart` | 698 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/studio_desk_test.dart` | 92 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/studio_dialog_desk_test.dart` | 350 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/studio_graph_filter_test.dart` | 73 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/studio_lora_groups_test.dart` | 67 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/studio_lora_strength_test.dart` | 26 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/studio_model_sheet_test.dart` | 135 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/studio_output_column_test.dart` | 64 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/studio_recent_shelf_test.dart` | 266 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/studio_restore_style_test.dart` | 16 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/studio_write_it_test.dart` | 71 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/image_studio/workspace_description_guard_test.dart` | 21 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/async_ui_teardown_guards_test.dart` | 66 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/backups_page_dialogs_test.dart` | 202 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/character_editors_unsaved_test.dart` | 186 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/character_title_ui_test.dart` | 159 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/chat_impersonate_teardown_test.dart` | 84 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/chat_page_app_bar_test.dart` | 50 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/chat_stream_rebuild_scope_test.dart` | 79 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/create_group_after_restore_test.dart` | 226 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/create_group_chat_page_interaction_test.dart` | 694 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/create_group_default_name_test.dart` | 86 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/create_group_member_needs_pace_test.dart` | 91 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/create_group_roster_macros_test.dart` | 74 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/edit_character_add_greeting_test.dart` | 64 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/edit_character_identity_save_test.dart` | 133 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/edit_character_lorebook_export_picker_test.dart` | 170 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/edit_character_lorebook_export_test.dart` | 158 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/edit_character_page_interaction_test.dart` | 358 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/edit_character_save_toast_test.dart` | 88 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/edit_character_silent_needs_test.dart` | 113 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/edit_character_voice_save_test.dart` | 88 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/edit_group_page_interaction_test.dart` | 357 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/edit_group_page_test.dart` | 193 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/edit_group_unreadable_lore_test.dart` | 101 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/edit_group_unsaved_test.dart` | 127 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/group_member_edits_save_test.dart` | 907 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/chat_history_dialog_test.dart` | 71 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/enhance_copy_greeting_recipe_test.dart` | 147 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/enhance_lorebook_append_test.dart` | 25 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/enhance_porch_review_test.dart` | 204 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/enhance_ui_test.dart` | 106 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/enhance_wizard_test.dart` | 178 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/home_drop_await_test.dart` | 61 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/home_drop_import_test.dart` | 91 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/home_drop_journey_test.dart` | 89 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/home_drop_zone_test.dart` | 58 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/home_grid_toolbar_overflow_test.dart` | 293 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/home_listener_teardown_test.dart` | 124 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/home_manage_chats_journey_test.dart` | 42 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/home_page_harness.dart` | 153 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/home_search_scope_menu_test.dart` | 67 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/home_tap_journey_test.dart` | 120 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/library_box_autoscroll_test.dart` | 43 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/library_box_select_test.dart` | 184 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/library_drag_selection_test.dart` | 150 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/library_folder_order_test.dart` | 128 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/library_gesture_harness.dart` | 149 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/library_import_picker_failure_test.dart` | 156 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/library_select_all_test.dart` | 234 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/library_selecting_toolbar_test.dart` | 87 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/library_selection_hidden_test.dart` | 113 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/library_selection_test.dart` | 110 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/manage_chats_new_chat_test.dart` | 49 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/no_portrait_placeholder_test.dart` | 145 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/open_chat_env_test.dart` | 39 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/home/open_section_env_test.dart` | 41 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/import_destination_step_test.dart` | 66 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/import_lorebook_world_name_gate_test.dart` | 74 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/manual_creator_boons_choice_test.dart` | 21 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/model_manager_scroll_test.dart` | 96 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/needs_off_reenable_save_test.dart` | 84 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/persona_import_accent_test.dart` | 22 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/persona_world_unsaved_test.dart` | 107 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/repository_auth_password_hint_test.dart` | 26 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/repository/stoop_art_head_safe_test.dart` | 119 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/repository/stoop_card_comments_test.dart` | 653 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/repository/stoop_description_parity_test.dart` | 114 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/repository/stoop_detail_untrusted_json_test.dart` | 38 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/repository/stoop_list_climate_regression_test.dart` | 93 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/repository/stoop_notifications_tab_test.dart` | 37 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/repository/stoop_nsfw_refresh_test.dart` | 147 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/repository/stoop_report_test.dart` | 55 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/repository/stoop_upload_comments_switch_test.dart` | 75 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/repository/stoop_upload_content_step_test.dart` | 167 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/repository/stoop_verified_badge_test.dart` | 96 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/repository/stoop_world_climate_badge_test.dart` | 96 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/repository/stoop_world_share_note_test.dart` | 49 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/settings_page_helpers_test.dart` | 40 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/settings_page_launch_state_test.dart` | 49 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/starter_worlds_dialog_test.dart` | 150 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/story_page_helpers_test.dart` | 45 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/story_reader_page_interaction_test.dart` | 170 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/story_setup_double_tap_test.dart` | 209 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/story_setup_unsaved_test.dart` | 150 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/story_structure_disabled_tap_test.dart` | 77 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/styled_text_controller_api_test.dart` | 547 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/world_blank_name_test.dart` | 311 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/world_create_dialog_footer_test.dart` | 119 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/world_lore_from_character_test.dart` | 248 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/world_management/world_ambience_library_test.dart` | 100 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/world_management/world_ambience_picker_test.dart` | 76 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/pages/worlds/season_start_picker_test.dart` | 40 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/primary_portrait_refresh_test.dart` | 90 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/advanced_tab_duplicates_test.dart` | 27 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/after_dark_group_test.dart` | 482 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/appearance_chat_capsule_test.dart` | 124 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/appearance_mood_gates_test.dart` | 120 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/backend_tab_engine_recheck_test.dart` | 72 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/backend_tab_order_test.dart` | 98 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/call_system_prompt_field_test.dart` | 63 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/chaos_global_toggle_test.dart` | 115 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/color_picker_dialog_test.dart` | 80 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/color_row_test.dart` | 36 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/context_floor_warning_test.dart` | 80 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/flash_attention_compressed_note_test.dart` | 64 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/general_app_system_section_test.dart` | 38 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/general_chat_behavior_section_test.dart` | 34 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/general_prompts_section_test.dart` | 87 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/general_tab_preset_chip_test.dart` | 83 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/general_tab_saved_prompt_label_test.dart` | 214 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/generation_preset_bar_test.dart` | 118 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/generation_value_reset_test.dart` | 71 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/hf_token_section_test.dart` | 55 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/kobold_idle_unload_row_test.dart` | 44 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/kobold_keep_recent_row_test.dart` | 44 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/kobold_speed_test_overlay_test.dart` | 151 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/kobold_status_card_backend_test.dart` | 95 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/kobold_status_card_ceiling_test.dart` | 95 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/kobold_status_card_leave_test.dart` | 97 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/kobold_status_card_manual_layers_test.dart` | 89 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/kobold_status_card_speed_test_test.dart` | 133 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/kobold_status_card_stop_reason_test.dart` | 71 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/kobold_status_card_swa_test.dart` | 99 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/kobold_status_card_test.dart` | 163 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/kobold_status_card_unreadable_test.dart` | 76 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/launch_options_other_backend_test.dart` | 73 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/mcp_porch_life_test.dart` | 55 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/objectives_toggle_test.dart` | 119 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/opencode_auto_check_test.dart` | 76 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/planner_toggle_test.dart` | 66 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/porch_life_defaults_only_test.dart` | 65 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/porch_life_fahrenheit_gate_test.dart` | 90 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/porch_life_refactor_test.dart` | 117 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/porch_life_tab_interaction_test.dart` | 215 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/preset_owns_context_test.dart` | 119 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/remote_provider_bar_test.dart` | 34 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/sampler_knobs_test.dart` | 182 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/scene_sound_controls_test.dart` | 133 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/settings_amd_acceleration_test.dart` | 40 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/settings_browse_preset_reloads_test.dart` | 44 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/settings_dropdown_follows_kept_reload_test.dart` | 51 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/settings_first_visit_saves_nothing_test.dart` | 43 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/settings_group_card_test.dart` | 41 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/settings_model_dropdown_last_used_test.dart` | 66 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/settings_model_list_rescans_test.dart` | 121 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/settings_preset_kept_for_its_model_test.dart` | 121 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/settings_reload_refused_test.dart` | 63 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/settings_start_keeps_saved_launch_settings_test.dart` | 93 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/settings_tab_focus_ink_test.dart` | 91 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/side_jobs_section_test.dart` | 177 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/standalone_clock_opt_in_test.dart` | 68 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/studio_slider_card_test.dart` | 143 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/studio_slider_track_shape_test.dart` | 106 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/super_grok_backend_test.dart` | 101 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/thinking_mode_unread_test.dart` | 186 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/thinking_off_level_test.dart` | 97 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/thinking_strength_control_test.dart` | 76 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/voice_media_tab_interaction_test.dart` | 213 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/web_login_section_updates_test.dart` | 97 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/web_search_global_toggle_test.dart` | 81 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/web_search_key_field_test.dart` | 81 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/wiki_url_field_test.dart` | 66 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/wiki_url_list_test.dart` | 53 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/worker_backend_kobold_section_test.dart` | 54 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/worker_backend_section_test.dart` | 35 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/worker_kobold_kcpps_picker_test.dart` | 67 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/settings/worker_kobold_model_picker_test.dart` | 49 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/stoop_adult_lock_test.dart` | 388 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/stoop_birthday_section_test.dart` | 134 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/stoop_wardrobe_section_test.dart` | 137 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/story_setup/story_setup_from_world_test.dart` | 177 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/story_setup/story_shape_summary_test.dart` | 39 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/story_setup/story_world_card_test.dart` | 298 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/story_studio/lore_world_card_test.dart` | 260 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/tab_body_ink_host_test.dart` | 127 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/theme/app_palette_test.dart` | 342 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/theme/app_themes_test.dart` | 176 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/theme/ink_on_fill_test.dart` | 32 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/theme/realism_colors_mood_test.dart` | 74 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/theme/web_theme_tokens_test.dart` | 182 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/waifu/waifu_ask_dialog_test.dart` | 60 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/waifu/waifu_busy_states_test.dart` | 121 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/waifu/waifu_chrome_once_test.dart` | 117 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/waifu/waifu_composer_enter_test.dart` | 55 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/waifu/waifu_home_toggle_test.dart` | 60 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/waifu/waifu_session_a11y_test.dart` | 85 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/waifu/waifu_sit_saves_test.dart` | 164 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/waifu/waifu_stage_lines_test.dart` | 47 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/waifu/waifu_thought_collapsed_test.dart` | 62 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/waifu/waifu_tool_log_below_test.dart` | 30 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/waifu/waifu_wizard_hidden_test.dart` | 36 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/waifu/waifu_wizard_test.dart` | 134 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/waifu/waifu_wizard_ux_test.dart` | 123 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/app_text_field_spellcheck_menu_test.dart` | 99 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/call_overlay_lifecycle_test.dart` | 140 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/chance_time_overlay_wheel_test.dart` | 129 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/character_stats_section_test.dart` | 133 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/character_voice_picker_test.dart` | 79 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/current_task_retired_test.dart` | 94 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/db_init_error_app_test.dart` | 47 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/download_queue_panel_test.dart` | 75 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/expanded_editor_dialog_test.dart` | 83 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/folder_character_picker_test.dart` | 136 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/folder_drag_drop_test.dart` | 140 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/gen_preset_notice_toast_test.dart` | 40 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/gpu_layers_field_test.dart` | 52 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/graphics_memory_unknown_test.dart` | 96 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/greeting_seed_form_test.dart` | 286 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/greeting_seed_needs_visible_test.dart` | 43 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/group_alternate_greetings_editor_test.dart` | 36 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/group_member_card_overflow_test.dart` | 96 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/group_setting_picker_test.dart` | 125 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/guarded_picker_test.dart` | 93 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/hf_quant_row_test.dart` | 127 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/kcpps_chat_template_field_test.dart` | 129 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/kcpps_model_status_test.dart` | 89 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/kobold_home_status_test.dart` | 66 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/kobold_status_bar_test.dart` | 40 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/library_view_scope_test.dart` | 115 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/milestone_card_test.dart` | 166 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/missing_avatar_fallback_test.dart` | 42 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/needs_band_colours_test.dart` | 71 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/needs_clock_off_note_test.dart` | 138 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/placeholder_portrait_everywhere_test.dart` | 271 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/plan_lines_identity_test.dart` | 85 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/realism_form_caret_test.dart` | 100 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/realism_form_edit_scroll_test.dart` | 82 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/realism_form_porch_life_ungated_test.dart` | 77 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/realism_form_relationship_padding_test.dart` | 81 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/realism_verification_sliders_test.dart` | 95 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/recovery_slider_hidden_for_none_test.dart` | 169 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/sidebar_reading_size_test.dart` | 81 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/sidebar_version_copy_test.dart` | 85 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/today_line_test.dart` | 69 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/trait_kit_editor_test.dart` | 241 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/unsaved_changes_guard_test.dart` | 188 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/vision_check_again_test.dart` | 93 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/wardrobe_editor_test.dart` | 103 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/wardrobe_enable_toggle_test.dart` | 130 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/warm_dialog_confirm_ink_test.dart` | 67 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/work_identity_card_test.dart` | 90 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/widgets/work_row_test.dart` | 135 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/window_chrome_test.dart` | 77 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/window_size_env_test.dart` | 26 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/worlds/world_library_rows_test.dart` | 185 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/worlds/world_place_card_story_test.dart` | 88 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/worlds/world_place_card_test.dart` | 199 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
| `test/ui/worlds/world_starting_place_test.dart` | 173 | web_ui/e2e/sweep.spec.ts (every route renders) + test/golden widget pixels + integration_test journeys |
