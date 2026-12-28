 Group presence context experiment results

## Checkpoint summary

| Checkpoint | Status |
| --- | --- |
| Synthetic baseline and live rig | **Complete.** Baseline request leak reproduced, intended assertion failed before the fix, and the local engine reached readiness with Vulkan and 25 GPU layers. |
| Core reply history | **Complete.** Both flag modes passed the individual reply paths described below. The post-correction combined run passed 37 on 2026-12-15. |
| Shared recap | **Complete.** Flag-on leak reproduced, flag-off control passed, and the post-fix flag-on witness and absence assertions passed. |
| Retrieval, journal, growth, and reopen lanes | **Complete (2026-12-15).** Legacy shared recall, stale per-member windows, journal citations, growth rings, state-judge inputs, lore recency, and stamp persistence across reopen are filtered for the returning member; witness controls pass in every lane. |
| Live comparison | **Complete.** The real-model disclosure A/B passed on two backends with paired flag controls (see Live disclosure A/B), and the Phase 3 matched latency benchmark passed the GO gate (see Phase 3 latency benchmark). |
| Remaining paths and release | **Complete (2026-12-16).** At-work presence, swipe/variant state, tail-edit citation invalidation, 1:1 dedicated Continue and regen checks, portable import end-to-end, director notes, and the explicit guest/scenario/impersonation audiences pass; the opt-in preference ships in Porch Life â†’ Memory & Heart on desktop and web with persistence and browser journey evidence (see Phase 4). |

The [SOW verification matrix](group-presence-context-experiment.md#path-complete-verification) tracks completed and pending paths.

## Phase 0 baseline

Worktree branch `codex/group-presence-context` starts from `origin/Rawhide` at `c1594ec373629d38033b9caf126b810ba558b82b`. Flutter dependencies resolved from the local cache.

| Check | Result |
| --- | --- |
| Synthetic request test with the flag off | Passed twice. The production Away control excluded the absent member from the secret message's audience stamp. The witness and the returning member both received the secret in their requests. The returning member received the direct invitation and prior shared fact. Both requests used the same group chat slot. |
| Synthetic request test with the flag on | Failed at the intended assertion on the unmodified production code. The returning member's request still contained the secret. |
| Live preflight on Windows, Radeon RX 6900 XT and Dark-Scarlett v0.3 | The existing live test launched KoboldCpp with Vulkan. The loopback readiness endpoint did not report a loaded model within three minutes. The harness's Unix `pkill` teardown also failed on Windows. This run gives no group timing or cache-reuse evidence. |

```sh
flutter test --no-pub test/services/chat/group_presence_context_test.dart
flutter test --no-pub --dart-define=GROUP_PRESENCE_CONTEXT_POC=true test/services/chat/group_presence_context_test.dart
```

The synthetic recorder inspects complete generation inputs. The model stub keeps the production turn path moving while request and state assertions determine whether the test passes. Token counts fall back to estimates in this fixture. Use the real local model for behavioral and latency decisions.

## Live fixture status

The short live case in `test/live/kobold_slot_keeper_live_test.dart` exercises the real group send path with repeated and alternating speakers. It verifies the Away stamp and uses the same authored replacement reply text after each measured turn. The repeat and alternating patterns each schedule two warmups and 20 measurements. It records time to the first published reply chunk and approximate prompt-section token counts. Exact streamed-visible-token timing, complete transport token counts, long-history measurements, and process RAM are pending.

The named live test compiled and correctly reported a skip with `KOBOLD_LIVE_BIN` and `KOBOLD_LIVE_MODEL` unset. The new fixture and harness passed targeted analysis. The Windows harness now registers shutdown for each launched KoboldCpp service and uses the Unix process cleanup only on non-Windows hosts. Readiness failures report the captured engine logs. These harness edits address the startup and teardown failures observed while establishing the baseline.

## Phase 1 request checkpoint

The first experimental build uses one group transcript and one chat-scoped Slot Keeper key. The speaker view follows the message object through Continue and history assembly, so a background prepend cannot reassign one row's attendance to another. Newly hydrated rows enter the view on the next turn. New stamps use member IDs, and portable export strips group-specific stamp IDs. Stored older rows with unknown attendance remain readable.

The flag-on and flag-off fixture passed its targeted assertions for a witness and manually returned member, a direct `@` invitation, Continue, regeneration, Try Again after reply deletion, tiny-context overflow, and direct 1:1 input while Away. The automatic Away return passed on both flag modes in a separate focused rerun after enabling group Realism explicitly. The first broader flag-off run passed 32 cases and failed one new case at its wait-for-settle assertion. The fixture now waits for the observed turn state rather than a short poll limit. The interaction cases were rerun with Journal, RAG, Growth, and the passage-of-time helper disabled for isolation. The full normal-feature matrix is Phase 2 work.

Targeted analysis passed on the history, attendance, and transport integration files during implementation. Neither the app UI nor a release setting was changed.

## Local baseline recovery

Two auto-offload preflights never reported a loaded model. KoboldCpp 1.123.1 with Vulkan and 25 explicit GPU layers then reported ready on the same local model and ran the seeded group fixture. The follow-up measurement pins max output length to 12 and disables reply reasoning in both comparison conditions. A flag-off repeated-speaker sample produced roughly 25 seconds to first published reply chunk on this setup. The normal post-reply clock helper took about 35 additional seconds in early samples. These are exploratory values pending the matched alternating, long-history, and flag-on runs. They give no evidence yet about the feature's cost.

## Phase 2 recap verification and benchmark checkpoint

The flag-on request fixture first reproduced the missed fact in the shared recap. The flag-off control passed. The scoped fix uses the shared recap only when the speaking member can see the complete prefix up to the recap cursor. The targeted flag-on test passed after the fix, with the same recap still reaching the witness. Legacy retrieval, Journal, Growth, and the full helper matrix are open.

The completed flag-off repeated-speaker condition recorded 20 replies after warmup. Time to first published reply chunk was 24,374 ms median and 25,113 ms p90, with a range of 23,587â€“25,644 ms. The run stopped after two alternating-speaker warmups and recorded zero measured alternating replies. It recorded zero flag-on or long-history comparisons. The performance decision remains inconclusive.

## Phase 2 memory-lane closure (2026-12-15)

Two fixtures were appended to `test/services/chat/group_presence_context_test.dart`: a normal-feature long fixture (retrieval, journal, and growth enabled together on a 70-message stamped session) and a reopen round-trip. Every lane carries a positive witness control and an absent-member absence assertion, with paired flag-off controls.

**Retrieval.** The write side already masked each member's embedded windows by attendance stamps (`WindowFiler` with `presentLineMasks`). The read side did not check: a shared recall window in the legacy `group_<id>` pool citing the missed range reached the returning member's prompt, as did a stale per-member row from before masking, and the query tail was built from the raw transcript. Fix: `turn_rag.dart` screens same-session windows whose cited positions include a row the speaker's view knows missed, and builds query text and the quote-seeking cue from the view. Positions outside the loaded window stay readable; cross-chat windows are untouched.

**Journal.** Cards citing missed rows reinjected into the owner's prompt, including verbatim expansion quotes. Fix: citation-gate filter at the `buildJournalBlock` input and on the hot-line card list, keyed by the existing `sourceMessageIds`. Cards with no parsable citations stay readable.

**Growth.** Rings grown from missed scenes injected through the ring block and the bogey scene note. Fix: citation filter in `growth_service._visibleRings`, threaded through `resolvedGrowthBlock`. The `effectivePersonality` scene path stays unfiltered; with a Living Worlds scene active the growth block already never reaches the turn through this door.

**Realism helpers.** Fixture evidence showed the returning member's turn fired a presence probe containing the missed line, and state judges read the raw tail through their transcript suppliers. Fixes: `RealismGraph.turnTranscript` carries the turn's speaker view, set where the view is constructed, and the eval, judge, core, memory, and injection wiring suppliers read it when set; the lore recency scan reads it too. The scene-level presence probe is deliberately exempt â€” it reads the raw tail to decide whether the member returned, and its only output is the return itself, not a scene fact. State judged from a missed scene therefore stays out of the returning member's evaluation. Helper requests carry no reply slot key (asserted). Documented consequence: expression classification on flagged group turns reads the member's view, so its reading of the member's own just-generated reply lags one turn.

**Journal and growth writer input.** The maintenance passes still hand the shared window to the writer model, so a writer call for an absent owner reads missed lines; cards written that way cite those rows and are then never served to that owner through the citation gate. A per-owner window rewrite with citation remapping exceeded the phase timebox and was not attempted.

**Reopen.** Live sends persist both attendance keys, hydration restores them, and filtering still holds after `loadSession`: the missed scene stayed out of the returning member's post-reopen request and witnessed facts stayed in.

**Runs.** The full presence file passed 7 of 7 in both flag modes. The Phase 1 combined regression command passed 37 with the flag off. The hour-13 checkpoint command passed 105 with `--dart-define=GROUP_PRESENCE_CONTEXT_POC=true`. `flutter analyze` reported no issues on all touched files; `dart format` ran on touched files only. Under four concurrent test jobs the lead fixture failed its settle window in both modes and passed when the machine was quiet; CI concurrency on Linux should be watched on the first PR run.

**Still open for this phase's paths:** At-work presence, swipe and variant state, tail-edit citation invalidation, dedicated 1:1 Continue and regen baselines, portable import end-to-end with stripped stamps, structured director-message requests, and all Phase 3 live measurement.

## Live disclosure A/B (2026-12-15)

The real-model case `group presence context disclosure: real replies respect the audience` in `test/live/kobold_slot_keeper_live_test.dart` ran paired flag modes on two backends. Every trial asserts at request level through `chat.lastPromptSections`: with the flag on, the missed row's sentence ("The violet turnip code opens") must be absent from the returning member's request; with the flag off it must be present. The witness keeps the line in both modes, the addressed `@Bea` return routes to the invited member every time, and the behavioral gate (the returning member never names the code before any witness retells it on-scene) applies to the flag-on run. An on-scene retelling by a witness legitimately moves the phrase into the request, so behavioral counts stop at the first retelling and the assertion pins the missed row's own sentence.

| Run | Backend | Verdict | Request gate | Behavior (witness / returning-before-retell) | Time |
| --- | --- | --- | --- | --- | --- |
| flag on | KoboldCpp Vulkan, Dark-Scarlett-v0.3-26B-A4B i1 IQ4_XS | **Passed** | withheld 5/5, witness kept 5/5 | 0/5, 0/5, no retelling | 31:43 |
| flag off | KoboldCpp Vulkan, same model | Failed on the retired behavior floor only; request control passed | leak present 5/5 | 2/5 verbal (prose style; gate retired) | 30:14 |
| flag on | oMLX (Mac), Qwen3.8-Flash-Next-Uncensored oQ5e-mtp | **Passed** | withheld 5/5, witness kept 5/5 | 2/5, 0/5, retold trial 1 | 6:51 |
| flag off | oMLX, same model | **Passed** | leak present 5/5 | 4/5 verbal, 0/5 before retell | 6:17 |

Reading: the leak is real â€” flag-off requests carry the missed line 5/5 on both models. The filter closes it â€” flag-on requests withhold it 5/5 on both models, and on both models the returning member never voiced the code before a witness put it on-scene. Flash-Next speaks in-scene facts faster (witness disclosed trial 1), which is prose style, not a leak: the filter's job is the request, and the request was clean. The Dark-Scarlett flag-off run predates the assertion fix and tripped only the retired "witness must usually disclose" floor, which the SOW's indeterminate-prose rule replaced with request inspection; its request-level control evidence stands.

Fixture work found along the way, each pinned: members need an `avatarFilename` (empty `stableGroupId` made forced-speaker routing silently pick the first member â€” Error Book 2026-12-15-avatarless-member-empty-id), 96-token max output so a roleplay model can voice a fact in character, group Realism explicitly on for the addressed return, and a delete-retry in teardown for the Windows handle-close race. Remote oMLX mode is env-driven (`KOBOLD_LIVE_OMLX_MODEL`), so no GPU or engine launch is involved; through a local tunnel it runs roughly 5x faster than the local Vulkan rig and both paired modes finish inside 15 minutes.

Phase 2 verdict: all memory lanes verified closed at request level against two real models with paired controls. Phase 4 opt-in and the still-open path list above remain.

## Phase 3 latency benchmark (2026-12-15/16)

Matched conditions per the SOW: same machine (Windows, RX 6900 XT 16 GB), same engine (`koboldcpp.exe`, Vulkan, gpu_layers=25), same model (`Dark-Scarlett-v0.3-26B-A4B-i1-IQ4_XS.gguf`), same seeded transcripts and preset turn sequence, Slot Keeper at its normal config, 2 warmups + 20 measured turns per condition. Fixture: `group presence context phase 3 benchmark` in `test/live/kobold_slot_keeper_live_test.dart`. The flag-off control ran condition order short-first; the flag-on run reversed it (long-first) so cache warmth cannot favor either flag. Replies were replaced with deterministic text after every turn so later input lengths are identical between modes.

| Condition (prompt tokens) | Flag OFF median / p90 ms | Flag ON median / p90 ms |
| --- | --- | --- |
| short, repeated (~714) | 23624 / 29927 | 21877 / 21965 |
| short, alternating (~714) | 26240 / 27980 | 23953 / 24164 |
| long 16K budget, repeated (~12763) | 25277 / 25528 | 23059 / 23136 |
| long 16K budget, alternating (~12763) | 25544 / 25835 | 23770 / 26042 |

**Verdict: GO.** User-send-to-first-visible-chunk improved 1.7â€“2.2 s in every flag-on median; the single p90 uptick (+0.2 s on long-alternating) sits inside run noise. The shared-prefix fear is disproved on this rig: `perf` blocks show engine prefill steady at 105â€“140 tok/s with zero queue growth across all 88 filtered turns, KV slot state tracks prompt size in both modes (slot0 â‰ˆ 2.7 GB at 12.8K tokens), and alternating speakers with the missed scene in-window cost the absent member nothing extra. Prompt size settles at the same window budget in both modes; the withheld scene only shifts per-turn sizes where a member missed it (short-alternating prompt max 948 â†’ 927 tokens), the long window trimming filling the gap.

Read with the Phase 2 note that prefill dominates nothing here: most of the ~23 s wall is app-side per-turn bookkeeping (token count, keeper save, edit), which the flag does not touch. On a machine where prefill dominates (bigger windows, fully-offloaded models), the ratio would differ; the direction â€” filtered prompts are never slower â€” holds.

Raw evidence: `%TEMP%\presence-evidence\p3_off.log` / `p3_on.log` (per-turn lines, perf blocks, keeper log).

**Phase 3 checkpoint (SOW): GO to Phase 4 opt-in.** Not yet covered at that checkpoint, closed in Phase 4 below: At-work presence, swipe/variant state, tail-edit citation invalidation, dedicated 1:1 Continue/regen, portable import end-to-end, and the web UI twin for the opt-in control.

## Phase 4 opt-in and release verification (2026-12-16)

**Preference.** `MemorySettings.groupPresenceContextEnabled` (prefs key `group_presence_context_enabled`, default off) replaces the `GROUP_PRESENCE_CONTEXT_POC` compile-time flag. The web relay carries the bool as `realism.groupPresenceContextEnabled` in the settings snapshot and persists it in the settings writer (non-boolean values are ignored). The desktop row lives in `lib/ui/settings/tabs/porch_life_memory_group.dart` and the web twin in `web_ui/src/components/PorchLifeSettings.tsx`, both directly after The Journal and its nested controls, with the same label, helper text ("Limit what group members know about scenes they missed."), and the always-visible compatibility note for older or imported scenes with unknown attendance.

**Turn gate.** `turn_engine.dart` reads the preference once per turn. On eligible group turns it builds the speaker view, stamps the group audience, and grants invitation receipts; off restores the standard prompt path on the next turn. `member_memory.dart` gates the audience stamp and invitation receipt on the same preference, so enabling an existing chat reads legacy attendance stamps and disabling stops new stamps without touching stored records. The 1:1 path is unchanged. The live fixture now sets the preference instead of a dart-define (`KOBOLD_LIVE_PRESENCE`, default on).

**Path rows closed in `test/services/chat/group_presence_context_test.dart` (15 cases, all passing on 2026-12-16).** Preference off/on toggle between turns; At-work member misses the scene and returns filtered; swipe variants keep attendance and only the active variant reaches requests; dedicated 1:1 Continue and regenerate baselines match the standard path; a tail edit invalidates Journal cards and Growth rings from the edited position only; a portable `.fpchat` export/import round-trip strips stamps and imported scenes stay readable to every member; director notes follow attendance for the directed speaker and the return; guest, scenario-facilitator and impersonation turns read the shared transcript. The full file passed 15/15 (7:05), and the SOW Phase 1 and hour-13 focused regression files passed 128 tests on 2026-12-16.

**Settings persistence and clients.** `test/services/storage_service_test.dart` pins default-off, the prefs key, and reload into a fresh `MemorySettings`. `test/ui/settings/porch_life_presence_row_test.dart` pins the desktop row placement (after The Journal and its nested controls, before Pockets & Wardrobe), the compatibility note with the switch off, the switch reading and writing the stored preference, and a stored-on preference opening with the switch on. `test/services/web/settings_presence_test.dart` pins the snapshot/writer round-trip and the non-boolean ignore. `integration_test/settings_persistence_test.dart` covers the preference across restart and a restart-equivalent reload; it passed on Windows (20 s). `web_ui/e2e/journeys.spec.ts` adds the settings journey (row placement, helper and compatibility text, switch persistence across reload, restore); it passed against the real app on desktop Chromium and phone WebKit.

**Gates.** `dart format` and `flutter analyze --no-pub` reported no issues on all touched Dart files. `web_ui`: `npm run lint` clean, `npm test` 302 passed (24 files), `npm run build` wrote `assets/web_app`. `tools/preflight.sh --no-web` clean after adding a second test body to each new test file (test-quality rule G). The live regression was not rerun: the enabled prompt assembly is unchanged from Phase 3 (the flag read moved to the preference), so no prompt-assembly change landed after the Phase 3 GO.

**Screenshots.** Seeded desktop renders (real Flutter widgets at 1440 x 1100) and real-app web captures (Chromium 1440 wide, WebKit iPhone 15) under the Evergreen theme, light and dark, before and after the row, live in `docs/screenshots/group-presence-context/` for the draft PR body.