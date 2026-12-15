# Group presence context experiment results

## Checkpoint summary

| Checkpoint | Status |
| --- | --- |
| Synthetic baseline and live rig | **Complete.** Baseline request leak reproduced, intended assertion failed before the fix, and the local engine reached readiness with Vulkan and 25 GPU layers. |
| Core reply history | **Complete.** Both flag modes passed the individual reply paths described below. The post-correction combined run passed 37 on 2026-12-15. |
| Shared recap | **Complete.** Flag-on leak reproduced, flag-off control passed, and the post-fix flag-on witness and absence assertions passed. |
| Retrieval, journal, growth, and reopen lanes | **Complete (2026-12-15).** Legacy shared recall, stale per-member windows, journal citations, growth rings, state-judge inputs, lore recency, and stamp persistence across reopen are filtered for the returning member; witness controls pass in every lane. |
| Live comparison | **Inconclusive.** 20 flag-off repeated-speaker replies and two alternating warmups. The measured alternating, flag-on, and long-history conditions are open. |
| Remaining paths and release | **Open.** At-work presence, swipe/variant state, tail-edit citation invalidation, 1:1 dedicated Continue and regen checks, import end-to-end, and the opt-in release gate. |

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

The completed flag-off repeated-speaker condition recorded 20 replies after warmup. Time to first published reply chunk was 24,374 ms median and 25,113 ms p90, with a range of 23,587–25,644 ms. The run stopped after two alternating-speaker warmups and recorded zero measured alternating replies. It recorded zero flag-on or long-history comparisons. The performance decision remains inconclusive.

## Phase 2 memory-lane closure (2026-12-15)

Two fixtures were appended to `test/services/chat/group_presence_context_test.dart`: a normal-feature long fixture (retrieval, journal, and growth enabled together on a 70-message stamped session) and a reopen round-trip. Every lane carries a positive witness control and an absent-member absence assertion, with paired flag-off controls.

**Retrieval.** The write side already masked each member's embedded windows by attendance stamps (`WindowFiler` with `presentLineMasks`). The read side did not check: a shared recall window in the legacy `group_<id>` pool citing the missed range reached the returning member's prompt, as did a stale per-member row from before masking, and the query tail was built from the raw transcript. Fix: `turn_rag.dart` screens same-session windows whose cited positions include a row the speaker's view knows missed, and builds query text and the quote-seeking cue from the view. Positions outside the loaded window stay readable; cross-chat windows are untouched.

**Journal.** Cards citing missed rows reinjected into the owner's prompt, including verbatim expansion quotes. Fix: citation-gate filter at the `buildJournalBlock` input and on the hot-line card list, keyed by the existing `sourceMessageIds`. Cards with no parsable citations stay readable.

**Growth.** Rings grown from missed scenes injected through the ring block and the bogey scene note. Fix: citation filter in `growth_service._visibleRings`, threaded through `resolvedGrowthBlock`. The `effectivePersonality` scene path stays unfiltered; with a Living Worlds scene active the growth block already never reaches the turn through this door.

**Realism helpers.** Fixture evidence showed the returning member's turn fired a presence probe containing the missed line, and state judges read the raw tail through their transcript suppliers. Fixes: `RealismGraph.turnTranscript` carries the turn's speaker view, set where the view is constructed, and the eval, judge, core, memory, and injection wiring suppliers read it when set; the lore recency scan reads it too. The scene-level presence probe is deliberately exempt — it reads the raw tail to decide whether the member returned, and its only output is the return itself, not a scene fact. State judged from a missed scene therefore stays out of the returning member's evaluation. Helper requests carry no reply slot key (asserted). Documented consequence: expression classification on flagged group turns reads the member's view, so its reading of the member's own just-generated reply lags one turn.

**Journal and growth writer input.** The maintenance passes still hand the shared window to the writer model, so a writer call for an absent owner reads missed lines; cards written that way cite those rows and are then never served to that owner through the citation gate. A per-owner window rewrite with citation remapping exceeded the phase timebox and was not attempted.

**Reopen.** Live sends persist both attendance keys, hydration restores them, and filtering still holds after `loadSession`: the missed scene stayed out of the returning member's post-reopen request and witnessed facts stayed in.

**Runs.** The full presence file passed 7 of 7 in both flag modes. The Phase 1 combined regression command passed 37 with the flag off. The hour-13 checkpoint command passed 105 with `--dart-define=GROUP_PRESENCE_CONTEXT_POC=true`. `flutter analyze` reported no issues on all touched files; `dart format` ran on touched files only. Under four concurrent test jobs the lead fixture failed its settle window in both modes and passed when the machine was quiet; CI concurrency on Linux should be watched on the first PR run.

**Still open for this phase's paths:** At-work presence, swipe and variant state, tail-edit citation invalidation, dedicated 1:1 Continue and regen baselines, portable import end-to-end with stripped stamps, structured director-message requests, and all Phase 3 live measurement.
