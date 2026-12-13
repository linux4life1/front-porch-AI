> Spec lock for the trust split. Source: PM design v5 (Dec 12, 2026), after two review rounds (hostile review and Bug Hunter). Simulation scripts named here (sim_v4*.ts, sim_v5_*.ts) are team-side models, not part of the repo. Line refs are against origin/Rawhide f5d980173. Implementation plan: docs/superpowers/plans/2026-12-12-trust-split-plan.md.

# Trust split (short-term / long-term) + ladder + two-speed drift + breach cap + tier fix + prompt assembly — BUILD-READY SPEC (v5)

Status: v5, revised after round-2 re-checks of v4 (hostile: (internal review notes, not in repo); Bug Hunter: (internal review notes, not in repo), prototype fix in tests-r2/). Code: Rawhide @ f5d980173 (origin/Rawhide re-fetched Dec 12, 2026 12:0x AM MST: still f5d980173). Read-only on the remote: nothing committed, pushed or posted. Revised after hostile's v5 review (narrow HOLD, four plan edits plus wording); see section 9, round 3. Design decisions unchanged.
Previous versions kept: DESIGN.v4.md, DESIGN.v3.md, DESIGN.v2.md, DESIGN.v1-research.md. Sims (bun): sim_v4*.ts (pacing, fade, parking), **sim_v5_cap.ts** (breach cap vs no protection vs halving), **sim_v5_swing.ts** (derived swing with the pre-repair split).

User directions this spec encodes: trust splits into short-term and long-term; all current scalars become short-term; long-term derives from the short-term tier the way bond's does; cumulative ladder floors with growing gaps (100, 250, 400 are examples, tunable list); long-term pace roughly bond's in realistic turns; short-term drifts toward neutral faster than bond's decay ("in the moment" trust); fix the trust tier mismatch; short-term is weighted above long-term in the prompt and a recent big swing dominates even more; **(Dec 12) drop the per-check halving and cap long-term loss per betrayal instead; short-term must carry the last word in the prompt.**

Legend: **[V]** verified by reading code · **[S]** simulation model of the code's rules, not the app · **[U]** not verified · **[D]** decided · **[P]** proposal awaiting the user.

**Upgrade baseline [D]:** v1.7.2 (schema 75) -> next (schema 76), from git tags and docs/release-notes.md:5.

## What changed from v4 (round-2 items mapped in section 9)
1. **Partial-map restores keep current values (Bug Hunter NEW-1, data loss).** The missing-key seed/zero rule now applies only to a **full saved state** (a map that contains `trustLevel`). Partial maps (`rejectedTurnRewindPatch` at regen_baseline.dart:156-159; `_putJudgedRegisters({...nowCadence, spatialStance})` at reprocessor.dart:236) keep current values and still write the group slot. Trust keys also move out of `captureCadenceAndFeelings` so the reprocess cadence restore never carries them (4.9).
2. **No-baseline regen no longer re-ticks (hostile MF1 residual).** The judge path stamps the trust state it is about to change (`trust_pre_judge`) into the reply's metadata; regen restores it beside the `trust_delta` revert at regen_baseline.dart:116-118. A legacy reply without the key, regenerated with no baseline, skips the trust tick once. No overlap with fix 1: the revert uses raw setters, not `restoreFromMessageState` (4.9).
3. **Broken-promise swings fire (hostile NEW-1).** The repair turn stamps `trust_pre_repair`; the derivation splits a repair point into the breach part (counted) and the recovery part (excluded, used only for easing). A broken promise now gives "badly shaken" on the reply that first reacts to it, and an accepted apology moves it to fading on the next reply (4.8.3).
4. **USER DECISION: halving dropped, per-breach cap instead.** At most one long-term level lost per armed breach; repeat breaches within 600 turns each protect one level less; the cap ends when short-term recovers to tier ≥ −1, when renewed letdowns add up to −15, or on a second breach during the episode. Simulated against hostile's hot/cold ratchet, the single −200 betrayal and sustained hostility (4.7 R4).
5. **Tone: short-term gets the last word.** Long-term clause moves **first**; the short-term behavior line follows; the swing or fading sentence is **last**. The "even if" tail fires at |tier| ≥ 1. The platonic case gets a short short-term-neutral line after the long-term clause. One real-model A/B on combos 3 and 4 is a ship check (4.8, 6).
6. **Parking wording corrected** and the residual cliff for gaps over 10 turns stated (4.5).
7. Schema 76 grows from four to **eight** NOT NULL columns (the four breach-cap fields), all additive.

## 0. Decisions applied
| # | Decision | Source |
|---|---|---|
| D1 | Ladder = cumulative floors 100, 250, 400, 575, 775, 1000, 1250 (tunable const list). | user |
| D2 | Long-term trust climbs at roughly bond's long-term pace; accrual keys off the short-term tier at check time, never the delta. | user |
| D3 | Short-term trust drifts toward neutral: 1 per 3 turns once idle for 10 turns; bond's own 1 per 10 while trust is actively changing. | user, refined v4 |
| D4 | Fix the trust tier mismatch in the same change. | user |
| D5 | Defaults for the other questions (section 7). | PM |
| D6 | Prompt: short-term weighted above long-term; a recent big swing dominates even more. v5: short-term and swing text come last. | user |
| D7 | Trust has its own long-term check counter, advanced only by the judge-apply path. | review r1 |
| D8 | Swing is derived from stamps, not stored. | review r1 |
| D9 | Repair recovery never creates or replaces a swing. | review r1 |
| D10 | **No per-check halving. Per-breach long-term loss cap** (one level per armed breach, step-down within 600 turns). | user, Dec 12 |
| D11 | Partial-map restores keep current values; full stamps use the seed/zero rule. | review r2 |

## A. Final numbers at a glance
- **Short-term trust**: today's trust, ±100, all current scalars unchanged, plus drift of 1 point toward 0 every **10** turns while a trust change happened within the last 10 turns, every **3** turns after that. Frozen while a repair window is armed.
- **Long-term trust**: signed ±1250; levels from floors **[100, 250, 400, 575, 775, 1000, 1250]**; level 0 label "Neutral".
- **Accrual**: every **3 judged turns** (own counter), by short-term tier at check time: tier ≥5 → ±21; tier 4 → ±14; tiers 2–3 → ±7; tiers −1..1 → 0. Skipped while a repair window is armed. One scale constant (1.0).
- **Breach cap**: a breach (latch arming from not-armed) at long-term level L ≥ 1 protects the floor of level L−1 against negative accrual; a breach within 600 turns of the previous one protects one level less than that one did; the episode ends at short-term tier ≥ −1, renewed letdowns totalling −15, or a second breach.
- **Short-term tier boundaries (const)**: |trust| 5, 15, 30, 50, 80, 90, 97 → tiers 1..7.
- **Swing (derived)**: measured movement ≥ 14 in one turn, with the repair turn split into breach (counted) and recovery (not counted). Fresh: age 0–2 user turns; fading 3–5; gone at 6. A down swing that has already been reacted to is eased to fading by any later accepted repair.
- **Prompt order**: [long-term clause] → [short-term behavior line] → [swing / fading sentence].
- **Schema 76**: eight `INTEGER NOT NULL` columns on sessions (4.1, 5).
- **Upgrade seed**: long-term = trust capped ±99, once, in the migration.

---
## 1. Current trust implementation (map; carried from v3, refs corrected)

### 1.1 Storage & persistence
| Layer | Where | Notes |
|---|---|---|
| Live scalar | lib/services/chat/relationship_service/relationship_scalars.dart:33 `int trustLevel = 0; // -100 to 100` ; latch :40 `bool pendingTrustRepair` | One RelationshipScalars per RelationshipService; group chats swap it per speaker. |
| 1:1 DB (per chat session) | lib/database/database.tables.core.dart:108 `trust_level INTEGER NOT NULL DEFAULT 0` ; :113 `trust_repair_pending` ; added by migrations database.migrations.early.dart:206 (v17) and :224 (v18); also in schema_repair_columns.dart:98,102 | Per **chat session**, not per character. A new chat re-seeds from the card. |
| Save / load | session_saver.dart:190,198 write; session_scalars.dart:70-82 hydrate -> RelationshipScalars.load (relationship_scalars.dart:66-93) | load() does not clamp trust (only seedFromCard clamps, :61). |
| Group chats | per-member JSON blob `groupRealismState` (database.tables.core.dart:147); keys GroupRealismKeys.trust / trustRepairPending (group_realism_keys.dart:24,36; in the runtime key sets :83,:93); accessors group_member_realism.dart:64-65, 96-97; wiring relationship_wiring.dart:57-58; swap in relationship_group_sync.dart:33 (load) / :53 (save); latch swap realism_dance.dart:233 / :243 | Each member keeps their own trust and latch. Missing key falls back to 0 (relationship_wiring.dart:57). |
| Per-message snapshot (for regen / swipe / rewind) | realism_snapshot.dart:69-70 capture `trustLevel`, `pendingTrustRepair` ; restored at relationship_rewind.dart:166-169 (note: key missing -> keeps current value, :166) | Every assistant message stamps realism_state (captured right after the pre-generation judges, realism_dance.dart:207); regen rewinds to the previous message's state (regen_baseline.dart:~153-160 restoreFromMessageState). Chat open (hydrate, session_scalars.dart:72-83) does NOT restore from the tip stamp: it loads DB columns only, so any counter without a column resets to 0 on reopen (true today for bond's turnsSinceDecayCheck; Bug Hunter proof P3). |
| Reprocess (Manual Reprocess "Feelings") | reprocessor.dart:37-38 _kJudgedRegisters, :49-57 _kJudgedMetaKeys | Replaces the judged registers + meta, not added on top. |
| Fork / import / export | session_seed.dart:200 (`trust_level`), :322 (-> `trustLevel`); group_fork.dart:197; fpchat_format.dart:58-59 (kFpchatRealismStateCoreKeys) | A new persisted scalar must be added to all of these. |
| Card / group / greeting *seed* (starting value of a **new** chat) | front_porch_extensions.dart:30; codec front_porch_extensions_codec.dart:67 (read `realism.trust_level`), :146 (write); greeting_realism_seed.dart:11,118,141,164; greeting_opening.dart:24,76,203; group_member_start.dart:35,50,62,115,166,190; web JSON realism_extensions_json.dart:99,155; group_member_seed.dart:39 (web range check -100..100; :35-38 instead copies a posted trust >100 into longTermScore, i.e. bond, when that key is missing); seeding calls session_seed.dart:91, new_chat.dart:88, walk_back.dart:63, chat_entry.dart:200, greeting_picker.dart:144,172,299 | ~20 files carry a trust seed. Cards store trust_level in their V2 extension. |
| Group baseline legacy default | realism_restores.dart:56,66 default `trust: 50` | Legacy path; I did not trace its consumers [U]. |

### 1.2 Range, clamps
- Live range **-100..+100**: applyTrustDelta clamp relationship_dynamics.dart:65; seed clamp relationship_scalars.dart:61; revert clamp :139; regen revert clamp regen_baseline.dart:117; web seed validation group_member_seed.dart:39. Test: relationship_clamp_and_speaker_roundtrip_test.dart:147-179 ("trust and bond do NOT share a scale").
- Judge delta clamp **kMinTrustDelta = -200, kMaxTrustDelta = +50** (realism_prompt_builder.dart:24-25); applied at realism_eval_support.dart:255; also enforced by the verifier (realism_director_rules.dart:79). Note a single -200 delta is enough to take +100 to -100 in one turn.

### 1.3 Every event that changes trust (all go through `RelationshipDynamics.applyTrustDelta` relationship_dynamics.dart:61-78, surfaced as RelationshipService.applyTrustDelta relationship_service.dart:221)
| # | Source | Where | Magnitude |
|---|---|---|---|
| 1 | Per-turn relationship judge (3-call and one-shot modes) `trust_delta` | realism_eval_support.dart:253-259; prompt rubric realism_prompt_fragments.dart:90-111 | -200..+50. Rubric: +1..+5 small deposits, +10..+20 hard-to-fake, +30..+50 extraordinary; -2..-5 letdowns, -30 and beyond for deception/betrayal; ordinary turns 0. Only the user's behavior moves it. |
| 2 | User keeps a promise | promise_debt_service.dart:94 (kKeptUserTrust) applied promise_ledger_applier.dart:133 | **+12** (and +6 bond, :95) |
| 3 | User breaks a promise | promise_debt_service.dart:96 (kBrokenUserTrust) applied promise_ledger_applier.dart:136 | **-22** (-10 bond, :97); arms the repair window by itself |
| 4 | Manual "mark kept/broken" in Journal | journal_promises_tab.dart:89-101 -> chat.resolvePromiseManually -> promise_debt_service resolveManually (:331); snackbar says trust and bond updated; I did not trace that it reaches the same applier [U] | same as 2 / 3 |
| 5 | Trust-repair judge | realism_judges.dart:81-138, applied :119-121 | **0..+60** (clamp :115) |
| 6 | Regen / swipe revert | regen_baseline.dart:116-118 (subtract the stored trust_delta) then restoreFromMessageState overwrites from the previous snapshot (:153-160) | undo, not new trust |
| 7 | Card/greeting/group/seed or reprocess | seedFromCard relationship_scalars.dart:58-64; reprocess reprocessor.dart | set, not delta |
| — | **Character's own actions** | by design never move trust (rubric :108-109; docs/realism-engine.md:105) | 0 |
| — | **Decay / time / long skips** | none. LongSkipSettle explicitly leaves trust alone (long_skip_settle.dart:8-9) | — |

### 1.4 How trust feeds prompts
- Judge prompts: standingContext prints `trust "<tier>" (<level>/100)` (realism_prompt_builder.dart:74-96; call sites realism_eval_calls.dart:60-61,145-146,287-288; realism_eval_one_shot.dart:60-61).
- Reply prompt, "trust behavior" injection: relationship_injection.dart:154-192 — tier 0 = nothing; <=-5 deeply distrustful; <=-3 slow to open; <=-1 arm's length; 1..2 benefit of the doubt; 3..4 genuinely trusts; 5 "rarely-given level". Group speakers use calculateTier(getGroupInt(id,'trust')) (:63).
- Bond sentence mentions trust only when trust tier == 0 and long bond neutral (relationship_injection.dart:100-105).
- Other readers of the number: mood ring weight (mood_atmosphere.dart:33-34,107 heavy >= 40, broken < -10; web twin moodAtmosphere.ts:48-49,87-88); journal "event" detection |trust_delta| >= 12 (journal_physics.dart:57,192-194; journal_prompt.dart:186,194); Our Story milestone on tier crossing (relationship_milestones.dart:40-45,63-65; fired relationship_dynamics.dart:73-77).

### 1.5 UI surfaces
- Desktop sidebar Character State: Trust row bond_bars.dart:81-95 (label 'Trust', tooltip "Paranoia vs absolute faith"); data bond_reads.dart:71 (host) and :85-113 (group member); row widget realism_progress_row.dart (generic tooltip :69-70); header summary character_state_group.dart:96,102.
- Chips under replies: message_bubble.realism.dart:49-57,97,277-287 ("Trust: +N" / "Trust unchanged"); call overlay chip call_realism_strip.dart:40-46. **No chip for trust-repair recovery** (only metadata keys trust_repair_*; used by journal_physics.dart:194).
- Repair banner above the input: chat_page.input.dart:121-137 ("Trust is on the line — your next message is your only chance to explain yourself.").
- Processing overlay pill 'Trust': realism_processing_overlay.dart:72,79.
- Web/phone: relay JSON chat_realism_read.dart:52 (group member) and :84 (host) -> `trust: {level, tier, percent}` ; TS type web_ui/src/components/chatTypes.ts:107; render ChatSidebar.tsx:565-569, ChatInsight.tsx:276-279 (StatBar.tsx), chips ChipsRow.tsx:44.
- Card editor / creator / group wizard / greeting seed form: trust-level seed sliders (create_character_draft.dart:64,130; edit_character_realism_section.dart:94-95; web GreetingSeedForm.tsx:139-145 etc.).
- Docs: docs/realism-engine.md:101-111.

### 1.6 Tests touching trust (existing)
relationship_service_test.dart:114-203 (tier fn, applyTrustDelta clamp/latch/crossing); relationship_clamp_and_speaker_roundtrip_test.dart:115-340 (clamps, group per-speaker roundtrip); trust_repair_regen_latch_test.dart (latch rides realism_state; regen shares judge dispatch); trust_delta_survive_test.dart (trust survives stamp/rehydrate/regen/swipe); trust_reason_quoted_test.dart; promise_debt_service_test.dart; session_scalar_parity_test.dart; fpchat_stamp_keys_test.dart + fpchat_format_test.dart (key sets); journal_physics_test.dart; milestone_feed_test.dart; prompt_injection_test.dart; realism_prompt_builder_test.dart; regen_rewind_cadence_and_feelings_test.dart; goldens group_sidebar_parity_golden_test.dart:82,147,193 and leaf_widgets_ii_golden_test.dart:66 (trust 40). Web: groupDraft.test.ts, profileApi.test.ts, traitKit.test.ts, e2e journeys.spec.ts / studio-world.spec.ts (trust appears as seed data). I did not run the suites.

---

## 2. Bond — the reference pattern (exact numbers)

- **Short-term bond** `affectionScore` range -300..+300 (relationship_dynamics.dart:46). Changed by judge `relationship_delta` clamped **-15..+15** (realism_prompt_builder.dart:22-23; applied realism_eval_support.dart:247-249), promises (+6/-10, +/-char variants), and decay.
- **Decay** (short-term only): every 10th call to applyShortTermDecay, -1 toward 0 (relationship_dynamics.dart:119-185); per-speaker counter in groups (relationship_dynamics.dart:121-136); called from realism_restores.dart:162.
- **Tier ladder** (bondTierFor, relationship_tiers.dart:210-223): |score| <5:0, <15:1, <30:2, <50:3, <80:4, <120:5, <160:6, <200:7, <250:8, <300:9, 300:10 (sign mirrored). So thresholds **5, 15, 30, 50, 80, 120, 160, 200, 250, 300** — gaps 5,10,15,20,30,40,40,40,50,50 (growing, then plateau). Progress bar per tier: bondScaleBase/Target (relationship_tiers.dart:20-49) — bar fills *within the current tier segment*, tier name from bondTierFor; bond's bar segments and tier boundaries **agree** (unlike trust).
- **Long-term bond** `longTermScore` -300..+300, same ladder function, but **different label set** (longTermTierLabel :124-171, e.g. 'Deeply Attached', 'Life Partner', 'Soulmate / Devoted').
- **Derivation formula** (relationship_dynamics.dart:80-117; counter bumped :35, trigger :37-39): every **kLongTermCheckEvery = 3** calls of applyScoreDelta (kLongTermCheckEvery at relationship_service.dart:28; counter turnsSinceLongTermCheck bumped at relationship_dynamics.dart:35), long-term grows by the **short-term TIER at that moment** (not the score, not the deltas):
  - tier >= 7: **+3**; >= 4: **+2**; >= 2: **+1**; tier in -1..1: 0; <= -2: **-1**; <= -4: **-2**; <= -7: **-3**; clamp +/-300. Then the counter resets.
  - The check runs *before* the current call's delta is applied (:37-41; confirmed by relationship_service_test.dart:144-147 and long_term_cadence_test.dart:17-33).
  - Long-term is **never recomputed from history** (long_term_cadence_test.dart:3-4, :40-51, maintainer 2026-08-15).
  - Practical speed: max +3 per 3 calls = 1 pt/turn -> top (300) in >= 300 turns; at +2/check, tier-5 boundary (80) takes ~120 turns.
- **Levels up/down**: purely derived from the score (stored longTermTier is a cache, rederived on load: relationship_scalars.dart:91-92). No hysteresis, no floors, no protection beyond the slow rate. Tier crossings plant "Our Story" journal moments (axis 'long_term', relationship_milestones.dart:46-55; fired :114-116).
- **Persistence**: sessions.long_term_score / long_term_tier / turns_since_long_term_check (v16 migrations, early.dart:188-196; defaults 0 — existing chats got 0 and were *not* backfilled); group keys longTermScore/longTermTier/turnsSinceLongTermCheck; a group member with no stored long-term **falls back to their short-term bond** (relationship_clamp...test.dart:324-331; getGroupLongTermScore(defaultValue: aff) relationship_group_sync.dart:32).
- **UI**: Short-Term Bond + Long-Term Bond rows (bond_bars.dart:51-80), data bond_reads.dart:56-70 / 91-106; web `longTerm: {score, tier, percent}` chat_realism_read.dart:51,83.
- **Prompt**: only long-term *tier* drives the "bond sentence" (relationship_injection.dart:74-107); short-term tier drives the "tension" sentence (:109-143).
- **Tests**: long_term_cadence_test.dart, relationship_service_test.dart:205-260 (long-term crossings), regen_rewind_cadence_and_feelings_test.dart.

Pattern to copy: *long-term = slow integral of the short-term tier on a shared 3-call cadence; stateless w.r.t. deltas (so regen is safe if counters + scalar are snapshotted); derived tier; same ladder function; separate label set*.

---

## 3. Trust recovery mechanic (exact)

1. **Arm.** In applyTrustDelta, any single applied delta **<= -20** sets pendingTrustRepair = true (relationship_dynamics.dart:69-72). Sources that can arm: judge delta (#1), promise broken -22 (#3), manual broken. The delta is the *applied delta* after the judge clamp but **before** the +/-100 clamp, so a -20 delta at trust -95 still arms it though trust only moved 5. Re-arming while armed is idempotent. There is no cooldown, no cap on how often it can arm, no memory of the pre-drop value.
2. **Visible.** Banner above the input while armed (chat_page.input.dart:121-137). Persisted per session (trust_repair_pending), per group member (trustRepairPending), and in each message snapshot (realism_snapshot.dart:70; restore relationship_rewind.dart:167-169; absent key does not clear a live latch — trust_repair_regen_latch_test.dart:56-64).
3. **Consume.** At the *next* pre-generation judge dispatch (realism_judges.dart:148-166) the latch is cleared **before** the judge runs (:155), then _evaluateTrustRepairCall(lastUserMessageText) (:81-138). If the LLM call returns null/throws, the window is lost (latch already cleared; :109 returns, :135-137 catches) — no retry. Applies in 1:1 and per-speaker in groups (dance loadIntoScalars realism_dance.dart:231-235).
4. **Judge.** One LLM call with persona + last ~10 messages + the user's text; asked for `trust_recovery` **0..60**, verdict accepted/partial/rejected, reason (:88-104). Guidance in prompt: paranoid/skeptical 0-20, forgiving/naive 30-60, never 60 unless perfectly resolved. Parsed and clamped 0..60 (:115).
5. **Apply.** `applyTrustDelta(recovery)` if > 0 (:119-121) — so recovery runs through the same clamp (+100), tier-crossing milestone and notify path as any delta. Metadata trust_repair_verdict / _recovery / _reason are stored on the message (:126-131) and used by the journal (journal_physics.dart:194; journal_prompt.dart:194). No chip is drawn for the recovery.
6. **That turn's other evals.** On a repair turn the *relationship* judge is **skipped** (_fireTrustRepairRemainingEvals runs only emotion + narrative, realism_judges.dart:182-187) so the turn produces **no bond_delta and no ordinary trust_delta**. Recovery is not tied to how much was lost: a -20 breach can be answered by +60 (net +40). A bad apology = 0 and the window is gone.
7. **Interaction with decay:** none (trust has none). **With bond:** none directly — recovery never touches bond; the breach that armed it may (promise broken: -10 bond). Bond's own long-term check can tick during that turn only if some other applyScoreDelta fires.
8. **Regen/swipe of the repair turn:** the latch + trust come back from the previous message snapshot (relationship_rewind.dart:166-169) and 1:1 regen shares the dispatch (trust_repair_regen_latch_test.dart). Regen revert only subtracts trust_delta, not trust_repair_recovery (regen_baseline.dart:110,116-117) — harmless because the snapshot restore overwrites trustLevel right after (:153-160). [V by reading; not run]
9. **Docs vs code:** docs/realism-engine.md:109 says "a meaningful chunk of what was lost" — the code allows more than was lost (item 6). Product call whether to cap (Q4).
10. **Untested:** recovery arithmetic, judge parse, null-response loss of window (see 0.4).

---


---


## 4. Final design

### 4.1 Data model [D]
- **Short-term trust** = today's `trustLevel` (±100). Same field, column `trust_level`, group key `trust`. Every source in 1.3 keeps writing here through `applyTrustDelta` with identical clamps, latch, chips and milestones.
- **Long-term trust** = `longTermTrust` (±1250). Column `long_term_trust_score`; group key `longTermTrust` (read through one accessor, 4.9).
- **Trust counters** (ints ≥ 0): `turnsSinceTrustCheck` (accrual, 4.3), `turnsSinceTrustDecayCheck` (drift, 4.5), `turnsSinceTrustChange` (turns since short-term last moved by an applied delta, saturates at 99).
- **Breach-cap fields** (4.7 R4): `trustCapLevel` (0 = no active episode, else the protected level p ≥ 1), `trustBreachLevel` (p computed at the last breach; may be ≤ 0), `turnsSinceTrustBreach` (saturates at 999; default 999 = "long ago"), `trustCapHostility` (≤ 0; sum of non-breach negative deltas during the episode).
- **Group default for the breach clock:** a group slot written before the upgrade has no `turnsSinceTrustBreach` key, and the generic group counter reader defaults to 0 (`getGroupCounter`, relationship_wiring.dart:73-74; `intOr`, group_realism_store.dart:135-138). The breach clock is therefore read through a dedicated getter with `defaultValue: 999` (plan 2.11), on group load (`relationship_group_sync.dart`), on the group restore slot write and in the group drift hook, so a pre-upgrade member reads "long ago" and its first breach after the upgrade gets full protection. The other seven keys default to 0.
- **Swing**: nothing stored. Derived from stamps (4.8.3).
- **Reply metadata keys (not state)**: `trust_pre_judge` (map of the trust fields the judge path may change, plus short-term `trustLevel` and the repair latch `pendingTrustRepair`, written before the judge path changes them, and written the same way at the start of a repair turn before the latch is consumed; 4.9), `trust_pre_repair` (short-term trust just before a repair recovery is applied; 4.8.3).
- **Constants** in new `trust_ladder.dart`: `kLongTermTrustFloors`, `kLongTermTrustRates` (7/14/21), `kLongTermTrustScale` (1.0), `kTrustCheckEvery` = 3, `kTrustDriftIdleEvery` = 3, `kTrustDriftActiveEvery` = 10, `kTrustActiveWindow` = 10, `kTrustTierBounds` (const), `kTrustSwingMeasured` = 14, `kTrustSwingFreshMax` = 2, `kTrustSwingWindow` = 6, `kTrustBreachWindow` = 600, `kTrustCapHostility` = 15.
- **The seed rule (one definition):** `seedLongTermTrust(t) = clamp(t, −99, 99)`. Applied only (a) once, in the v76 migration; (b) when restoring a **full** stamp (contains `trustLevel`) with no `longTermTrust` key, from that stamp's own `trustLevel`; (c) when importing a .fpchat head with no long-term key, from the head's trust; (d) when a group slot has no `longTermTrust` key, from that slot's trust. **Never on ordinary load, never from a partial map.** Everything created after the upgrade writes an explicit 0 (4.9).

### 4.2 Ladder (cumulative floors) [D1]
```
const List<int> kLongTermTrustFloors = [100, 250, 400, 575, 775, 1000, 1250]; // level 1..7
level(score)    = count of floors <= |score|, signed          // -7..+7
progress(score) = (|score| - floor[level]) / (floor[level+1] - floor[level])   // level 0 uses floor 0 -> 100
clamp score to ±1250 (top = last floor)
```
Gaps 100, 150, 150, 175, 200, 225, 250 — never shrinking. Long-term trust has its **own label set**: level 0 **Neutral** (v3 had no level-0 label); +1 Familiar · +2 Reliable · +3 Trusted · +4 Confidant · +5 Deeply Trusted · +6 Unshakeable · +7 Blind Trust; negative mirror: −1 Doubted · −2 Questioned · −3 Unreliable · −4 Let Down · −5 Betrayed · −6 Deeply Betrayed · −7 Irredeemable. Wording is cosmetic. Upgraders who used to see "Blind Trust" on the single bar now see short-term "Blind Trust" and long-term "Neutral" with progress toward 100 (release note, section 5).

### 4.3 Long-term accrual — keyed off the short-term tier at check time [D2, D7]

**Its own counter, advanced only by the judge.** Hook: new `RelationshipService.noteJudgedTrustTurn()`, called once per judged turn from `parseAndApplyRelationshipDeltas` (lib/services/chat/realism_evals/realism_eval_support.dart:246-259, used by the 3-call and one-shot modes), after the bond delta is applied and **before** this turn's trust delta is applied (the same "check before the delta" order bond uses, relationship_service_test.dart:144-147). It ticks only when the judge returned `relationship_delta` or `trust_delta` (the same condition under which bond's counter ticks today).
```
noteJudgedTrustTurn():
  turnsSinceTrustCheck++
  if (turnsSinceTrustCheck < kTrustCheckEvery) return
  turnsSinceTrustCheck = 0
  if (trustCapLevel >= 1 && trustTierFor(trustLevel) >= -1) endCapEpisode()       // short-term recovered
  if (pendingTrustRepair) return                    // a breach awaiting its apology is not also eroded
  t    = trustTierFor(trustLevel)                   // short-term trust at check time (4.6)
  rate = |t| >= 5 ? 21 : |t| >= 4 ? 14 : |t| >= 2 ? 7 : 0
  step = sign(t) * round(rate * kLongTermTrustScale)
  next = clamp(longTermTrust + step, -1250, 1250)
  if (step < 0 && trustCapLevel >= 1) next = max(next, floorOf(trustCapLevel - 1))   // per-breach cap, 4.7 R4
  longTermTrust = next
```
What does **not** tick it (each was a double-count route in v3, hostile M1 / Bug Hunter MF2):
- Regen / swipe bond revert (`applyScoreDelta(-bondDelta)`, regen_baseline.dart:113-115). That call still ticks **bond's** shared counter as it does today (a latent bond issue, not changed here, see section 7 item 6); trust never reads that counter.
- Trust revert (`setTrustLevelForRevert`, regen_baseline.dart:116-118, a raw setter), promise deltas (automatic or manual Journal resolve, promise_ledger_applier.dart:131-138), the repair turn (relationship judge skipped, realism_judges.dart:182-187), drift, and any restore.
- **No baseline stamp** (realism off earlier, imported chat): v4 left the original tick applied. v5 stamps `trust_pre_judge` and undoes it on regen (4.9).
- The counter and long-term value are in the message stamp (4.9), so a regen replays the original judge call from the restored (counter, long-term) pair and lands on the same result. A swipe repeated N times gives the same long-term as one swipe.

**Greeting baseline counts as a judged tick (documented, not changed):** the post-greeting baseline eval and the retroactive scan run the relationship judge (`evaluateRelationshipCall`, greeting_baseline.dart:89 and :148), which reaches `parseAndApplyRelationshipDeltas` (realism_eval_calls.dart:112). So a new chat's greeting adds one tick before the first user turn, and the first accrual can fire one user turn earlier than "every 3rd user turn" suggests. Accepted as-is [V by code read].
**Tier, not delta:** a single +50, +12 or +60 changes short-term only. Long-term moves at most ±21 per 3 judged turns and only from the tier short-term sits in when the check fires.
**Why 7/14/21:** retuned in v3 for faster drift; with v4's two-speed drift the same rates track bond within 0–20% on L1 (4.4).
**One multiplier:** `kLongTermTrustScale` (default 1.0) scales both signs. v3's separate positive and negative multipliers are cut.

### 4.4 Turn-count comparison — bond long-term vs trust long-term [S]

Model (sim_v4.ts): each turn = drift/decay first (bond −1 toward 0 every 10th turn; trust per 4.5), then trust's long-term check every 3rd judged turn using the short-term tier before this turn's delta (bond: every 3rd applyScoreDelta call, same order), then the turn's event. Trust and bond receive the **same event stream** (promise events give bond +6/−10 as in the code); that is a modeling assumption [U]. A turn with no event is a judged turn with delta 0 (the rubric's "ordinary turns 0"). Profiles include zero-score turns, promise turns and repair turns. "Never" = not within 900 turns.

Turns until long-term reaches: bond 15 / 30 / 50 / 300; trust L1 100 / L2 250 / L3 400 / L7 1250.
| Profile | Bond 15 / 30 / 50 / 300 | v3 trust L1 / L2 / L3 / L7 | **v4 trust L1 / L2 / L3 / L7** |
|---|---|---|---|
| DENSE +1 every turn | 57 / 81 / 111 / 384 | 66 / 102 / 132 / 252 | **57 / 90 / 111 / 231** |
| DENSE +2 every turn | 39 / 60 / 90 / 339 | 42 / 66 / 87 / 210 | **39 / 60 / 84 / 204** |
| DENSE +3 every turn | 33 / 54 / 75 / 324 | 33 / 54 / 78 / 198 | **30 / 51 / 75 / 195** |
| DENSE +5 every turn | 30 / 45 / 66 / 315 | 27 / 48 / 69 / 189 | **24 / 45 / 69 / 189** |
| +2/turn + kept promise +12 every 25 | 38 / 58 / 84 / 326 | 39 / 63 / 84 / 204 | **39 / 60 / 81 / 201** |
| SPARSE +1 every 3 (0 otherwise) | 108 / 153 / 213 / 588 | never | **108 / 171 / 225 / 384** |
| SPARSE +1 every 6 | 264 / 309 / 369 / never | never | **258 / 321 / 387 / 744** |
| SPARSE +2 every 6 | 111 / 156 / 216 / 591 | never | **108 / 171 / 225 / 387** |
| SPARSE +3 every 5 | 75 / 111 / 141 / 450 | 102 / 165 / 210 / 360 | **75 / 120 / 153 / 276** |
| SPARSE +5 every 10 | 84 / 129 / 159 / 489 | 129 / 192 / 258 / 459 | **84 / 138 / 171 / 303** |
| SPARSE +2 every 4, −3 every 20 (letdowns) | 129 / 174 / 234 / 651 | never | **129 / 192 / 258 / 471** |
| SPARSE +1 every 6 + kept promise +12 every 30 | 111 / 154 / 212 / 578 | 120 / 183 / 246 / 420 | **90 / 138 / 171 / 300** |
| SPARSE mix: +2/5, promise +12/30, +15/40, −3/15 | 82 / 108 / 138 / 436 | 84 / 126 / 159 / 285 | **78 / 111 / 135 / 258** |
| REPAIR +2/4 with breach −22 + apology +25 every 60 | 89 / 133 / 192 / 576 | 125 / 189 / 256 / 439 | **82 / 134 / 167 / 298** |
| REPAIR +1/6 with breach −22 + apology +25 every 80 | never | never | **206 / 270 / 337 / 598** (the apology is itself a +25 deposit; bond has no equivalent) |
| +15 only every 20 (zero otherwise) | 75 / 99 / 129 / 423 | 84 / 135 / 168 / 297 | **75 / 120 / 153 / 276** |

Reading:
- **v3 had a cliff:** 5 of the 10 sparse and repair rows were "never"; v4 puts L1 within about −20% to +10% of bond's 15 on every row bond can reach, and L2/L3 between 15% earlier and 15% later.
- **The cliff did not vanish, it moved to bond's.** An earner gaining under 0.1 point per turn (for example +1 every 10 turns) cannot grow bond or trust; both show "never". Spacing grid (sim_v4b.ts): +1 every 8 turns → bond L1 630, trust 606; +2 every 10 → bond 186, trust 186; +1 every 10 or 12 → never for both.
- **Top of the ladder is faster than bond's top** (trust L7 at 189–471 turns vs bond's 300 at 315–651 on the rows where bond gets there; on two rows bond never gets there within 900 turns and trust does, at 598 and 744). Trust's top rate (21 per 3 turns on a 1250 ladder) is simply larger than bond's (3 per 3 turns on 300). Open question 3 (raise the last floors if you want it slower).
- Big events barely change the pace (+12 and +15 rows differ by ≤ 6 turns), because accrual depends on the tier.
- Caveat: gain profiles come from the prompt rubric, not measured model output [U].

**Why not the other two fixes hostile named [S, first runs of sim_v4.ts]:** turns to L1 / L2 / L3 (and average short-term):
| Profile | Bond | Flat 1/3 (v3) | Dead zone: no drift while \|trust\| ≤ 10 | Pause drift 3 turns after any change | Pause 5 turns | **Two-speed (v4)** |
|---|---|---|---|---|---|---|
| +1 every 3 | 108 / 153 / 213 | never | never | 90 / 153 / 186 (avg 83) | 90 / 153 / 186 (83) | **108 / 171 / 225 (76)** |
| +2 every 6 | 111 / 156 / 216 | never | never | 132 / 195 / 261 (67) | 93 / 153 / 186 (83) | **108 / 171 / 225 (76)** |
| +2 every 4, −3 every 20 | 129 / 174 / 234 | never | never | 96 / 159 / 210 (78) | 96 / 159 / 210 (78) | **129 / 192 / 258 (64)** |
| +3 every 5 | 75 / 111 / 141 | 102 / 165 / 210 | 81 / 144 / 189 | 69 / 108 / 141 | 69 / 108 / 141 | **75 / 120 / 153** |
| +5 every 10 | 84 / 129 / 159 | 129 / 192 / 258 | 87 / 150 / 216 | 93 / 156 / 192 | 84 / 138 / 171 | **84 / 138 / 171** |
- **A drift baseline below 15 (dead zone) cannot work:** accrual only starts at |trust| ≥ 15 (tier 2), and the cliff is crossing 15. A baseline below 15 never lifts a sparse earner over it.
- **A pause after any change works for growth but breaks the user's requirement:** with a pause of P turns, any earner with events closer than P+3 turns apart never drifts at all, which is slower than bond's 1 per 10. Those chats pin at about 83 average short-term and run ahead of bond.
- **Two-speed keeps drift at bond's cadence while trust is being moved and 3.3× bond's once the conversation goes quiet,** so no regime is slower than bond and every earner bond can grow, trust can. Matching bond's cliff is the justification for the active rate being exactly 1 per 10 (sensitivity below).

### 4.5 Short-term trust drift toward neutral — two-speed [D3, revised]

**Bond's actual decay rule [V]** (`applyShortTermDecay`, relationship_dynamics.dart:119-185): counter `turnsSinceDecayCheck` (relationship_scalars.dart:31; per speaker in groups, the counter read and written through `getGroupCounter`/`setGroupCounter` at relationship_dynamics.dart:121-136, group key group_realism_keys.dart:35,92); each call counter++; if < 10 return; else reset to 0 and move short-term bond **1 point toward 0**, clamp ±300 (group branch writes the member's slot directly through `decaySpeakerId`, :139-147; 1:1 branch :173-181). Called once per turn from `applyMoodDecay` (realism_restores.dart:161-162): 1:1 send (send_handoff.dart:121-123), regen (regen_replay.dart:84), reprocess (reprocessor.dart:196), group per upcoming speaker (realism_dance.dart:141).

**Chosen rule [P, user sign-off needed, question 1]:**
```
applyShortTermTrustDrift():                 // new, called from applyMoodDecay() right after applyShortTermDecay()
  slot = group ? member slot of decaySpeakerId : scalars        // read AND write the stored slot in groups (below)
  if (slot.pendingTrustRepair) return                            // frozen: counters do not advance
  slot.turnsSinceTrustChange = min(slot.turnsSinceTrustChange + 1, 99)
  slot.turnsSinceTrustDecayCheck++
  every = slot.turnsSinceTrustChange <= kTrustActiveWindow (10) ? kTrustDriftActiveEvery (10) : kTrustDriftIdleEvery (3)
  if (slot.turnsSinceTrustDecayCheck < every) return
  slot.turnsSinceTrustDecayCheck = 0
  slot.trustLevel -= sign(slot.trustLevel)                       // 1 toward 0; 0 stays 0; never leaves ±100
applyTrustDelta():  after the clamp, if trustLevel actually changed: turnsSinceTrustChange = 0
```
- **Faster than bond, honestly stated:** once 10 turns pass with no trust movement, drift runs at **1 per 3 turns = 3.3× bond**. While trust is being moved (any applied judge, promise or repair delta within the last 10 turns) drift runs at bond's own **1 per 10**. It is never slower than bond. If you want it strictly faster even while active, the cost is the cliff coming back (sensitivity, sim_v4c.ts: active rate 1 per 8 → +1 every 8 turns never builds, bond 630; active rate 1 per 6 → +1 every 6 never builds, bond 264). Question 1.
- Drift bypasses `applyTrustDelta`: it never arms repair, plants a milestone, writes a chip, counts as a judge application, or resets `turnsSinceTrustChange`. Notifies only on change. Long-term trust never drifts.
- **Repair window: paused,** counters frozen, as v3. The pause ends when the latch is consumed on the next user turn.
- Drift hook also advances `turnsSinceTrustBreach` by 1 every turn, before the latch check (4.7 R4).
- Existing chats: drift starts on the first turn after upgrade, in "active" mode for the first 10 turns (the new change counter starts at 0). A chat at 95 takes 25 ordinary turns to fall below 90 and 55 to fall below 80 (v3: 18 and 48) [S, sim_v4d.ts]. Question 4.

**Fade with no other events** [S, sim_v4c.ts] (turns until short-term reaches 0, counters at 0 when the last event lands; v3 flat 1/3 in brackets): +15 → **52** (45); +50 → **157** (150); +60 → **187** (180); −20 → **67** (60); −60 → **187** (180). Values at turn 10 / 15 / 30 / 45:
| Start | t10 | t15 | t30 | t45 |
|---|---|---|---|---|
| +15 | 14 | 13 | 8 | 3 |
| +50 | 49 | 48 | 43 | 38 |
| +60 | 59 | 58 | 53 | 48 |
| −20 | −19 | −18 | −13 | −8 |
| −60 | −59 | −58 | −53 | −48 |
Earned jumps still linger: +50 is 48 after 15 turns, a −60 breach is −53 after 30.

**Groups (Bug Hunter MF1, executed proof) [V]:** in the group dance path `applyMoodDecay()` runs at realism_dance.dart:141, **before** the speaker's scalars are loaded at :144-147 (`stampPreTurn` or `loadIntoScalars`), and the load overwrites any scalar change made at :141. Manual Reprocess has the same order (reprocessor.dart:196 then :197). Bond decay survives only because its group branch writes the member slot directly (relationship_dynamics.dart:139-147). Therefore:
1. Trust drift in a group reads and writes the **speaker's stored slot** for `decaySpeakerId`: `getGroupTrustLevel`/`setGroupTrustLevel` for the value and `getGroupCounter`/`setGroupCounter` for `turnsSinceTrustDecayCheck` and `turnsSinceTrustChange`. It never touches the live scalars `_s`.
2. The pause reads that member's stored latch through a **new `getGroupTrustRepairPending(id)` callback** on RelationshipService (wiring: `slots()[id]?.trustRepairPending ?? false`, beside relationship_wiring.dart:57-58). It must not read `_s.pendingTrustRepair`: on try-again the bySpeaker stamp exists, the load at :140 is skipped (send_handoff.dart:173) and `_s` holds the last member restored by try_again.dart:112-123.
3. The long-term accrual and `turnsSinceTrustChange` reset run in the judge path, after `loadIntoScalars`, on `_s`, and are saved by `saveScalarsIntoGroup` (realism_dance.dart:231-246) like every other scalar. Swapped keys are added to relationship_group_sync.dart:33-64.
4. The swing needs no write path (it is derived, 4.8.3), which removes the second half of MF1.
5. Acceptance: a group integration test like Bug Hunter's group_hook_probe_test.dart (Flora and Ben): after 3 real Flora turns Flora's slot drift counter advanced, the other member is unchanged; with a stored latch on one member only, only that member is paused. This path currently has no test and the existing probe is the template.

**Restore paths** (mirror bond's cadence): see the restore matrix, 4.9.

**Farming and drain bounds [S, sim_v4c.ts]** (chat parked at a value, no further events; long-term starts at 0, drain rows at +150):
| Start | v3: accrual stops / long-term ends | **v4** |
|---|---|---|
| parked +100 | turn 255 / 1085 (L6) | **turn 264 / 1148 (L6)** |
| parked +80 | turn 195 / 665 (L4) | **turn 204 / 728 (L4)** |
| parked +50 | turn 105 / 245 (L1) | **turn 114 / 287 (L2)** |
| parked +30 | turn 45 / 105 (L1) | **turn 54 / 126 (L1)** |
| drain from −100 | turn 255 / −935 (L−5) | **turn 264 / −998 (L−5)** |
| drain from −60 | turn 135 / −235 (L−1) | **turn 144 / −277 (L−2)** |
| drain from −20 | turn 15 / 115 (L1) | **turn 24 / 94 (L0)** |
- **Parking with no events** is bounded (table above: ~L6 at +100, L2 at +50; two-speed adds about 9 turns of accrual at the start). **Parking with tiny nudges is not bounded:** any applied change resets the 10-turn window, so a chat parked at +80 that gets a +1 judge nudge every 10 turns holds short-term at 80 and reaches L7 at turn 186 (every 13 turns: turn 264); parked at +50 with a nudge every 10 turns: L7 at turn 282 (hostile r2 sim). That is the same effort an honest sparse earner gives, and blocking it (a minimum change of ≥ 2 to reset the window) brings back the +1-earner cliff. v5 accepts it and says so (question 3). Idle chats do not move: drift and accrual tick only on a turn.
- **Residual cliff for gaps over 10 turns:** "tracks bond" holds only while events come at most 10 turns apart. Beyond that, idle drift (1 per 3) outpaces the gains: +2 every 12 turns reaches L1 at 522 (bond 258); +3 every 15 at 606 (bond 192); +5 every 20 at 402 (bond 144) [S, sim_v4b.ts; hostile's model gives 546 and 393]. +1 every 10 never builds, and neither does bond. Accepted as the cost of "faster than bond when idle".


### 4.6 Trust tier fix [D4] (unchanged from v3)

Today [V]: trust tier = `RelationshipTiers.bondTierFor(trustLevel)` (relationship_service.dart:125; group member bond_reads.dart:91; relationship_injection.dart:63 uses `calculateTier`; group_member_card.dart:127). On ±100 that yields tiers −5..+5 only, so labels 6 "Implicit Trust" and 7 "Blind Trust" (relationship_tiers.dart:175-178) and −6 "Distrustful", −7 "Paranoid" (:201-204) are unreachable. Bar segments are 0/10/25/45/70/100 (relationship_tiers.dart:58-73) while tier names change at 5/15/30/50/80.

New [D]:
```
const List<int> kTrustTierBounds = [5, 15, 30, 50, 80, 90, 97];   // |trust| at which tier 1..7 begins
int trustTierFor(int s) { a = |s|; t = count of bounds <= a; return s < 0 ? -t : t; }
bar segment for |s|: base = greatest boundary <= |s| (0 if none); target = least boundary > |s| (100 if none)
```
- Tiers 0-5 keep today's boundaries exactly, so no chat with |trust| ≤ 89 changes tier name.
- Tier 6 = 90..96, tier 7 = 97..100 (mirrored for negatives). Boundaries chosen so the top tiers are reachable but rare.
- The bar's segments become the tier segments, so the fill and the "value/target" text (realism_progress_row.dart:84) agree with the tier name. Bond's bar already works this way.
- Replace every trust use of the bond tier function with `trustTierFor`: relationship_service.dart:125, 167 (`trustTierNameForLevel`); bond_reads.dart:91; relationship_injection.dart:63; group_member_card.dart:127 (widget appears only in tests, not in production UI [V grep]). Do **not** change bond's use of `bondTierFor`.
- Prompt text: the trust behavior injection branches on tier ≤ −5, ≤ −3, ≤ −1, ≤ 2, ≤ 4, else (relationship_injection.dart:161-186). Tiers 6-7 fall in "else", and −6/−7 fall in "≤ −5", so **no prompt wording changes**; only the tier *name* printed in judge standingContext (`trust "<tier>"`, realism_prompt_builder.dart:95) changes for |trust| ≥ 90.
- Long-term accrual bands (4.3) use this same function, so band edges are 15/50/80.
- The bounds are a **const** list (kTrustTierBounds), not a tunable: ship criterion P0#2 locks them.

**What existing upgraded chats will see [V, computed by tiers_table.dart]:**

| trust | old tier name | new tier name | old bar fill | new bar fill |
|---|---|---|---|---|
| 0 | Neutral (0) | Neutral (0) | 0% of 0→10 | 0% of 0→5 |
| 4 | Neutral (0) | Neutral (0) | 40% of 0→10 | 80% of 0→5 |
| 5 | Warming (1) | Warming (1) | 50% of 0→10 | 0% of 5→15 |
| 9 | Warming (1) | Warming (1) | 90% of 0→10 | 40% of 5→15 |
| 10 | Warming (1) | Warming (1) | 0% of 10→25 | 50% of 5→15 |
| 14 | Warming (1) | Warming (1) | 27% of 10→25 | 90% of 5→15 |
| 15 | Leaning Positive (2) | Leaning Positive (2) | 33% of 10→25 | 0% of 15→30 |
| 24 | Leaning Positive (2) | Leaning Positive (2) | 93% of 10→25 | 60% of 15→30 |
| 25 | Leaning Positive (2) | Leaning Positive (2) | 0% of 25→45 | 67% of 15→30 |
| 29 | Leaning Positive (2) | Leaning Positive (2) | 20% of 25→45 | 93% of 15→30 |
| 30 | Trusting (3) | Trusting (3) | 25% of 25→45 | 0% of 30→50 |
| 44 | Trusting (3) | Trusting (3) | 95% of 25→45 | 70% of 30→50 |
| 45 | Trusting (3) | Trusting (3) | 0% of 45→70 | 75% of 30→50 |
| 49 | Trusting (3) | Trusting (3) | 16% of 45→70 | 95% of 30→50 |
| 50 | Confident Trust (4) | Confident Trust (4) | 20% of 45→70 | 0% of 50→80 |
| 60 | Confident Trust (4) | Confident Trust (4) | 60% of 45→70 | 33% of 50→80 |
| 69 | Confident Trust (4) | Confident Trust (4) | 96% of 45→70 | 63% of 50→80 |
| 70 | Confident Trust (4) | Confident Trust (4) | 0% of 70→100 | 67% of 50→80 |
| 79 | Confident Trust (4) | Confident Trust (4) | 30% of 70→100 | 97% of 50→80 |
| 80 | Deeply Trusting (5) | Deeply Trusting (5) | 33% of 70→100 | 0% of 80→90 |
| 85 | Deeply Trusting (5) | Deeply Trusting (5) | 50% of 70→100 | 50% of 80→90 |
| 89 | Deeply Trusting (5) | Deeply Trusting (5) | 63% of 70→100 | 90% of 80→90 |
| 90 | Deeply Trusting (5) | Implicit Trust (6) | 67% of 70→100 | 0% of 90→97 |
| 94 | Deeply Trusting (5) | Implicit Trust (6) | 80% of 70→100 | 57% of 90→97 |
| 95 | Deeply Trusting (5) | Implicit Trust (6) | 83% of 70→100 | 71% of 90→97 |
| 96 | Deeply Trusting (5) | Implicit Trust (6) | 87% of 70→100 | 86% of 90→97 |
| 97 | Deeply Trusting (5) | Blind Trust (7) | 90% of 70→100 | 0% of 97→100 |
| 100 | Deeply Trusting (5) | Blind Trust (7) | 100% of 100→100 | 100% of 97→100 |
values -100..100 (201): tier name changes at 22 values; bar fill changes at 196 values
  Suspicious -> Paranoid : 4 values
  Suspicious -> Distrustful : 7 values
  Deeply Trusting -> Implicit Trust : 7 values
  Deeply Trusting -> Blind Trust : 4 values

- **Tier names** change only for |trust| ≥ 90: 22 of the 201 possible values. Positive 90-96: "Deeply Trusting" → "Implicit Trust"; 97-100: → "Blind Trust". Negative −90..−96: "Suspicious" → "Distrustful"; −97..−100: → "Paranoid". Everything else keeps its name.
- **Bar fill** changes for almost every value (196 of 201), because the segments move to the tier boundaries. Examples: trust 14 goes from 27% to 90%; trust 45 from 0% to 75%; trust 10 from 0% to 50%; trust 30 from 25% to 0%. The fill can go up or down; the number and the name do not change except as above. The small "value/target" text next to the bar changes its target to the tier's end.
- **Our Story milestones**: none are written by the upgrade itself (milestones fire only on a tier change caused by a delta). The first trust change after upgrade uses the new tiers, so a chat at 88 that gains +3 will log "Trust rose to Implicit Trust".
- **Chips, stored trust values, prompts' behavior branches**: unchanged.
- Release-note lines: section 5.


### 4.7 Trust recovery across the two bars [D5, D10]
- **R1 Trigger, judge, 0..60 range, one-chance window, latch persistence: unchanged.** Recovery applies to short-term through `applyTrustDelta`. No multiplier (cut in v4).
- **R2 Definitions pinned.** The repair **latch** arms on the *requested* delta ≤ −20 after the judge clamp and before the ±100 clamp (relationship_dynamics.dart:69-72). A **breach** (for the cap) is exactly that latch arming from a not-armed state. The **swing** is the *measured* post-clamp movement (4.8.3). At short-term −90 a −22 arms repair (and is a breach) but moves trust only 10, so there is no swing.
- **R3 Accepted repair never creates or replaces a swing.** The recovery part of a repair turn is excluded from swing detection; a down swing that has already been reacted to is eased to fading by a later accepted repair (4.8.3).
- **R4 Per-breach long-term loss cap (user decision, Dec 12) [P on the constants].** Replaces v4's halving option, which ratcheted (hostile r2: alternating warm/cold play reached L6).
  ```
  on breach (applyTrustDelta: requested delta <= -20 and latch was not armed):
    if (trustCapLevel >= 1) { trustCapLevel = 0; trustCapHostility = 0 }          // second breach during an episode: protection ends
    else {
      p = longTermLevel(longTermTrust)                                            // signed level now
      if (turnsSinceTrustBreach < kTrustBreachWindow /*600*/) p = min(p, trustBreachLevel - 1)   // step down
      trustBreachLevel = p
      if (p >= 1) { trustCapLevel = p; trustCapHostility = 0 }                   // protect the floor of level p-1
    }
    turnsSinceTrustBreach = 0
  on any other applied negative trust delta while trustCapLevel >= 1:
    trustCapHostility += delta;  if (trustCapHostility <= -kTrustCapHostility /*15*/) end episode
  after any applied delta, and at every accrual check: if trustCapLevel >= 1 and trustTierFor(trustLevel) >= -1: end episode
  accrual (4.3): if the step is negative and trustCapLevel >= 1:
    longTermTrust = max(longTermTrust + step, floorOf(trustCapLevel - 1))       // floorOf(0) = 0, floorOf(k) = floors[k-1]
  per-turn hook (applyMoodDecay, before the latch check, group slot in groups): turnsSinceTrustBreach = min(+1, 999)
  ```
  - **What a breach is:** any latch arming: a judge delta ≤ −20, a broken promise (−22, automatic or Journal), or a manual Journal "broken" mark. Re-arming while armed is not a new breach (the latch is idempotent today).
  - **Cooldown = 600 turns, as a step-down, not a lockout.** A breach more than 600 turns after the previous one gets full protection (one level). A breach inside the window protects one level less than the previous breach did, so a pattern of betrayals loses one more level each time and protection runs out. A plain lockout cooldown (no protection inside the window, full protection after it) still ratcheted once the warm/cold period exceeded the cooldown (table below), so it was rejected.
  - **Interaction with drift and sustained negativity:** drift never touches long-term; it lifts short-term toward 0, and once short-term is back at tier ≥ −1 the episode ends (tiers −1..1 accrue nothing anyway). A quiet aftermath therefore costs at most one level. Ongoing hostility (fresh letdowns totalling −15, or another breach) releases the cap and long-term erodes at the normal rates. At long-term level ≤ 0 there is nothing earned to protect, so no cap.
  - **Interaction with R5 and the latch:** accrual is still skipped while the latch is armed (unchanged); the cap applies from the first check after the repair turn.
  - **Simulation [S, sim_v5_cap.ts]** (turn model copied from hostile_sim.ts round 2: drift, check before delta, the repair turn freezes drift and has no judge tick; hostile's rounding for halving):
    | Scenario | No protection | Halve while LT > 0 (v4 option) | Cap, lockout cooldown 150 | **v5 cap (step-down within 600, H 15)** |
    |---|---|---|---|---|
    | Hot/cold ×20 (30 warm turns with four +50, 30 cold with −200 and a rejected apology), from LT 0 | −196 (L−1) | 1151 (L6) | −196 (L−1) | **−196 (L−1)** |
    | same, from LT 800 | 604 (L4) | 1151 (L6) | 604 (L4) | **604 (L4)** |
    | −200 at ST +90 / LT 800, then 400 quiet turns, apology rejected | −348 (L−2) | 197 (L1) | 575 (L4) | **575 (L4)** |
    | same, apology accepted +30 | 233 (L1) | 499 (L3) | 575 (L4) | **575 (L4)** |
    | Sustained hostility A: −200 then −3 every 2 turns, 400 turns | −1250 (L−7) | −1250 (L−7) | −1250 (L−7) | **−1250 (L−7)** |
    | Sustained hostility B: −25 breach every 40 turns, apologies rejected | −509 (L−3) | 165 (L1) | −509 (L−3) | **−509 (L−3)** |
    | Sustained hostility C: −5 every turn, no breach | −1250 (L−7) | −1113 (L−6) | −1250 (L−7) | **−1250 (L−7)** |
    | Rare betrayal: −200 every 200 turns amid +2 every 3, +25 apology, 800 turns | 1075 (L6) | 1250 (L7) | 1098 (L6) | **1098 (L6)** |

    Hot/cold period sweep (equal warm and cold phase lengths, 20 cycles; from LT 0 / from LT 800):
    | Phase length | No protection | Halve | Lockout cooldown 150 | **v5 cap** |
    |---|---|---|---|---|
    | 30 | −196 / 604 | 1151 / 1151 | −196 / 604 | **−196 / 604** |
    | 45 | −196 / 604 | 1096 / 1096 | −96 / 604 | **−96 / 604** |
    | 60 | −154 / 646 | 1041 / 1041 | 96 / 646 | **96 / 646** |
    | 75 | −112 / 627 | 994 / 994 | **1000 / 1000 (ratchet)** | **138 / 634** |
    | 100 | −28 / 599 | 938 / 938 | 1000 / 1000 | **379 / 599** |
    | 150 | −21 / 361 | 819 / 819 | 1000 / 1000 | **361 / 368** |
    | 250 | −42 / 95 | 671 / 671 | 1000 / 1000 | **109 / 109** |
  - **Reading:** the v5 cap protects a single betrayal to exactly one level (L5 → L4) whether or not the apology lands, does not stop sustained hostility from eroding long-term all the way down, and, for hot/cold periods up to 500 turns (sweep above), does not ratchet: from LT 800 it ends within one level of no protection. **Limit of the cap's memory (hostile v5):** the step-down memory is `turnsSinceTrustBreach`, which expires once 600 turns have passed since the previous breach. When breaches are 600 or more turns apart, each breach gets full protection again, and long-term trust plateaus near 1000 (L6) under the cap against about 123 (L1) with no protection [S, hostile r3 sweep, re-run: period 580 → 123 / 123; period 600 → 123 / **1000**; periods 620, 650, 700, 750, 800 → cap **1000** from both starts, no protection −189 to 123]. It plateaus and does not grow without bound, and it is consistent with the user's rule that one betrayal costs at most one level; it is not "no ratchet at every period". **Residual:** from LT 0 with long warm/cold phases (75–150 turns each) it ends 2–3 levels above no protection (L1–L2 vs L−1–L0), because the first protected breaches of a series still save a level each before the step-down runs out. Bounded, not a runaway; tuning lever is `kTrustBreachWindow` (question 2). The lockout version hit L6 and is rejected.
- **R5 Failed repair call: one retry** per breach (in-memory flag), cancel always re-arms. Unchanged from v4.
- **R6 Unchanged and documented:** the repair turn skips the relationship judge (realism_judges.dart:182-187); recovery may exceed what was lost.
- Drift is paused and accrual is skipped while the repair window is armed.

### 4.8 Prompt assembly [D6]

#### 4.8.1 How trust reaches the prompt today [V]
| Surface | Where | Current text / behavior |
|---|---|---|
| **Reply prompt**, relationship block | realism_state_injection.dart:124-125 inside `buildRealismStateInjection` (:114-150), wrapped as `[How <name> is right now: ...]` (:146-150). Only when realism is on for the chat (`_characterStateEnabled`, :106). | `buildRelationshipInjection()` then `buildTrustBehaviorInjection()`, in that order. |
| Bond sentence inside the relationship block | relationship_injection.dart:74-107, trust used at :100-105 | If trust tier == 0 **and** long-term bond is neutral: appends " Trust is not the live question between them right now — <name> engages on the merits of the moment, assuming neither the best nor the worst." |
| **Trust behavior line** | relationship_injection.dart:154-192 | Returns '' if realism off or trust tier == 0 (:155-157). Then by tier: ≤ −5 "<name> is deeply distrustful of {{user}} specifically — guarded, evasive, questioning every motive, reading even kind gestures as an angle being worked."; ≤ −3 "<name> is slow to open up with {{user}}: surface-level answers, real vulnerability held back, quiet tests of {{user}}'s intentions."; ≤ −1 "<name> keeps {{user}} slightly at arm's length, holding deeper feelings and secrets in reserve for now."; ≤ 2 "<name> gives {{user}} the benefit of the doubt, and lets them a little further past the usual guard than a stranger would get."; ≤ 4 "<name> genuinely trusts {{user}} — the social mask is down, and real feelings are spoken more candidly than with most people."; else "<name> trusts {{user}} at a rarely-given level — fully authentic, no performance, no guard; even never-told things may surface." Then always: " Trust governs only how much depth and vulnerability <name> risks with {{user}} — never the baseline temperament: a warm character stays warm, a prickly one stays prickly, and guardedness shows in what is held back, not in going flat." |
| Group speaker selection | relationship_injection.dart:54-72 | Group non-observer: name and tiers come from the current speaker's group slot; trust tier = `calculateTier(getGroupInt(id,'trust'))` (:63). 1:1: from RelationshipService (:67-71). |
| **Judge prompts** (relationship, emotional, narrative) | standingContext built at realism_eval_calls.dart:55 (relationship), :140 (emotional), :282 (narrative); text at realism_prompt_builder.dart:69-98, inserted via `judgePrefix` (:148, :162, :190, :217) | "Where things stand between <char> and <user>: short-term tension "<tier>", long-term bond "<tier>", trust "<tier>" (<level>/100).<mood><position>\nWeigh this turn against that standing — intimacy that fits a devoted bond is overstepping from a near-stranger, and a guarded character thaws in inches, not leaps.\n\n" |
| **One-shot judge** | realism_eval_one_shot.dart:55-66; prompt realism_prompt_builder.dart:231-250 | Same standingContext. |
| Trust scoring rubric | realism_prompt_fragments.dart:90-111 (relationship judge :165, one-shot :254) | Defines trust_delta ranges; no state text. |
| **Repair prompt** | realism_judges.dart:81-104 | Persona + last ~10 messages + the user's explanation. **Contains no trust level, tier or long-term value today.** |
| Promise injection | promise_debt_injection.dart:76 | "Open commitments: ... — let these color trust, willingness, and quiet tension when relevant; ..." (no numbers). |

Today there is exactly one trust value, so "weighting" does not arise. The reply prompt's behavior line is driven by that single trust tier.

#### 4.8.2 New assembly rules [P]
1. **The behavior line is always driven by short-term trust**, with today's branches and text computed from `trustTierFor` (4.6). Nothing softens it.
2. **Order puts short-term last (v5).** [long-term clause] → [short-term behavior line, with today's closing sentence] → [swing or fading sentence]. The model reads the long-term background first and ends on how things stand now. Short-term text is longer, specific and last; long-term is one hedged clause and first.
3. **A fresh swing dominates.** While a swing is fresh (age 0–2) the "Right now" sentence is the **final** sentence of the trust block and the long-term clause is **suppressed**. Fresh sentences keep "this moment weighs more than any earlier history"; they never come from the recovery part of a repair turn.
4. **A fading swing** (age 3–5, or eased by an accepted repair): long-term clause first (if level ≠ 0), behavior line, fading sentence last.
5. **Long-term clause**: one template, hedged ("Deep down..."), never "right now". When long-term and short-term signs disagree and **|short-term tier| ≥ 1** (v4: ≥ 2) it gains an "even if" tail, so a long-term "has come to trust" never sits unqualified next to a short-term "arm's length".
6. **Platonic / neutral short-term (short-term tier 0) with long-term level ≠ 0:** the long-term clause is followed by a short short-term line so short-term still has the last word: "In this moment, though, trust is not the live question between them — {n} responds to what {{user}} actually does now." The bond sentence's old clause ("Trust is not the live question ... assuming neither the best nor the worst", relationship_injection.dart:100-105) stays skipped whenever long-term level ≠ 0 or a swing is active, so the two never appear together.
7. **Judges and the repair prompt are not changed.** The only judge-visible change is the tier name for |trust| ≥ 90 (4.6).
8. **No numbers** in the new text.

#### 4.8.3 Swing: derived from stamps, nothing stored [D8, v5 pre-repair split]
```
1. msgs  = the speaker's assistant messages before the reply being generated, newest first, at most 7,
           keeping those whose activeMetadata.realism_state.trustLevel is an int.
           1:1: every assistant message. Group: messages from speakerId (per-speaker resolution the
           walk-back / try-again paths already use; exact helper chosen at build [U]).
2. points: P0 = live (trust = liveTrust, age 0, meta = pendingMeta)          // this turn, judges already ran
           Pi = msgs[i-1] (trust = stamp trustLevel, age = number of USER messages after it, meta = its activeMetadata)
3. for each point with a next-older point O:
     if meta has trust_pre_repair (int):            // repair turn, v5
         breach   = trust_pre_repair - trust(O)    -> a swing candidate at this point's age
         recovery = trust - trust_pre_repair        -> never a candidate; recorded as a repair with that recovery
     else if meta has trust_repair_verdict:         // legacy repair turn without the key (pre-upgrade)
         excluded entirely (v4 behavior); recorded as a repair with trust_repair_recovery
     else
         movement = trust - trust(O)                -> a swing candidate
4. qualifying = |candidate| >= 14 and age <= 5; swing = smallest age (ties: larger magnitude)
5. eased = swing is down AND swing.age >= 1 AND some repair with recovery > 0 has age <= swing.age
6. phase = eased ? fading : age <= 2 ? fresh : fading      (age >= 6: none)
```
- **Why the split (hostile r2 NEW-1):** a −22 broken promise always arms the latch, so the next user turn is always the repair turn, and v4 excluded that whole movement. `trust_pre_repair` (written at realism_judges.dart:119-131, just before `applyTrustDelta(recovery)`) lets the breach part count while the recovery stays out. For the live turn it is read from `pendingMeta`; for history from the message metadata. It is added to `_kJudgedMetaKeys` (reprocessor.dart:46-58) so reprocess replaces it.
- **"Eased" needs the swing to have been reacted to (`swing.age >= 1`):** the reply that first reacts to a breach always gets the fresh "badly shaken" sentence, even if the apology on that same turn is accepted; the next reply moves to fading.
- **Verified on the model [S, sim_v5_swing.ts]:**
  | Flow | Prompt | Result |
  |---|---|---|
  | judge −40 at reply k | k | fresh down −40 |
  | ... apology accepted +25 at k+1 | k+1 | fading (eased) |
  | promise −22 after reply k; k+1 is the repair turn, accepted +25 | k+1 | **fresh down −22** (v4: no swing) |
  | ... | k+2 | fading (eased) |
  | promise −22, apology rejected | k+1 / k+3 / k+4 | fresh / fresh / fading |
  | legacy repair point without `trust_pre_repair` | — | no swing (v4 behavior) |
  | clamp edge: −90 then −22 (moves 10) | k+1 | no swing |
- Unchanged from v4: why 14 (one drift point), age in user turns (silent group members age), correctness across regen / rewind / reopen / fork / import by construction, at most 8 metadata reads per reply build, one-time swing sentence right after upgrade for chats with a recent ≥14 movement.

#### 4.8.4 Template strings [P]
Placeholders: {n} = character name. All strings go inside the existing `[How {n} is right now: ...]` block, in the order of rule 2.

**Long-term clause — one template** (long-term level ≠ 0, no fresh swing), **first**:
"Deep down, {n} {core}{tail}."
| Long-term level | {core} |
|---|---|
| ≥ +4 | has come to trust {{user}} over a long history together |
| +1..+3 | has built some lasting trust in {{user}} |
| −1..−3 | still carries some lasting doubt about {{user}} |
| ≤ −4 | carries a long-standing distrust of {{user}} |
{tail} when the signs disagree and |short-term tier| ≥ 1: long-term positive, short-term negative → ", even if that trust has been shaken lately"; long-term negative, short-term positive → ", even if things have felt easier lately".

**Short-term neutral line** (short-term tier 0 and long-term level ≠ 0), right after the long-term clause: "In this moment, though, trust is not the live question between them — {n} responds to what {{user}} actually does now."

**Short-term behavior line** = today's text (4.8.1), unchanged, driven by short-term tier; empty at tier 0.

**Fresh swing sentence** (age 0–2), **last**:
- down: "Right now {n}'s trust in {{user}} has just been badly shaken; this moment weighs more than any earlier history."
- up: "Right now {n}'s trust in {{user}} has just been strongly reinforced; this moment weighs more than any earlier history."

**Fading sentence — one template** (age 3–5 or eased), **last**: "{n} is still {unsettled|warmed} by the recent {blow to|boost in} their trust in {{user}}, though it is easing."

**Disclosure direction** follows those clauses. On a fresh downward swing with negative short-term trust, the character can set a boundary in their usual voice, stay engaged with practical talk, and keep private details and deeper feelings to themselves. While a downward swing eases at tier −2 or −1, the character can name one small feeling if the conversation turns personal. When long-term trust is positive and short-term trust is tier −3 or lower, replies stay with surface facts or practical boundaries. When long-term trust is negative and short-term trust has reached tier +3 or higher, the character can share a real feeling directly if the conversation turns personal and keep the private history to themselves. This wording applies to split trust.

#### 4.8.5 Combinations (reply prompt, trust part only)
"Trust governs only ... not in going flat." is today's closing sentence of the behavior line (4.8.1).
1. **Both high** (short-term +5, long-term +5): "Deep down, {n} has come to trust {{user}} over a long history together. {n} trusts {{user}} at a rarely-given level — fully authentic, no performance, no guard; even never-told things may surface. Trust governs only ... not in going flat."
2. **Both low** (−5, −5): "Deep down, {n} carries a long-standing distrust of {{user}}. {n} is deeply distrustful of {{user}} specifically — guarded, evasive, questioning every motive, reading even kind gestures as an angle being worked. Trust governs only ... not in going flat."
3. **High long-term, low short-term, betrayal** (long-term +5, short-term tier −4):
   - **Fresh** (judge −40, or a broken promise on its repair turn): "{n} is slow to open up with {{user}}: surface-level answers, real vulnerability held back, quiet tests of {{user}}'s intentions. Trust governs only ... not in going flat. Right now {n}'s trust in {{user}} has just been badly shaken; this moment weighs more than any earlier history." (long-term suppressed)
   - **Eased** (next reply after an accepted apology; short-term tier now −2): "Deep down, {n} has come to trust {{user}} over a long history together, even if that trust has been shaken lately. {n} keeps {{user}} slightly at arm's length, holding deeper feelings and secrets in reserve for now. Trust governs only ... not in going flat. {n} is still unsettled by the recent blow to their trust in {{user}}, though it is easing."
   - **Age ≥ 6, no apology**: "Deep down, {n} has come to trust {{user}} over a long history together, even if that trust has been shaken lately. {n} is slow to open up with {{user}}: ... quiet tests of {{user}}'s intentions. Trust governs only ... not in going flat."
4. **Low long-term, high short-term** (−5, +4): "Deep down, {n} carries a long-standing distrust of {{user}}, even if things have felt easier lately. {n} genuinely trusts {{user}} — the social mask is down, and real feelings are spoken more candidly than with most people. Trust governs only ... not in going flat."
5. **Positive swing fading, long-term 0** (short-term +3, age 3): "{n} genuinely trusts {{user}} — ... with most people. Trust governs only ... not in going flat. {n} is still warmed by the recent boost in their trust in {{user}}, though it is easing."
6. **Platonic** (short-term tier 0, long-term +4): "Deep down, {n} has come to trust {{user}} over a long history together. In this moment, though, trust is not the live question between them — {n} responds to what {{user}} actually does now."
7. **Short-term tier ±1 against long-term** (long-term +3, short-term −1): "Deep down, {n} has built some lasting trust in {{user}}, even if that trust has been shaken lately. {n} keeps {{user}} slightly at arm's length, holding deeper feelings and secrets in reserve for now. Trust governs only ... not in going flat."
8. **Long-term level 0, no swing:** exactly today's text.

#### 4.8.6 Identical-to-today guarantee
- **Long-term level 0 and no derived swing:** reply, judge and repair prompts are byte-identical to today except the standingContext tier name for |trust| ≥ 90. Judge and repair prompts are byte-identical in every state.
- Drift changes values over time, not template text.
- Right after upgrade: identical except (a) a chat with a ≥14 movement in its last 6 replies shows the swing sentence, (b) a chat at |trust| ≥ 80 shows the long-term clause within 3 judged turns.

#### 4.8.7 Token budget [estimate, U]
Behavior line + closing sentence = 60-90 tokens (unchanged). Fresh sentence = 22. Fading sentence = 20. Long-term clause = 15-25 with tail. Platonic neutral line (only at short-term tier 0 with long-term level not 0) = 18. Worst case adds about 45 tokens (long-term clause + fading); typical added cost with level not 0 is about 20. Judges and repair add 0. The wrapper already says "never quote meters, scores" (realism_state_injection.dart:146-150), consistent with the no-numbers rule.

#### 4.8.8 Group chats
- The reply injection reads the current speaker's slot (relationship_injection.dart:55-64). Long-term trust comes from that slot through the single accessor in 4.9; the swing comes from that speaker's own stamps, with age in group user turns.
- Judges use RelationshipService after `loadIntoScalars` (realism_dance.dart:231), so long-term trust, the three counters and the four cap fields are swapped per speaker (relationship_group_sync.dart:33-64). Drift is the one piece that runs before the load, and writes the slot directly (4.5).
- Observer/Director mode: realism injections gated as today.

#### 4.8.9 Prompt risks
- Contradictory lines: mitigated by the hedged clause with an "even if" tail, fresh-swing suppression, and the skipped bond-sentence clause (MED 2).
- Alternating ±15 deltas flip the voice every reply (hostile nit): the most recent qualifying swing wins; rare, accepted.
- Model over-weighting "Right now": intended (user requirement).
- Order (v5): long-term clause first, short-term behavior line and the swing/fading sentence last, so the in-the-moment state is what the model reads last; verified once with the real-model A/B (6 P0#13).
- Prompt change for existing chats beyond tier names: only the one-time swing sentence and the early long-term clause listed in 4.8.6.

### 4.9 Persistence and restore matrix [D7, D8, D11]
**Stamp keys added** to `realism_state` in `RealismSnapshot.capture()` (realism_snapshot.dart:51-70) — **not** to `captureCadenceAndFeelings` (v5 change, so the reprocess cadence restore at reprocessor.dart:236 never carries trust state): `longTermTrust`, `turnsSinceTrustCheck`, `turnsSinceTrustDecayCheck`, `turnsSinceTrustChange`, `trustCapLevel`, `trustBreachLevel`, `turnsSinceTrustBreach`, `trustCapHostility`. The same eight are added to `_kJudgedRegisters` (reprocessor.dart:30-44) and to `kFpchatRealismStateCoreKeys` (fpchat_format.dart:30-66), or `fpchat_stamp_keys_test.dart` (:84-94) fails. No swing keys.

**Restore rule in `restoreFromMessageState` (relationship_rewind.dart:158-190) — full vs partial (Bug Hunter r2 NEW-1):**
| Map | Key present | Key missing |
|---|---|---|
| **Full saved state** = contains `trustLevel` (every realism_state stamp, every .fpchat head, the reprocess stamp restore at reprocessor.dart:186-195) | use it | `longTermTrust` → `seedLongTermTrust(stamp.trustLevel)`; counters → 0; `turnsSinceTrustBreach` → 999; other cap fields → 0 |
| **Partial map** = no `trustLevel` (regen_baseline.dart:156-159 `rejectedTurnRewindPatch`, which carries only interCharacterRelationships; reprocessor.dart:236 `{...nowCadence, spatialStance}`) | use it | **keep the current value** |
In groups (`groupSpeakerId != null`) both cases write the resulting eight values to the speaker's slot, so slot and scalars never diverge. Paste-ready shape (from Bug Hunter's executed prototype, extended to the cap fields):
```dart
final fullStamp = state.containsKey('trustLevel');
int pick(String k, int cur, int whenFullAndMissing) {
  final v = state[k];
  if (v is int) return v;
  return fullStamp ? whenFullAndMissing : cur;
}
_s.longTermTrust = pick('longTermTrust', _s.longTermTrust, _s.trustLevel.clamp(-99, 99)); // _s.trustLevel already restored from this stamp above
_s.turnsSinceTrustCheck = pick('turnsSinceTrustCheck', _s.turnsSinceTrustCheck, 0);
_s.turnsSinceTrustDecayCheck = pick('turnsSinceTrustDecayCheck', _s.turnsSinceTrustDecayCheck, 0);
_s.turnsSinceTrustChange = pick('turnsSinceTrustChange', _s.turnsSinceTrustChange, 0);
_s.trustCapLevel = pick('trustCapLevel', _s.trustCapLevel, 0);
_s.trustBreachLevel = pick('trustBreachLevel', _s.trustBreachLevel, 0);
_s.turnsSinceTrustBreach = pick('turnsSinceTrustBreach', _s.turnsSinceTrustBreach, 999);
_s.trustCapHostility = pick('trustCapHostility', _s.trustCapHostility, 0);
// then, when groupSpeakerId != null, write the eight values to that member's slot
```
Bug Hunter's repro (LT 400, counters 2 / 2 / 22, trust 60, then regenerate) left LT 60 and counters 1 / 1 / 1 under v4's literal rule and leaves everything unchanged with this guard (executed, tests-r2/group_e2e_run2_fixed.log).

**No-baseline regen (hostile r2 MF1 residual):** when no earlier assistant message has a realism_state (realism off earlier, an imported chat without stamps), regen_baseline.dart:174-177 only logs and keeps the current state, so the original turn's tick and accrual stayed applied and every replay added another (hostile sim: 20 regens → L1, 56 → L3, 150 → L6).
- **Stamp:** at the start of `parseAndApplyRelationshipDeltas` (realism_eval_support.dart:240-246, after the cancel check and before any apply), write `pending['trust_pre_judge'] = {longTermTrust, turnsSinceTrustCheck, turnsSinceTrustChange, trustCapLevel, trustBreachLevel, turnsSinceTrustBreach, trustCapHostility, trustLevel, pendingTrustRepair}` (the fields the judge path can change, plus short-term trust and the repair latch as they stand before this judge), beside where `pending['trust_delta']` is written (:284). A cancelled judge returns before this point (:242-244), and a failed judge never reaches it, so neither ticks nor stamps. Add `trust_pre_judge` to `_kJudgedMetaKeys`.
- **Repair turns (hostile r4):** a repair turn consumes the latch (`consumePendingTrustRepair`, realism_judges.dart:155) and skips the relationship judge (:164, :182-187), so it never reaches `parseAndApplyRelationshipDeltas` and the stamp above is never written. Without it, a no-baseline regen of a repair reply (regen_baseline.dart:176) undoes nothing, and an accepted apology's recovery (up to +60) is applied again on every regen. So `runPreGenJudges` writes the same nine-field `pending['trust_pre_judge']` at the start of the repair branch (:149), **before** the latch is consumed (:155), with `pendingTrustRepair: true`, so regen restores the armed latch and the replay runs the repair path again. The stamp is written only when realism is enabled for the mode, and never overwrites an existing `trust_pre_judge` key. The undo at regen_baseline.dart:116-118 is unchanged. **Why not reuse `kRealismPreTurn`** (send_handoff.dart:159-164; group `kRealismPreTurnBySpeaker`, :167-177): (1) it is captured at the start of the user turn, **before** this turn's drift/decay (1:1 send_handoff.dart:118 then :123; group realism_dance.dart:140 then :141), while `trust_pre_judge` is taken after drift; regen replay runs drift again (regen_replay.dart:84), so restoring the pre-drift value would change today's short-term result on that path; (2) it lives on the **user** message, so the undo would need a preceding-user-message lookup and the per-speaker map in groups, instead of reading the rejected reply's own metadata; (3) it is skipped when realism is off for the mode (`!_realismActiveThisMode`, :161) and is itself absent on imported or legacy chats; (4) writing the same `trust_pre_judge` map on the reply reuses the existing undo unchanged, in 1:1 and group host regen.
- **Undo:** at regen_baseline.dart:116-118, beside the `trust_delta` revert, if the rejected reply's metadata has `trust_pre_judge`, put those values back with a raw setter (`restoreTrustJudgeStateForRevert`: no tick, no milestone, no notify storm), including `trustLevel` and `pendingTrustRepair`. The existing revert at :116-118 subtracts the stored `trust_delta`, which is the judge delta after the −200..+50 clamp (realism_eval_support.dart:255, :284) but not after the ±100 clamp, so on a no-baseline regen it does not restore the applied value: a first reply judged −200 at short-term 0 applies −100 and regens to +100 with the latch still armed (hostile v5 sim R3-5). With `trustLevel` and `pendingTrustRepair` in `trust_pre_judge`, that regen returns short-term to 0 with the latch cleared. When the key is present the restore supersedes the subtraction; legacy replies without the key keep today's subtraction plus the one-shot tick suppression below. In group host regen the speaker's scalars are already loaded (regen_baseline.dart:73-77), so the values go to that speaker and are saved back by `saveScalarsIntoGroup(regenSpeakerSid)` at regen_baseline.dart:195 [V by reading]; proven by the group first-reply regen test (section 6 P0#4), not a manual check.
- **No conflict with fix 1:** the undo uses raw setters, not `restoreFromMessageState`. When a baseline exists, the full-stamp restore at :154 runs after it and sets the same values; the partial patch at :157-159 then keeps them.
- **Legacy reply** (no `trust_pre_judge`) with no baseline: regen sets a one-shot `suppressNextTrustTick` so the replay skips the trust counter tick; the replayed reply then carries the key and later regens revert normally. Without this, swiping back to a legacy variant and regenerating could add one tick per cycle.
- The drift tick of the original turn is not undone in this path (same as bond decay today); it only moves short-term toward 0 and cannot farm.

| Path | Behavior |
|---|---|
| Reopen a 1:1 chat (hydrate, session_scalars.dart:72-83) | Loads all eight columns; saver writes them beside session_saver.dart:190,198. |
| Send | judge path: `trust_pre_judge` stamped → tick / check / cap → deltas → stamp captured at realism_dance.dart:207 → save. |
| Regen / swipe with a baseline | Full restore from the previous stamp, partial patch keeps values, judges replay once. |
| Regen / swipe without a baseline | `trust_pre_judge` undo (or one-shot tick suppression for legacy replies), judges replay once. Repair replies carry the stamp written at the start of the repair dispatch. |
| Delete tail / walk-back / try-again / edit tip | Full-stamp restores via `restoreFromMessageState` (try_again.dart:138-142, walk_back.dart:128,198, message_editor.dart:134,167-181). |
| Manual Reprocess | Restores the stamp's registers (full map, reprocessor.dart:186-195), drift (slot write in groups, :196), load (:197), rescore, then the partial cadence restore at :236 keeps the rescored trust values. |
| Import .fpchat | Head keys (session_seed.dart:199-205, :320-327; fpchat_format.dart:30-66). A head is a full map: missing keys use the seed/zero rule. |
| Export / fork (group_fork.dart:197) | Copies the eight values. |
| Group member slot | Eight JSON keys; swap at relationship_group_sync.dart:33-64; wiring relationship_wiring.dart:57-58,73-74; one accessor `getGroupLongTermTrust(id, defaultValue: seedLongTermTrust(slotTrust))` used by relationship_injection.dart:55-64, bond_reads.dart:85-113, chat_realism_read.dart:51-52. |
| Creating anything new after upgrade | Explicit 0 (and 999 for `turnsSinceTrustBreach`): column defaults for 1:1; greeting_picker.dart:299, group_member_start.dart:190, member_baseline_seed.dart:25,54 and group card import baselines for groups. |
| Promise / Journal paths | Through `applyTrustDelta` (change counter reset, breach and cap logic, swing input); never tick accrual. |
| Web / phone JSON | chat_realism_read.dart:52,84 adds `longTermTrust: {score, level, label, percent}`; client tolerates absence. |
| Downgrade to 1.7.2 and back | Extra columns ignored by 1.7.2; on re-upgrade ALTERs fail inside try/catch and the seed UPDATE is skipped. |
| Aborted turn | Keeps its drift tick, like bond's. |

### 4.10 Touchpoints
Engine: relationship_scalars.dart (eight fields, reset, seed, load), relationship_dynamics.dart (new `applyShortTermTrustDrift`, `noteJudgedTrustTurn` accrual, `turnsSinceTrustChange` reset in `applyTrustDelta`), relationship_service.dart (new callbacks `getGroupTrustRepairPending`, long-term accessors, `_trustRepairRetryUsed`), trust_ladder.dart (new: constants, `trustTierFor`, levels), trust_swing.dart (new, pure), relationship_group_sync.dart, relationship_rewind.dart (full/partial restore rule, trust keys not in captureCadenceAndFeelings), realism_snapshot.dart, realism_eval_support.dart:240-259,284 (hook, trust_pre_judge), realism_restores.dart:161 (drift call), realism_dance.dart (no change needed for drift beyond the slot write), reprocessor.dart:30-44,189,196-197, regen_baseline.dart:116-118 (trust_pre_judge undo, legacy tick suppression), realism_judges.dart:109,119-131 (trust_pre_repair),135-137,148-187 (R5); breach cap in relationship_dynamics.dart applyTrustDelta and the accrual step, relationship_injection.dart:54-72, 100-105, 154-192, relationship_milestones.dart (axis `long_term_trust`).
Persistence: sessions eight columns, migration `if (from < 76)`, schemaVersion 76 (database.dart:192), schema_repair_columns.dart:94-102, database.g.dart regenerated; session_scalars.dart, session_saver.dart, session_seed.dart, group_fork.dart, fpchat_format.dart; group_realism_keys.dart, group_member_realism.dart, relationship_wiring.dart; seed writers listed in 4.9.
UI: bond_reads.dart, bond_bars.dart, group_member_card.dart:127 (tier fix only); web chat_realism_read.dart:52,84, chatTypes.ts:107, ChatSidebar.tsx:565, ChatInsight.tsx:276.
Docs: docs/realism-engine.md:89-111, docs/Rawhide.md.

### 4.11 Risks
| Risk | Mitigation |
|---|---|
| Double counting on regen / swipe / rewind / import / fork | Own counter advanced only by the judge; long-term and counters in every stamp; missing key re-seeds from that stamp; P0 tests at counter phases 0, 1, 2. |
| Group state lost to the load order | Drift writes the speaker's slot; pause reads the stored latch; integration test. |
| Sparse earners stuck | Two-speed drift; sparse rows in the pacing test. |
| Fast drift erases earned jumps | Active mode at bond's pace; idle fade 52 / 157 / 187 turns for +15 / +50 / +60. |
| Restart loses counters | Seven counter/cap columns, hydrate and saver tested. |
| Partial-map restore wipes long-term (Bug Hunter r2) | Seed/zero only for full maps; partial-map P0 tests. |
| No-baseline regen re-ticks | trust_pre_judge undo; legacy one-shot suppression; 20/56/150 regen test. |
| Hot/cold ratchet | Halving dropped; one level per breach with step-down; sim table in 4.7; residual question 2. |
| Prompt still leans long-term | Long-term first, short-term and swing last; real-model A/B ship check (P0#13). |
| Failed repair call loops | One retry per breach. |
| Prompt contradiction | One clause with an "even if" tail at |tier| >= 1; neutral short-term line on platonic tier 0; bond-sentence clause skipped; fresh swing suppresses long-term. |
| Upgrade surprise | Release-note lines, section 5. |

---

## 5. Upgrade safety (v1.7.2 schema 75 -> next, schema 76)

1. **Schema**: eight columns on `sessions`, each `INTEGER NOT NULL`: `long_term_trust_score` DEFAULT 0, `turns_since_trust_check` DEFAULT 0, `turns_since_trust_decay_check` DEFAULT 0, `turns_since_trust_change` DEFAULT 0, `trust_cap_level` DEFAULT 0, `trust_breach_level` DEFAULT 0, `turns_since_trust_breach` **DEFAULT 999**, `trust_cap_hostility` DEFAULT 0. Additive only; schemaVersion 75 → 76 (lib/database/database.dart:192); Drift table entries appended; database.g.dart regenerated with build_runner; schema-repair mirror (schema_repair_columns.dart).
2. **Migration shape** (try/catch per column, like v65/v66 at database.migrations.late.dart:249-262):
   ```
   if (from < 76) {
     var ltAdded = false;
     for (final (name, def) in kTrustSplitColumnsV76) {   // (name, default) pairs above
       try {
         await customStatement('ALTER TABLE sessions ADD COLUMN $name INTEGER NOT NULL DEFAULT $def');
         if (name == 'long_term_trust_score') ltAdded = true;
       } catch (_) {}
     }
     if (ltAdded) {
       try {
         await customStatement('UPDATE sessions SET long_term_trust_score = MAX(-99, MIN(99, trust_level))');
       } catch (_) {}
     }
   }
   ```
   Seeds once, only when this pass created the column. Bug Hunter executed this shape against a real v75 file DB (tests-r2/db_upgrade_test.dart): user_version 76, seeds 5→5, 60→60, −250→−99, 900→99, counters 0, a second open keeps edited values.
3. **Short-term** = old `trust_level`, untouched. Counters 0; no cap episode; first breach after upgrade gets full protection (`turns_since_trust_breach` 999), **but only when long-term is at level 1 or higher**. At level 0 or below there is nothing earned to protect, so no cap applies; seeded long-term is at most 99 (level 0), so an upgraded chat gets no cap until its long-term reaches level 1.
4. **Old stamps, heads and group slots lack the new keys:** full-map rule (seed / 0 / 999); partial maps keep current values (4.9).
5. **Groups:** JSON keys only; missing `longTermTrust` = pre-upgrade member, read through the single accessor; missing `turnsSinceTrustBreach` = pre-upgrade member, read as 999 through the dedicated breach-clock getter (4.1), never through the generic counter default 0; new members write explicit values.
6. **Not verified [U]:** older builds ignoring unknown .fpchat keys.
7. **What existing users will notice**
   - "Trust" becomes "Short-Term Trust"; a new "Long-Term Trust" row appears, level 0 "Neutral", seeded just under level 1 for high-trust chats. Values are kept; the trust bar is re-segmented (fill changes for 196 of 201 values).
   - Short-term trust drifts toward neutral: 1 point every 3 turns after 10 quiet turns, at bond's pace while trust keeps changing. A chat at 95 reads below 90 after about 25 ordinary turns.
   - Repair behaves as before; a failed repair check retries once.
   - A single betrayal costs at most one long-term level; repeated betrayals cost more each time; ongoing hostility erodes long-term normally.
   - Tone: after a big swing the reply ends on "Right now ..." and later a fading line; long-term trust is a short background clause that comes first.
8. **Release-note lines (docs/Rawhide.md)**
   - "Trust now has two bars: Short-Term Trust (what it was) and Long-Term Trust, which grows slowly from sustained trust and has levels that each take more to reach than the last. Existing trust values are kept; the trust bar is re-segmented to match its tier names."
   - "Short-term trust now drifts back toward neutral — one point every three turns once it has been quiet for ten turns — so trust reflects how things feel in the moment."
   - "Trust tier names now go all the way up to Implicit Trust and Blind Trust, and the trust bar fills in step with the tier shown."
   - "A single betrayal can cost at most one level of long-term trust; a pattern of betrayals costs more."
   - "After a big jump or drop in trust, the character reacts to that moment first, while long-term trust stays in the background."
   - "A failed trust-repair check now gets one automatic retry."

---

## 6. Ranked ship criteria & acceptance checks

**P0 — must hold or we don't ship**
1. **Short-term sources unchanged** apart from drift and the tier fix; changed tests listed in the PR.
2. **Tier fix (D4)** as v4: full −100..100 table, ±6/±7 reachable, 0..±5 equal `bondTierFor` for |v| ≤ 89, bar bounds equal tier bounds, no trust call site on the bond tier function, const bounds.
3. **Two-speed drift math** as v4 (thresholds 10 / 3, change-counter reset and saturation, frozen while armed, fade numbers 52 / 157 / 187 / 67 / 187), plus `turnsSinceTrustBreach` advancing every turn including while armed. Drift is driven through `applyMoodDecay()` in the test: after 10 active-mode quiet turns, idle drift fires on the 3rd quiet turn after the idle threshold, and the breach clock equals the number of `applyMoodDecay()` calls (catches drift placed inside `applyShortTermDecay`, which returns early at relationship_dynamics.dart:124-132).
4. **No double counting.** v4 cases (judge-only ticks; 20 swipes of the first post-upgrade reply at counter phases 0/1/2 equal one send; rewind/delete-tail into pre-upgrade stamps re-seed; old .fpchat import then regen; new chat with card trust 80 starts at 0) **plus**:
   - **No-baseline regen:** chat whose earlier replies have no realism_state, trust 85, regen 20 / 56 / 150 times → long-term and all counters equal one send (hostile repro).
   - **Legacy reply without `trust_pre_judge`, no baseline:** regen, swipe back to the legacy variant, regen again ×10 → at most the first replay's tick.
   - **Regen or swipe on a breach turn** (long-term level ≥ 1, breach by judge −40 or promise −22): with a baseline, and again with no baseline (`trust_pre_judge`), the four cap fields equal their pre-turn values; ×10 → no double step-down.
   - **Cancelled or failed judge:** `turnsSinceTrustCheck` not ticked, no accrual, no `trust_pre_judge` written.
   - **Promise breach, then regen of the next reply:** promise −22 applied by the post-generation promise pass (post_gen_passes.dart:199) after reply k's stamp (realism_dance.dart:207); regenerate reply k+1 (the repair turn), with and without a baseline, 1:1 and group first reply → cap fields, breach clock, latch and short-term as after one generation of k+1; same swing.
   - **Group first-reply regen ×N** (no baseline, the common group path: no earlier same-sender stamp, regen_baseline.dart:88-97): N = 20 and 56 → the member's slot keeps long-term, counters and cap fields equal to one send, short-term and latch equal the pre-judge values, other members untouched. Also proves the group save at regen_baseline.dart:195 persists the undo.
   - **Repair turn, no baseline, regen repeated (hostile r4):** breach, then a repair turn with an accepted apology (+60 and +25), no earlier realism_state → regenerate the repair reply 5 and 20 times with swipe-backs → short-term, latch, long-term, counters and cap fields equal one generation each time; recovery not re-added. Rejected apology (0): accrual ticked at most once. Same for a **group member's first reply** that is a repair turn. The group first-reply e2e (above) also runs once as a repair turn (plan Phase 3). The repair reply carries `trust_pre_judge` with `pendingTrustRepair: true`.
   - **Clamped revert:** short-term 0, first reply judged −200, no baseline → regen → short-term 0 and `pendingTrustRepair` false; ×5 → same.
5. **Partial-map restores (NEW-1).** Unit, 1:1: state LT 400, counters 2 / 2 / 22, cap fields non-zero, trust 60; `restoreFromMessageState(rejectedTurnRewindPatch(...))` and `restoreFromMessageState({'turnsSinceDecayCheck': 3, 'spatialStance': 'x'})` → all eight unchanged. Full stamp without the keys → seed / 0 / 999. Full stamp with the keys → exact values. Group e2e (three members, real ChatService, in-memory DB, modeled on tests-r2/v4_group_e2e_test.dart): regenerate a member's reply that has a previous stamp → that member's slot keeps LT 400 / 2 / 2 / 22; other members untouched. Reprocess the tip → trust values equal the rescored result, not the pre-reprocess cadence.
6. **Persistence.** Reopen roundtrip of all eight columns; stamps carry all eight; export / import / fork keep them; reprocess restores them.
7. **Groups.** v4 Flora/Ben drift test, per-member latch pause (including try-again), single long-term accessor in prompt / sidebar / phone JSON, explicit values for new members.
8. **Migration.** v75 fixture (trust 85, −40, 0, 95, plus −250 and 900 from Bug Hunter's run): eight columns, seeds 85, −40, 0, 95, −99, 99; `turns_since_trust_breach` 999; a pre-upgrade **group** member slot with no cap keys loads `turnsSinceTrustBreach` 999 and its first breach gets full protection if its long-term is at level 1 or higher; reopen with edited values (700) does not reseed; schema-repair path adds columns and seeds only if it added `long_term_trust_score`.
9. **Recovery.** v4 checks (−20 not −19, no multiplier, R5 one retry / cancel re-arms, repair turn skips relationship eval, drift paused and accrual skipped while armed, clamp-edge no swing).
10. **Breach cap (D10).** Unit: breach at L5 (800) then 400 quiet turns → 575 (L4) with rejected and with +30 apology; second breach inside the episode ends protection; breach within 600 turns of the previous protects one level less; breach after 600 turns gets full protection; non-breach letdowns totalling −15 end the episode; short-term back to tier ≥ −1 ends it; level ≤ 0 → no cap; re-arming while armed is not a breach. Simulation-level regression test reproduces the sim_v5_cap.ts table rows (hot/cold from 0 and 800 at phase 30, single betrayal, hostility A/B/C) within ±25 points.
11. **Swing derivation incl. promise breaches.** v4 cases plus: promise −22 then accepted +25 → fresh down on the repair-turn reply, fading (eased) on the next; rejected → fresh for 3 prompts then fading; legacy repair point without `trust_pre_repair` → excluded; `trust_pre_repair` written on every repair turn (accepted, partial, rejected) and replaced by reprocess.
12. **Prompt identity.** Long-term level 0 and no swing → reply block byte-identical (tier-name exception asserted); judge and repair prompts byte-identical in every state.
13. **Real-model tone A/B (ship check, once, manual).** Combos 3 (fresh, eased, age ≥ 6) and 4 from 4.8.5. Fixed card and a fixed 12-turn transcript per combo; arm A = v4 order (long-term last, tail at |tier| ≥ 2), arm B = v5 order. 10 replies per arm per combo on two models (the team's default local model and one hosted model), temperature 0.8. Blind rating by two raters (one human on the team, one judge model) on "the reply's openness matches the short-term state", 1–5. **Pass:** arm B mean ≥ arm A mean on every combo and ≥ 80% of arm B replies rated ≥ 4. Results go in the PR description. If it fails, revise wording and rerun before ship.

**P1 — core feature acceptance**
14. Ladder unit tests (floors, gaps, default list, symmetry, progress, "Neutral", clamp).
15. Accrual tests (bands 14/15, 49/50, 79/80, rates 7/14/21, every 3 judged turns, skipped while armed, cap floor applied only to negative steps).
16. **T-pace** as v4 (sparse and dense rows ±3 turns, bond-cliff match), plus the residual-cliff rows from 4.5 asserted as documented (+2 every 12 → L1 ≈ 522).
17. Farming / drain tests as v4, plus the nudge-parking numbers asserted as documented (accepted behavior, not a failure).
18. **Template selection matrix:** long-term (−5, −1, 0, +1, +5) × short-term tier (−5, −2, −1, 0, +1, +2, +5) × swing (none, fresh down, fresh up, fading down, fading up, eased): order long-term → behavior → swing/fading; long-term suppressed while fresh; tail at |tier| ≥ 1 with opposite signs; neutral short-term line at tier 0 with long-term ≠ 0; old bond-sentence clause never together with any long-term clause; no digits.
19. Golden prompt snapshots for every 4.8.5 combination, 1:1 and group speaker.
20. Milestones as v4.

**P2 — UI / docs**
21. Widget + golden for both rows (1:1 and group member), web bar and absence tolerance.
22. Manual click-through (desktop + phone/web): new chat 0/0; raise trust, long-term moves every third judged turn; leave trust alone: short-term holds ~10 turns then drops 1 per 3; break a promise → banner → next reply ends "badly shaken" → accept the apology → following reply has the fading line, long-term unchanged; break trust hard at a high long-term level and stay cold → long-term drops at most one level; swipe the apology repeatedly → no change; restart mid-swing → same prompt; regenerate in a chat imported without stamps 10× → long-term unchanged; open a pre-upgrade chat at 95; export/import; fork to group; group with two members in different states; delete-tail across the upgrade boundary.
23. Docs and release-note lines from section 5.

**P3 — post-launch**
- "Trust repaired" chip; hysteresis on level drop; bond's own latent issues (regen revert ticking bond's counter; hydrate resetting bond's decay counter); long-term trust seeds on cards/groups; top-of-ladder speed after play.

---

## 7. Remaining questions and defaults

Defaults: drift two-speed (10/3, window 10); accrual 7/14/21 every 3 judged turns; swing ≥ 14 measured, fresh 0–2, fading 3–5, pre-repair split; seeds once in migration; recovery unchanged with one retry; **breach cap one level, step-down window 600 turns, hostility release −15**; prompt order long-term → short-term → swing; baseline v1.7.2 → 76.

Needs the user:
1. **Active drift equals bond's pace, not faster** (unchanged from v4; faster brings the cliff back).
2. **Cap residual and step-down window (dial `kTrustBreachWindow`, default 600).** (a) From long-term 0 with long alternating warm/cold phases (75–150 turns each) the cap ends 2–3 levels above no protection (L1–L2 vs L−1–L0). (b) The cap's memory is 600 turns, so when breaches are 600 or more turns apart each one gets full protection again and long-term trust plateaus near 1000 (L6), against about 123 (L1) with no protection. Bounded, not a runaway, and consistent with "at most one level lost per betrayal", since each of those betrayals is a separate, long-spaced event. Accept both (default), or change the window: a longer window reduces (a) but makes (b) start later; a shorter one does the reverse.
3. **Nudge parking.** A +1 every ≤ 10 turns holds a parked chat's short-term and climbs long-term to L7 (186 turns from +80). Accept (default), or require a change of ≥ 2 to reset the window and bring back the +1-earner cliff?
4. **Top of the ladder** (trust L7 at 189–471 turns vs bond's top at 315–651).
5. **Drift on existing chats** (default all chats).
6. **Swing definition** (≥ 14, 6 user turns).
7. **Bond's own latent bugs** — fix in this change or follow-up?

---

## 8. What I could not verify
- No app run, test suite or migration run by me. Bug Hunter executed the v4 prototype (group e2e, unit, real-DB migration) and the NEW-1 fix; hostile's sims and mine are models of the code's rules.
- The cap, the `trust_pre_judge` undo, the legacy-reply tick suppression and the `trust_pre_repair` split are simulated or code-read, not prototyped.
- The group host regen save point for the `trust_pre_judge` undo: regen_baseline.dart:73-77 loads the speaker and :195 calls `saveScalarsIntoGroup(regenSpeakerSid)` [V by reading]; behavior proven by the group first-reply regen test (6 P0#4) during the build.
- The per-speaker message resolver for the group swing derivation [U].
- Token costs are estimates; older builds and unknown .fpchat keys.
- Line refs re-checked against origin/Rawhide f5d980173 on Dec 12, 2026 (no newer commits).

---

## 9. Review traceability

| Review item | Severity | Resolution | Where |
|---|---|---|---|
| Hostile M1 / Bug Hunter MF2: swipe, regen, rewind, import double-count | HIGH | Own counter advanced only by the judge; missing key re-seeds from stamp trust ±99; bond revert cannot tick it; P0#4 | 4.3, 4.9, 6 |
| Hostile M2: sparse earners cliff | HIGH | Two-speed drift; dead-zone and pause rejected with numbers; sparse rows in T-pace | 4.4, 4.5 |
| Hostile M3 / BH nit 4: apology wipes the betrayal swing | HIGH | Repair never creates or replaces a swing; moves down swing to fading; "weighs more" kept only on non-repair swings | 4.7 R3, 4.8.3-4.8.4 |
| Bug Hunter MF1: group drift and swing ageing discarded | HIGH | Drift writes the speaker slot, pause reads stored latch, swing derived (no write path); both realism_dance and reprocessor | 4.5 |
| Bug Hunter MF3: 1:1 reopen loses swing and counter | HIGH | Swing derived from stamps; three counters get columns; hydrate and saver | 4.1, 4.8.3, 4.9, 5 |
| Bug Hunter G1: R5 unbounded | MED | One retry per breach, cancel always re-arms | 4.7 R5 |
| Bug Hunter G2: NULL sentinel fragile | MED | NOT NULL DEFAULT 0, seed once in migration only when the column was added, no seeding on load | 4.1, 5 |
| Bug Hunter G3: group readers need seed fallback | MED | Single accessor with seed default; explicit 0 for new members | 4.9 |
| Hostile MED 1: applied delta means two things | MED | Latch = requested delta before ±100 clamp; swing = measured post-clamp movement; both tested | 4.7 R2 |
| Hostile MED 2: contradictory platonic lines | MED | Bond-sentence clause skipped when long-term level ≠ 0 or swing; combo 6; matrix test | 4.8.2 rule 6, 4.8.5 |
| Hostile MED 3: group write path unspecified | MED | Same as MF1 | 4.5 |
| Hostile MED 4: −200 drains long-term vs R4 | MED | R4 reworded; numbers shown; option and question 2 | 4.7 R4, 7 |
| Hostile MED 5: seed rules conflict | MED | One seed rule, four uses, explicit 0 for anything new | 4.1, 4.9 |
| Hostile nits: Q4 open; level 0 label; counter mismatch wording; judges "swing"; absolute wording; "abandoned"; tier bounds const; rounding; delete-tail test | NIT | Q4 now question 4 with numbers; "Neutral" label; "judged turns" wording; judge changes cut; alternating-swing risk noted; idle chats do not move; const; rounding via round(); delete-tail in matrix and P0#4 | 4.2, 4.3, 4.5, 4.6, 4.8, 4.9 |
| Bug Hunter nits 1-3, 5-10 | NIT | Missing-counter rule picked (0, with reason); "right now" removed from long-term text; judges untouched; promise swing window; silent members age by user turns; early long-term clause noted; downgrade documented; abort tick noted; token impact | 4.8, 4.9, 5 |
| Six wrong refs | — | relationship_dynamics.dart:35,37-39 (counter, trigger); relationship_service_test.dart:144-147; relationship_dynamics.dart:121-136 (per-speaker counter); group_member_seed.dart:39 (+:35-38 note); hydrate session_scalars.dart:72-83 resets counters; realism_dance.dart:141 vs :144-147 and reprocessor.dart:196-197 | 1.1, 2, 4.5 |
| Hostile v1 cuts | — | Applied: derived swing; one fading template and one long-term clause; no R3 multiplier; no R2 repair line; no judge-prompt additions; one multiplier. Kept: drift, ladder, tier fix, long-term row, R5 | 4.3, 4.7, 4.8 |
| **Round 2** | | | |
| Bug Hunter r2 NEW-1: missing-key rule wipes LT and counters on partial-map restores | HIGH (data loss) | Seed/zero rule only for full maps (contain `trustLevel`); partial maps keep current values and still write the group slot; trust keys out of `captureCadenceAndFeelings`; P0#5 | 4.9, 6 |
| Hostile r2 MF1 residual: no-baseline regen re-ticks | HIGH | `trust_pre_judge` stamped and undone at regen_baseline.dart:116-118; one-shot tick suppression for legacy replies; P0#4 | 4.3, 4.9 |
| Hostile r2 NEW-1: broken-promise swings never fire | HIGH | `trust_pre_repair` on the repair turn; breach part counted, recovery part excluded; eased needs swing age ≥ 1; P0#11 | 4.8.3 |
| Hostile r2 NEW-2: halving ratchets | HIGH | Halving dropped (user); per-breach cap with step-down; simulated incl. period sweep; residual stated | 4.7 R4, 7 |
| Hostile r2: tone structure leans long-term | MED | Long-term first, short-term and swing last; tail at |tier| ≥ 1; platonic neutral line; real-model A/B ship check | 4.8.2-4.8.5, 6 P0#13 |
| Hostile r2: "parking is still bounded" false with nudges; residual cliff > 10 turns | NIT | Wording corrected with numbers; cliff rows documented; question 3 | 4.5, 7 |
| Bug Hunter r2 notes: list every group trust writer; repair pass needs columns | NOTE | Writers listed in 4.9; schema-repair mirror in 5 | 4.9, 5 |
| **Round 3 (hostile v5)** | | | |
| Plan 2.6 put drift and the breach clock in `applyShortTermDecay` (early return :124-132) | HIGH | Plan 2.6, file map and Architecture now use `applyShortTermTrustDrift()` from `applyMoodDecay` (realism_restores.dart:161-162), as 4.5; drift test driven through `applyMoodDecay` | plan 2.6, 6 P0#3 |
| Pre-upgrade group members read breach clock 0 | MED | Dedicated breach-clock getter defaulting to 999; slot test | 4.1, 5.5, 6 P0#8 |
| Missing cap/no-baseline regen tests | MED | Breach-turn regen, cancelled/failed judge, promise breach + next-reply regen, group first-reply regen ×N | 6 P0#4 |
| Group save point [U] | — | Read at regen_baseline.dart:195; proven by the group first-reply test | 4.9, 8 |
| "No ratchet at every period" false past 600 turns | wording | Stated honestly: full protection per breach when breaches are ≥ 600 turns apart, plateau near L6; dial in question 2 | 4.7 R4, 7 |
| Clamped `trust_delta` revert on no-baseline regen | hardening | `trustLevel` and `pendingTrustRepair` added to `trust_pre_judge`; clamp test | 4.1, 4.9, 6 P0#4 |
| **Round 4 (hostile v5 fixes check)** | | | |
| Repair turns never write `trust_pre_judge` (repair dispatch skips the relationship judge), so no-baseline regen of a repair reply re-applies recovery | HIGH | Same nine-field stamp written at the start of the repair dispatch, before the latch is consumed (realism_judges.dart:149-155); `kRealismPreTurn` not reused (pre-drift, on the user message, absent when realism is off); plan out-of-scope "pre-existing no-baseline repair-recovery revert" removed; repair-turn no-baseline regen test, 1:1 and group first reply | 4.1, 4.9, 6 P0#4, plan 2.10a |
| **Round 3 (Bug Hunter r3)** | | | |
| `.fpchat` core key set | plan | Eight keys added to `kFpchatRealismStateCoreKeys` (fpchat_format.dart:30-66) | 4.9, plan file map, 3.5 |
| `v14_to_current_upgrade_test.dart` :124, :142 hard-code 75 | plan | Edit to 76, listed as `approved-test-change` | plan 1.6 |
| `getGroupTrustRepairPending` missing from plan | plan | Added to plan 2.7 and file map | 4.5, plan 2.7 |
| Repair-path seed has no home | plan | Backfill hook in `database.repair.dart` (:71-73 pattern); repair test through `instance()` / `ensureSchemaIsRepaired()` | plan 1.4 |
| No real group send e2e | plan | Flora/Ben group send e2e added | plan 2 |
| MF2 tests with hand-built stamps; reprocess without state change | plan | `RealismSnapshot.capture()` or e2e, assert eight stamp keys, reprocess test changes cap/long-term between passes | plan 3 |
| Greeting baseline counts as a judged tick | note | Documented; first accrual one user turn early; unchanged | 4.3 |
| "First breach gets full cap" only at long-term level ≥ 1 | wording | Qualified | 5.3, 6 P0#8, plan upgrade check |
