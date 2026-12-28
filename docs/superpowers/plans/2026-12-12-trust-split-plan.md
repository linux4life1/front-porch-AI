# Trust Split (short-term / long-term trust) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Split realism-engine trust into **Short-Term Trust** (today's `trustLevel`, unchanged sources, new two-speed drift toward 0) and **Long-Term Trust** (a cumulative ladder that accrues from the short-term tier every 3 judged turns, like bond's long-term). Fix the trust tier mismatch. A per-breach cap limits long-term loss to one level per betrayal. The reply prompt reads long-term first and lets in-the-moment short-term trust and any recent swing speak last.

**Architecture:** New state lives in `RelationshipScalars` (eight ints), persisted in eight additive `sessions` columns (schema 76), stamped into every `realism_state` and into group member JSON slots. A pure `trust_ladder.dart` holds constants, `trustTierFor` and level math; a pure `trust_breach_cap.dart` holds the cap state machine; a pure `trust_swing.dart` derives the swing from message stamps (nothing stored). Engine hooks: accrual beside the trust judge apply, drift and the breach clock in a new `applyShortTermTrustDrift()` called from `applyMoodDecay` right after `applyShortTermDecay` (never inside `applyShortTermDecay`, which returns early until its own 10-turn counter fires, relationship_dynamics.dart:124-132), the breach cap inside `applyTrustDelta`. Restores: full-map vs partial-map rule in `restoreFromMessageState`; `trust_pre_judge` / `trust_pre_repair` reply metadata for regen without a baseline and for promise-breach swings.

**Tech Stack:** Flutter desktop (Dart, Drift SQLite) + web_ui React/TS.

**Spec lock:** `docs/superpowers/specs/2026-12-12-trust-split-design.md` (design v5). Where this plan and the spec differ, the spec wins; raise the conflict in the PR description, do not improvise.

**Base:** origin/Rawhide @ `f5d9801736d184736bdb78d270198256d870a585` (Dec 11, 2026, 5:47 PM MST). Every line ref below is against that commit. Before starting, `git fetch origin Rawhide` and re-grep each anchor; if Rawhide moved, fix the refs first.

## Global Constraints

- Branch from the latest origin/Rawhide. Open a **draft** PR against Rawhide. **Never merge.** **No GitHub comments** (PR description only). The owner merges.
- No legal names anywhere (code, comments, commits, PR text). Public identity is Sosuke Aizen / linux4life1 only.
- **Migrations are additive only**: new columns with defaults, `if (from < 76)`, try/catch per ALTER, never drop/rename/retype. schemaVersion 75 → 76.
- **database.g.dart is regenerated honestly** with `dart run build_runner build --delete-conflicting-outputs`; never hand-edited. Commit the generated diff as produced.
- 500-line CI ratchet (handwritten lib/ files ≥ 500 lines fail; database.g.dart excluded). New logic goes into new small files rather than growing existing ones. Current sizes: relationship_dynamics.dart 186, relationship_rewind.dart 192, regen_baseline.dart 202, reprocessor.dart 317, realism_judges.dart 270, relationship_injection.dart 233, realism_eval_support.dart 318, relationship_service.dart 254.
- DRY, analyzer-clean (`flutter analyze`), no `dart format .` sweep.
- Desktop + web_ui in the same PR.
- New tests are fine. **Editing an existing test needs the owner's `approved-test-change` label**; list every edited test and why in the PR description. Expected edits: trust tier-name/bar assertions (tier fix), sidebar goldens (`update-goldens`), and `test/database/v14_to_current_upgrade_test.dart` :124 and :142 (`user_version` 75 → 76, see 1.6).
- Short-term trust sources (judge, repair, promises, Journal) keep today's behavior apart from drift and the tier fix.
- Path-complete: every change has its 1:1 (scalars/columns) and group (member slot) twin.
- Constants are the spec's (section A). Do not tune without the owner.

---

## Scope (SOW)

In scope:
1. Long-term trust ladder (floors 100, 250, 400, 575, 775, 1000, 1250; ±1250 clamp; level 0 "Neutral"); accrual 7/14/21 every 3 judged trust turns keyed off the short-term tier; no accrual while repair is armed.
2. Two-speed short-term drift (1 per 10 turns while a change happened within the last 10 turns, else 1 per 3; frozen while armed).
3. Tier fix: `trustTierFor` with bounds [5, 15, 30, 50, 80, 90, 97]; bar segments equal tier bounds; no trust call site uses `bondTierFor`.
4. Per-breach long-term loss cap (one level per armed breach; step-down within 600 turns; release at hostility −15 or short-term tier ≥ −1).
5. Persistence: eight columns, stamps, group slots, .fpchat, fork, reprocess; full vs partial restore; `trust_pre_judge` undo; `trust_pre_repair`.
6. Prompt assembly in v5 order; derived swing; platonic neutral line; "even if" tail at |tier| ≥ 1.
7. UI: Short-Term Trust + Long-Term Trust rows (desktop sidebar, group member card, web sidebar + insight); milestone axis `long_term_trust`.
8. Docs (docs/realism-engine.md) and release notes (docs/Rawhide.md "Unreleased").

Out of scope: card/group authoring of long-term trust seeds; a "trust repaired" chip; hysteresis on level drop; bond's own latent bugs (regen revert ticking bond's counter, hydrate resetting bond's decay counter); judge or repair prompt changes; reverting the original turn's drift tick on regen.

---

## File map

| Path | Action | Responsibility |
|---|---|---|
| `lib/services/chat/relationship_service/trust_ladder.dart` | Create | Constants (spec A), `trustTierFor`, `longTermTrustLevelFor`, `floorOf`, `seedLongTermTrust` (clamp ±99), progress |
| `lib/services/chat/relationship_service/trust_breach_cap.dart` | Create | Pure cap state machine (breach, step-down, hostility, release, floor) |
| `lib/services/chat/relationship_service/trust_swing.dart` | Create | Pure swing derivation from stamps (fresh 0–2, fading 3–5, eased, pre-repair split) |
| `lib/services/chat/relationship_service/relationship_scalars.dart` | Modify | Eight fields (beside :29-33), `reset` (:42-50), `load` params (:69-87), raw revert setter |
| `lib/services/chat/relationship_service/relationship_dynamics.dart` | Modify | `applyTrustDelta` (:61-78; latch at :69): change-counter reset, breach + cap; new `noteJudgedTrustTurn`; new `applyShortTermTrustDrift()` (drift + breach counter), spec 4.5. Do **not** add them to `applyShortTermDecay` (:119-185), which returns early at :124-132 |
| `lib/services/chat/relationship_service.dart` | Modify | Accessors; `trustTier` (:125) → `trustTierFor`; :142-149, :167; `loadScalars` (:187-204); group callbacks (:50-51, :99-100); new `getGroupTrustRepairPending` callback (spec 4.5 Groups pt 2); `restoreTrustJudgeStateForRevert` beside :239 |
| `lib/services/chat/relationship_service/relationship_rewind.dart` | Modify | Full/partial rule + slot write in `restoreFromMessageState` (:158-190, trust at :166). Trust keys NOT added to `captureCadenceAndFeelings` (:37-43) |
| `lib/services/chat/relationship_service/relationship_group_sync.dart` | Modify | Load (:33) / save (:53) the eight slot values |
| `lib/services/chat/group_realism_keys.dart`, `lib/services/chat/group_member_realism.dart` | Modify | Eight keys (beside :24/:36, lists :83/:93); typed getters/setters (pattern :64-65) |
| `lib/services/chat/doors/realism/relationship_wiring.dart` | Modify | Slot callbacks (pattern :57-58); wire `getGroupTrustRepairPending` as `slots()[id]?.trustRepairPending ?? false` |
| `lib/services/chat/realism_snapshot.dart` | Modify | `capture` (:51; keys beside `trustLevel` at :69) |
| `lib/services/chat/realism_evals/realism_eval_support.dart` | Modify | `trust_pre_judge` (nine fields) after the cancel check (:242-244); `noteJudgedTrustTurn` around the trust apply (:253-257); pending (:284) |
| `lib/services/chat/realism_judges.dart` | Modify | repair-turn `trust_pre_judge` at :148-155 before the latch is consumed (:155); `trust_pre_repair` before :119-121; pending meta :126-131; R5 one retry around :149-164 |
| `lib/services/chat/doors/realism/regen_baseline.dart` | Modify | `trust_pre_judge` undo beside :116-118; legacy one-shot tick suppression in the no-baseline branch (:176); no change to :154 / :156-158 |
| `lib/services/chat/doors/edits/reprocessor.dart` | Modify | `_kJudgedRegisters` (:30-45) + eight keys; `_kJudgedMetaKeys` (:47-59) + `trust_pre_judge`, `trust_pre_repair` |
| `lib/services/chat/doors/realism/realism_restores.dart` | Modify | `applyMoodDecay` (:161-162): call `applyShortTermTrustDrift()` right after `applyShortTermDecay()`; stays the single drift entry (1:1 send, regen, reprocess, group per upcoming speaker) |
| `lib/services/chat/prompt_injection/relationship_injection.dart` | Modify | `_speaker` (:54-72, tier at :63/:70), platonic clause (:100-102), assembly at :149, `buildTrustBehaviorInjection` (:154-192) |
| `lib/services/chat/relationship_tiers.dart` | Modify | `trustScalePercent/Base/Target` (:51-73) re-segmented to tier bounds; labels (:173-208) unchanged |
| `lib/services/chat/relationship_milestones.dart` | Modify | Axis `long_term_trust` (pattern :40-44, :63) |
| `lib/database/database.tables.core.dart` | Modify | Eight `IntColumn`s after `trustRepairPending` (:113) |
| `lib/database/database.dart` | Modify | schemaVersion 75 → 76 (:192) |
| `lib/database/database.migrations.dart` | Modify | `if (from < 76)` after the `from < 75` block (:100-102) |
| `lib/database/schema_repair_columns.dart` | Modify | Eight entries after `trust_level` (:98). This file is only the const column map; the seed itself goes in `database.repair.dart` |
| `lib/database/database.repair.dart` | Modify | `_repairMissingSchemaColumns` (:38): after `sessions.long_term_trust_score` is added by repair, seed it once, like the `chat_worlds.is_primary` backfill (:71-73) |
| `lib/database/database.g.dart` | Regenerate | build_runner only |
| `lib/services/chat/doors/session/session_scalars.dart` | Modify | Hydrate (:72-83) |
| `lib/services/chat/doors/session/session_saver.dart` | Modify | Save beside :190 / :198 |
| `lib/services/chat/doors/session/session_seed.dart` | Modify | .fpchat head export (:200) and the import side |
| `lib/services/chat/fpchat_format.dart` | Modify | Add the eight keys to `kFpchatRealismStateCoreKeys` (:30-66, beside `trustLevel`/`pendingTrustRepair` at :58-59). `fpchat_stamp_keys_test.dart` (:84-94) fails if a captured `realism_state` key is missing from this set |
| `lib/services/chat/doors/entry/group_fork.dart` | Modify | Copy eight values (beside :197) |
| `lib/services/chat/doors/cast/greeting_picker.dart` (:299), `lib/services/group_member_start.dart` (:190), `lib/utils/member_baseline_seed.dart` (:25, :54) | Modify | Explicit 0 / 999 for new members |
| `lib/services/chat/doors/realism/realism_api.dart` | Modify | Long-term trust getters beside `pendingTrustRepair` (:220) if UI needs them |
| `lib/ui/chat_components/sidebar/character_state/bond_reads.dart` | Modify | 1:1 read (:71); group read (:85-112; :91 uses `bondTierFor`) → `trustTierFor`; long-term read |
| `lib/ui/chat_components/sidebar/character_state/bond_bars.dart` | Modify | "Short-Term Trust" row (:84-90) + new "Long-Term Trust" row |
| `lib/ui/widgets/group_member_card.dart` | Modify | :127 `bondTierFor` → `trustTierFor` |
| `lib/services/web/facade/chat_realism_read.dart` | Modify | Group :52, 1:1 :84 add `longTermTrust: {score, level, label, percent}` |
| `web_ui/src/components/chatTypes.ts` | Modify | :107 optional `longTermTrust` |
| `web_ui/src/components/ChatSidebar.tsx`, `web_ui/src/components/ChatInsight.tsx` | Modify | Relabel trust row (:566-569 / :277-279), add long-term row, tolerate absence |
| `docs/realism-engine.md` | Modify | Sidebar list (:78), trust section (:101-111) |
| `docs/Rawhide.md` | Modify | Lines under "## Unreleased" (:14) |

---

## Phase 1 — Schema and migration

- [ ] **1.1** `database.tables.core.dart`: after :113 add `longTermTrustScore`, `turnsSinceTrustCheck`, `turnsSinceTrustDecayCheck`, `turnsSinceTrustChange`, `trustCapLevel`, `trustBreachLevel`, `trustCapHostility` (default 0) and `turnsSinceTrustBreach` (default 999).
- [ ] **1.2** `database.dart:192` → `76`.
- [ ] **1.3** `database.migrations.dart`: after :102 add the spec 5.2 block (try/catch per ALTER, `ltAdded` flag, one-time `UPDATE sessions SET long_term_trust_score = MAX(-99, MIN(99, trust_level))` only when this pass added the column). Keep the column list in one const.
- [ ] **1.4** `schema_repair_columns.dart`: eight entries after :98 with `// v76`. `database.repair.dart` `_repairMissingSchemaColumns` (:38): when repair adds `sessions.long_term_trust_score`, run the one-time seed `UPDATE sessions SET long_term_trust_score = MAX(-99, MIN(99, trust_level))` right after that ALTER, following the `chat_worlds.is_primary` backfill hook (:71-73). Seed only if this repair pass added the column. The schema repair runs from `AppDatabase.instance()` (database.dart:154) and from the public `ensureSchemaIsRepaired()`; `AppDatabase.forReunification` (:187-189) does not run it.
- [ ] **1.5** Regenerate `database.g.dart` (build_runner). Commit as generated.
- [ ] **1.6** Existing test edit (**needs the owner's `approved-test-change` label**; list it with the reason in the PR description): `test/database/v14_to_current_upgrade_test.dart` :124 and :142 expect `user_version` 75; change both to 76.

**Tests (new):**
- `test/database/trust_split_v76_migration_test.dart` (pattern: `v14_to_current_upgrade_test.dart`): real schema-75 file DB with sessions at trust 85, −40, 0, 95, −250, 900 → open → `user_version` 76, eight columns, seeds 85, −40, 0, 95, −99, 99, counters 0, `turns_since_trust_breach` 999; set long-term 700, close, reopen → still 700; run the migration body twice → no error, no reseed.
- `test/database/repair_covers_trust_split_columns_test.dart`: real file DB at schema 75 missing the eight columns → run the repair through `AppDatabase.instance()` or `ensureSchemaIsRepaired()` (the route that actually runs `_repairMissingSchemaColumns`), **not** `AppDatabase.forReunification`, which skips repair → all eight columns added, long-term seeded once from trust (±99); run repair again → no reseed. `repair_covers_ladder_columns_test.dart` is only a pattern for the column-coverage check; it opens the DB with `forReunification` (:62) and would not exercise the seed.

## Phase 2 — Engine (pure units first, then wiring)

- [ ] **2.1** Create `trust_ladder.dart` (const floors; rates 7/14/21 with bands 15/50/80; check every 3; drift 10/3; window 10; swing threshold 14; `kTrustBreachWindow = 600`; `kTrustCapHostility = 15`; tier bounds [5, 15, 30, 50, 80, 90, 97]). `trustTierFor(int)` covers −100..100, ±6/±7 reachable, equals `bondTierFor` for |v| ≤ 89 at tiers 0..±5.
- [ ] **2.2** Create `trust_breach_cap.dart` implementing spec 4.7 R4 exactly (breach = latch arming from not-armed; breach during an active episode ends protection; step-down `p = min(level, breachLevel − 1)` within 600 turns; hostility from non-breach negative deltas; release at −15 or short-term tier ≥ −1; floor `floorOf(capLevel − 1)` on negative steps only).
- [ ] **2.3** `relationship_scalars.dart`: eight fields, `reset()` (0 and 999), `load(...)` named params, raw revert setter.
- [ ] **2.4** `relationship_dynamics.dart` `applyTrustDelta` (:61-78): reset `turnsSinceTrustChange` when the applied delta ≠ 0; at the latch arm (:69) call the cap's `onBreach` only when not already armed; non-breach negatives feed hostility; release check after any delta.
- [ ] **2.5** New `noteJudgedTrustTurn()` (spec 4.3): tick `turnsSinceTrustCheck`; on the 3rd tick run the release check, skip if armed, accrue by short-term tier band, apply the cap floor to negative steps, clamp ±1250, milestone on level change. Honour the one-shot `suppressNextTrustTick`.
- [ ] **2.6** New `applyShortTermTrustDrift()` in `relationship_dynamics.dart`, called from `applyMoodDecay` (realism_restores.dart:161-162) right after `applyShortTermDecay()`, implementing spec 4.5 exactly: advance `turnsSinceTrustBreach` by 1 every turn, saturating at 999, **before** the latch check; then, when not armed, run two-speed drift (`turnsSinceTrustChange` +1 saturating at 99; drift counter +1; step 1 toward 0 every 10 while `turnsSinceTrustChange` <= 10, every 3 after that). **Do not** put any of this inside `applyShortTermDecay` (:119-185): that function returns early at :124-132 until its own 10-turn counter fires, so code after that return would run drift and the breach clock only every 10th turn. Group branch reads and writes the speaker's stored slot via `decaySpeakerId` (`getGroupCounter`/`setGroupCounter`, breach clock through the 999-default getter from 2.11), never the live scalars, like bond's per-speaker counter; the pause reads the member's stored latch (spec 4.5 Groups).
- [ ] **2.7** `relationship_service.dart`: accessors (`longTermTrust`, level, label, progress); `trustTier` (:125) → `trustTierFor`; :167 uses `trustTierFor`; `loadScalars` (:187-204) eight params; group callbacks for the eight slot values (pattern :50-51, :99-100); add the `getGroupTrustRepairPending(id)` callback (spec 4.5 Groups pt 2), wired in `relationship_wiring.dart` as `slots()[id]?.trustRepairPending ?? false` beside :57-58. The group drift pause in `applyShortTermTrustDrift()` reads this stored latch, never `_s.pendingTrustRepair` (on try-again `_s` can hold another member's state).
- [ ] **2.8** `relationship_tiers.dart` :51-73: trust bar segments = tier bounds.
- [ ] **2.9** `realism_eval_support.dart`: after the cancel check (:242-244) write `pending['trust_pre_judge']` (nine fields, spec 4.9: the seven judge-path fields plus `trustLevel` and `pendingTrustRepair`, so the no-baseline undo restores the applied short-term value and the latch instead of subtracting the clamped judge delta, which is stored at :284). Nothing is written and nothing ticks when the judge is cancelled (:242-244 returns) or fails; call `noteJudgedTrustTurn` once per answered trust judge (not on cancel).
- [ ] **2.10a** Repair turns (hostile r4 blocker): a repair turn consumes the latch and skips the relationship judge (realism_judges.dart:148-166, :182-187), so it never reaches `parseAndApplyRelationshipDeltas` and 2.9 never stamps it. In `runPreGenJudges`, inside the `pendingTrustRepair` branch (:149) and **before** `consumePendingTrustRepair()` (:155), write the same nine-field `pending['trust_pre_judge']` map as 2.9 (`longTermTrust`, `turnsSinceTrustCheck`, `turnsSinceTrustChange`, the four cap fields, `trustLevel`, `pendingTrustRepair`, which is `true` here, so regen restores the latch and the replay runs the repair judge again). Write it only when realism is enabled, so the reply carries the key exactly when the repair path can run. Do not overwrite a key already present. The undo in 3.3 then covers repair replies with no change. **Why not reuse `kRealismPreTurn`** (send_handoff.dart:159-164; group `kRealismPreTurnBySpeaker`, :167-177): (1) it is captured at the start of the user turn, **before** this turn's drift/decay (1:1 send_handoff.dart:118 then :123; group realism_dance.dart:140 then :141), while `trust_pre_judge` is taken after drift; regen replay runs drift again (regen_replay.dart:84), so restoring the pre-drift value would change today's short-term result on that path; (2) it lives on the **user** message, so the undo would need a preceding-user-message lookup and the per-speaker map in groups, instead of reading the rejected reply's own metadata; (3) it is skipped when realism is off for the mode (`!_realismActiveThisMode`, :161) and is itself absent on imported or legacy chats; (4) writing the same `trust_pre_judge` map on the reply reuses the existing undo unchanged, in 1:1 and group host regen.
- [ ] **2.10** `realism_judges.dart`: record `trust_pre_repair` (short-term before recovery) before `applyTrustDelta(recovery)` (:119-121) and write it with the pending meta at :126-131 on every verdict; R5 one automatic retry when the repair call fails (:149-164), cancel re-arms.
- [ ] **2.11** Groups: `relationship_group_sync.dart` load (:33) / save (:53); keys; member realism getters; wiring (pattern :57-58). **Pre-upgrade members:** `getGroupCounter` defaults to 0 (relationship_wiring.dart:73-74, `intOr` group_realism_store.dart:135-138), and group slots written before the upgrade have no cap keys. So `turnsSinceTrustBreach` is read through a **dedicated breach-clock getter with `defaultValue: 999`** (for example `getGroupTurnsSinceTrustBreach(id)`, or `getGroupCounter(id, 'turnsSinceTrustBreach', defaultValue: 999)`), used by the group load in `relationship_group_sync.dart`, the group restore slot write, and the group drift/breach-clock hook. A pre-upgrade member must read 999 ("long ago"), so its first breach after the upgrade gets full cap protection; never the generic 0. The other seven keys keep default 0. New-member writers (greeting_picker :299, group_member_start :190, member_baseline_seed :25, :54) write explicit 0 / 999. One accessor `getGroupLongTermTrust(id, defaultValue: seedLongTermTrust(slotTrust))` used by every reader.

**Tests (new unless noted):**
- `test/services/chat/trust_ladder_test.dart`: floors, gaps, symmetry, progress, "Neutral", ±1250 clamp; `trustTierFor` full table, ±6/±7, equality with `bondTierFor` for |v| ≤ 89; bar bounds = tier bounds.
- `test/services/chat/trust_accrual_test.dart`: bands 14/15, 49/50, 79/80; rates 7/14/21; every 3 judged turns; promise/Journal/repair never tick; skipped while armed; cap floor only on negative steps.
- `test/services/chat/trust_drift_test.dart`: 10/3 thresholds; **driven through `applyMoodDecay()`** (not by calling the drift function directly), so a misplaced hook fails: after the last trust change, 10 quiet turns in active mode, then drift fires on the **3rd** quiet turn after the idle threshold (and on the 6th, 9th), not on the 10th call; `turnsSinceTrustBreach` has advanced by exactly the number of `applyMoodDecay()` calls (for example +7 after 7 calls), including while armed; change-counter reset and saturation; frozen while armed; fade times per spec 4.5 (52 / 157 / 187 turns for +15 / +50 / +60); `turnsSinceTrustBreach` advances while armed; group: two members drift independently (unit only; the real send path is covered by the group send e2e below).
- `test/services/chat/trust_breach_cap_test.dart`: spec 6 P0#10 cases.
- `test/services/chat/trust_cap_sim_regression_test.dart`: drives the real service through the spec 4.7 scenarios (hot/cold from 0 and 800 at phase 30, single betrayal accepted/rejected, hostility A/B/C) and asserts the v5 cap column within ±25.
- `test/services/chat/trust_repair_retry_test.dart`: one retry, cancel re-arms, `trust_pre_repair` on accepted / partial / rejected.
- `test/services/chat/trust_group_send_e2e_test.dart` (Bug Hunter MF1): real 2-member group (Flora and Ben), real ChatService, in-memory DB, **real sends** (not regen). After 3 Flora turns Flora's slot drift counter advanced and her short-term moved toward 0 as 4.5 predicts (Bug Hunter's prototype: 30 → 29), Ben's slot unchanged; reverse for Ben. Stored latch on one member only → only that member's drift is paused, including on try-again. Group drift must write the speaker slot directly, so a scalar-only write fails this test.
- `test/services/chat/trust_group_preupgrade_slot_test.dart`: a group member slot saved before the upgrade (trust 80, no cap keys, no counters) → load the member → `turnsSinceTrustBreach` is 999, not 0; long-term seeds from slot trust; a first breach at long-term level L ≥ 1 then protects the floor of level L − 1 (full protection, spec 4.7 R4). Drift hook in groups on such a slot advances the breach clock from 999 only up to 999. New member written by greeting_picker / group_member_start / member_baseline_seed → 999 as well.
- Keep green without edits: `relationship_service_test.dart` (bond cadence :144-147), `trust_repair_regen_latch_test.dart`, `trust_delta_survive_test.dart`, `long_term_cadence_test.dart`.

## Phase 3 — Restore paths

- [ ] **3.1** `realism_snapshot.dart` `capture` (:51): add the eight keys beside `trustLevel` (:69). Do **not** add them to `captureCadenceAndFeelings` (relationship_rewind.dart:37-43).
- [ ] **3.2** `relationship_rewind.dart` `restoreFromMessageState` (:158-190): after `trustLevel` (:166) apply the `fullStamp` / `pick` rule (spec 4.9 code); when `groupSpeakerId` is set write all eight to that member's slot in both cases.
- [ ] **3.3** `regen_baseline.dart` beside :116-118: if the rejected reply's metadata has `trust_pre_judge`, restore it via `restoreTrustJudgeStateForRevert` (raw setters, no tick or milestone). The undo restores `trustLevel` and `pendingTrustRepair` from `trust_pre_judge` too (spec 4.9), so the existing `trust_delta` subtraction at :116-118 is superseded whenever the key is present. Group host regen: the speaker is already loaded at :73-77 and the scalars are saved back by `saveScalarsIntoGroup(regenSpeakerSid)` at :195. Proof is the group first-reply regen test in `trust_group_regen_e2e_test.dart` below (automated), not a manual check. If the key is absent and no baseline is found (branch at :176), set `suppressNextTrustTick`. Leave :154 and :156-158 unchanged.
- [ ] **3.4** `reprocessor.dart`: eight keys into `_kJudgedRegisters` (:30-45); `trust_pre_judge` and `trust_pre_repair` into `_kJudgedMetaKeys` (:47-59). Confirm :189 full restore, :196 drift, :197 load, :236 partial restore keeps the rescored trust values.
- [ ] **3.5** Hydrate/save: `session_scalars.dart` (:72-83), `session_saver.dart` (:190, :198). Export/import: `session_seed.dart` (:200 + import), `fpchat_format.dart` `kFpchatRealismStateCoreKeys` (:30-66). Fork: `group_fork.dart` (:197).

**Tests:**
- `test/services/chat/trust_partial_map_restore_test.dart` (P0#5): LT 400, counters 2/2/22, cap fields non-zero, trust 60 → restore `rejectedTurnRewindPatch(...)` and `{'turnsSinceDecayCheck': 3, 'spatialStance': 'x'}` → all eight unchanged; full stamp without keys → seed/0/999; full stamp with keys → exact. Any stamp used here comes from `RealismSnapshot.capture()`, not a hand-built map.
- `test/services/chat/trust_group_regen_e2e_test.dart`: three-member group, real ChatService, in-memory DB; regenerate a member reply that has a previous stamp → that slot keeps LT 400 / 2 / 2 / 22, others untouched; reprocess the tip → rescored values, not the pre-reprocess cadence. **Group first-reply regen (no baseline, the common group path):** a member's first reply has no earlier same-sender stamp (regen_baseline.dart:88-97), so regenerate that member's first reply N times (N = 20, and 56) with swipe-backs, **once as an ordinary judged reply and once as a repair turn** (member's first reply follows a breach) → after each regen the member's slot holds the `trust_pre_judge` values: long-term, counters and the four cap fields equal one send, short-term and latch equal the pre-judge values; no drift or tick is farmed and no other member changes. This test is also the proof that the group host regen save at :195 persists the undo (plan 3.3, spec 4.9 / 8).
- `test/services/chat/trust_cap_regen_test.dart`: **regen or swipe on a breach turn.** Start from long-term level ≥ 1, apply a breach (judge −40 or promise −22) so the cap fields become non-default; (a) with a baseline: regenerate and swipe that reply → `trustCapLevel`, `trustBreachLevel`, `turnsSinceTrustBreach`, `trustCapHostility` equal their pre-turn values from the previous stamp; (b) with no baseline: same, restored from `trust_pre_judge`. Repeat each 10 times → same values, no double step-down.
- `test/services/chat/trust_judge_cancel_test.dart`: a **cancelled** judge (`isEvalCancelled()` true at realism_eval_support.dart:242-244) and a **failed** judge (no usable result) → `turnsSinceTrustCheck` not ticked, no accrual, no `trust_pre_judge` written to the reply metadata.
- `test/services/chat/trust_promise_breach_regen_test.dart`: a promise breach (−22, applied by the post-generation promise pass, post_gen_passes.dart:199, after reply k's stamp at realism_dance.dart:207) → the next user turn is the repair turn → regenerate reply k+1, with a baseline and without one (1:1 and group first reply; the no-baseline case relies on the repair-turn stamp from 2.10a) → cap fields, breach clock, latch and short-term end as after one generation of k+1, and the swing on the regenerated reply is the same as on the original. Record the baseline behavior of today's short-term trust on this path too (the previous stamp predates the post-gen breach), so any difference is visible.
- `test/services/chat/trust_repair_no_baseline_regen_test.dart` (hostile r4): **repair turn, no baseline, regen repeated.** Breach, then the repair turn with an **accepted** apology (+60 recovery, and a smaller +25 case), no earlier realism_state (1:1: imported chat or realism off earlier) → regenerate the repair reply N times (N = 5, 20) with swipe-backs → after each regen short-term, the latch, long-term, counters and the four cap fields equal one generation; recovery is not added again and short-term does not climb toward +100. Same with a **rejected** apology (recovery 0): the replayed relationship judge does not tick accrual more than once. Same for a **group member's first reply** that is a repair turn → the member's slot holds the same values and no other member changes. Also assert the repair reply's metadata carries `trust_pre_judge` with `pendingTrustRepair: true`.
- `test/services/chat/trust_pre_judge_clamp_test.dart`: short-term 0, first reply judged −200 (applies −100, latch armed), no baseline → regenerate → short-term back to **0** (not +100) and `pendingTrustRepair` back to **false**; repeat 5 times → same; same with a baseline.
- **MF2 test rule (Bug Hunter r3):** every swipe/regen/no-double-count test builds its stamps with `RealismSnapshot.capture()` or runs end to end through the real ChatService; no hand-built `realism_state` maps, which cannot catch a key missing from `capture`. Each such test asserts that the captured stamp carries all eight keys (`longTermTrust`, `turnsSinceTrustCheck`, `turnsSinceTrustDecayCheck`, `turnsSinceTrustChange`, `trustCapLevel`, `trustBreachLevel`, `turnsSinceTrustBreach`, `trustCapHostility`).
- `test/services/chat/trust_reprocess_test.dart` (Bug Hunter r3): reprocess the tip 4 times → long-term, counters and cap fields equal one pass. Between two reprocess passes, change the state: a breach turn reprocessed, then the user message edited/rescored to a benign turn (or long-term changed) → the cap fields and long-term equal the rescored result, not the earlier pass (catches trust keys leaking through `captureCadenceAndFeelings`). Real ChatService or `RealismSnapshot.capture()` stamps only.
- `test/services/chat/trust_no_double_count_test.dart` (P0#4): 20 swipes of the first post-upgrade reply at counter phases 0/1/2 = one send; rewind/delete-tail into pre-upgrade stamps re-seeds; old .fpchat import then regen; new chat with card trust 80 starts at LT 0; **no-baseline regen** 20/56/150 times at trust 85 → LT and counters equal one send; run as 1:1 e2e (real ChatService) with stamps from `RealismSnapshot.capture()`, and assert every stamp carries the eight keys; **legacy reply** without `trust_pre_judge`, no baseline, regen ×10 with swipe-backs → at most one tick.
- `test/services/chat/trust_persistence_roundtrip_test.dart`: reopen keeps eight columns; stamps carry eight keys; export/import/fork keep them (patterns: `fpchat_stamp_keys_test.dart`, `fork_to_group_metadata_test.dart`).
- Keep green: `regen_rewind_cadence_and_feelings_test.dart`, `swipe_tip_only_rewind_test.dart`, `reprocess_feelings_test.dart`, `fpchat_*` tests (including `fpchat_stamp_keys_test.dart`, which needs the eight keys in `kFpchatRealismStateCoreKeys`).
- Existing test edited (1.6, `approved-test-change`): `test/database/v14_to_current_upgrade_test.dart` :124, :142 → 76.

## Phase 4 — Prompts

- [ ] **4.1** `trust_swing.dart`: derive from the speaker's last 6 user turns of stamps: movement ≥ 14; fresh age 0–2; fading 3–5; repair points split by `trust_pre_repair` (breach part counts, recovery part excluded); eased = down swing, age ≥ 1, a repair with recovery > 0 at age ≤ swing age; legacy repair points without the key excluded; clamp edge gives no swing.
- [ ] **4.2** `relationship_injection.dart`: order [long-term clause] → [short-term behavior line + closing] → [swing / fading sentence last]; a fresh swing suppresses the long-term clause; "even if" tail when |short-term tier| ≥ 1 and signs differ; platonic: when short-term tier is 0 and long-term ≠ 0, skip the old clause (:100-102) and emit the spec's neutral line; the old bond-sentence clause never appears with a long-term clause; no digits. Template strings verbatim from spec 4.8.4.
- [ ] **4.3** Groups: long-term from the speaker slot accessor; swing from the speaker's own stamps, age in group user turns.

**Tests:**
- `test/services/chat/trust_swing_derivation_test.dart` (P0#11): promise −22 + accepted +25 → fresh down on the repair-turn reply, eased/fading next; rejected → fresh for 3 prompts then fading; judge −40 fresh then eased; legacy repair point excluded; clamp edge none.
- `test/services/chat/trust_prompt_matrix_test.dart` (P1#18): long-term (−5, −1, 0, +1, +5) × short-term tier (−5, −2, −1, 0, +1, +2, +5) × swing (none, fresh down/up, fading down/up, eased): order, suppression, tail rule, platonic line, no digits.
- `test/services/chat/trust_prompt_snapshot_test.dart` + `test/fixtures/trust_prompts/*.txt` (P1#19): one snapshot per spec 4.8.5 combination, 1:1 and group speaker.
- `test/services/chat/trust_prompt_identity_test.dart` (P0#12): long-term level 0 and no swing → reply block byte-identical to Rawhide except asserted tier names; judge and repair prompts byte-identical in every state.

## Phase 5 — UI (desktop + web)

- [ ] **5.1** `bond_reads.dart`: `BondRead` for long-term trust (1:1 :71, group :85-112); group tier via `trustTierFor` (:91).
- [ ] **5.2** `bond_bars.dart` :84-90: label "Short-Term Trust"; new "Long-Term Trust" row (score, level, label, ladder progress). `group_member_card.dart:127` → `trustTierFor`.
- [ ] **5.3** `chat_realism_read.dart` (:52 group, :84 1:1): `longTermTrust` object. `chatTypes.ts:107` optional field; `ChatSidebar.tsx` (:566-569) and `ChatInsight.tsx` (:277-279): relabel + long-term row, render nothing if absent.
- [ ] **5.4** `relationship_milestones.dart`: axis `long_term_trust`.

**Tests:**
- `test/ui/trust_split_bars_widget_test.dart`: both rows for 1:1 and a group member; labels; bar fill equals tier bounds.
- Goldens: update `test/golden/widget/group_sidebar_parity_golden_test.dart` images (`character_state_1to1`, `character_state_group`, light/dark) under the owner's `update-goldens` label; new `trust_split_rows` golden (L0, L3, L−2, L7).
- web_ui: `web_ui/src/components/trustRows.test.ts` (vitest): with and without `longTermTrust`.
- `test/services/chat/trust_milestone_test.dart`: a level change writes one line; no line inside a level.

## Phase 6 — Docs and release notes

- [ ] **6.1** `docs/realism-engine.md`: Short-Term Trust in the sidebar list (:78) and the trust section (:101-111); add Long-Term Trust, drift and the breach cap in user words.
- [ ] **6.2** `docs/Rawhide.md` under "## Unreleased" (:14): the six release-note lines from spec 5.8, verbatim.

---

## Acceptance checks (ready for owner review only when all hold)

1. `flutter analyze` clean; all tests green; 500-line ratchet green; web_ui tests and typecheck green.
2. Every spec section 6 P0 item maps to a named passing test in the PR description (P0#13 is the manual A/B below).
3. `database.g.dart` diff produced by build_runner only.
4. Edited existing tests and goldens listed with reasons; labels requested from the owner, never self-applied.
5. **Tone A/B ship check (P0#13):** combos 3 and 4; fixed card + 12-turn transcript; arm A = v4 order vs arm B = v5 order; 10 replies per arm per combo on the team's default local model and one hosted model at temperature 0.8; blind 1–5 rating by a human teammate and a judge model. Pass: B mean ≥ A mean per combo and ≥ 80% of B rated ≥ 4. Table goes in the PR description.

## Manual click-through (desktop + phone/web)

1. New 1:1 chat → Short-Term Trust 0, Long-Term Trust 0 "Neutral".
2. Be kind for about 12 turns → short-term rises; long-term moves only every third judged turn.
3. Leave trust alone about 20 turns → short-term holds about 10 turns, then drops 1 per 3.
4. Break a promise → repair banner → next reply ends with the "badly shaken" line → accept the apology → following reply carries the fading line; long-term unchanged.
5. From a high long-term level, break trust hard and stay cold for 50 turns → long-term drops at most one level.
6. Swipe / regenerate the apology reply 10× → neither bar changes.
7. Restart mid-swing → same prompt (prompt inspector) and same bars.
8. Import a chat exported without stamps; regenerate 10× → long-term unchanged.
9. Export / import .fpchat; fork to group → values carried.
10. Group of two members in different trust states → each card and the web sidebar show their own rows; drift independent.
11. Delete-tail across the upgrade boundary → long-term re-seeds from that stamp.
12. Web/phone: both rows render; JSON without `longTermTrust` renders without errors.

## Upgrade check from 1.7.2 (schema 75)

1. On 1.7.2 create: 1:1 chats at trust 85, −40 and 95, one with repair armed, a group with two members (trust 70 and −20); export one .fpchat.
2. Upgrade to the branch build → opens cleanly, schema 76, no migration errors in the log.
3. Short-Term Trust equals the old value; Long-Term Trust equals old trust clamped ±99 (shown as level 0 "Neutral", seeded near level 1 for high trust); group members seed through the accessor.
4. The armed chat still shows the repair banner; the first breach after upgrade gets full cap protection **only if long-term is at level 1 or higher** (at level 0 or below there is nothing earned to protect, so no cap; seeded long-term is at most 99, which is level 0). For this check, raise long-term to level 1 or higher first, or check that no cap is set at level 0.
5. Import the 1.7.2 .fpchat → seeds from its head trust.
6. Downgrade to 1.7.2 on the same library → opens (extra columns ignored); upgrade again → no reseed, edited long-term values kept.
7. "Unreleased" notes match spec 5.8.

## Rules for the coding agent

- Base on the latest origin/Rawhide; re-check every line ref above before editing.
- One **draft** PR against Rawhide. Never merge; never mark ready without the owner; never comment on GitHub (everything goes in the PR description).
- Additive migrations only; regenerate database.g.dart with build_runner and commit the honest output.
- No legal names; public identity Sosuke Aizen / linux4life1 only.
- Do not tune constants or change template wording; the spec wins on conflict; carry spec section 7 open questions into the PR description.
- Do not edit existing tests or goldens without the owner's `approved-test-change` / `update-goldens` label.
