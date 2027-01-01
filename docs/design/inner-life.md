# Inner Life

**Status** — Integrated behind an opt-in switch on desktop and web. The [phase 7 report](inner-life-phase7.md) covers the 30 paired conversations, recovery attempts and visual checks. The mixed scenes did not establish a clear preference for enabling it. Performance tuning is deferred.

**Goal** — A character can celebrate your success, quietly dread what it means for them, and choose when to bring it up. The worry can ease without erasing the happiness. Ordinary conversation should still feel ordinary.

**Cost contract** — Zero new model calls. Both switch positions use the same evaluation prompts and schemas. Use only the accepted mood reading, the current speaker’s prior state and topic overlap for recalling or resolving a concern. Dart can add one short cue to the reply that was already scheduled.

**Decision** — Retire both optional response formats. One prompted a retry. The other changed the primary emotional judgment even with equal request counts. The [local rules](#3-preserve-the-existing-judgment) avoid both sources of interference.

## 1. What a player should experience

Consider a reserved partner who learns that you got a job across the country. Here is one way the scene could unfold.

| Scene | Existing mood | What else they carry | What the player might notice |
| --- | --- | --- | --- |
| “I got the job. I move next month.” | Strong pride | Moderate fear of losing everyday time together, private | They celebrate, then ask how soon you leave. |
| You start choosing a restaurant. | Joy | Fear is still present | They pick the place you went on your first date. They need not mention the move. |
| A friend joins you. | Amusement | Fear stays private | They tell the friend the good news. The friend has no privileged knowledge of the worry. |
| Later, alone, you ask about the distance. | Tenderness | Fear becomes open to discussion | They might ask whether you'll still have Sunday mornings together. |
| You work out a plan you both like. | Relief | The worry eases or resolves | The subject stops intruding. A later genuine setback can create fresh worry. |

A different character may admit the fear immediately. Another might have no doubts at all. The engine should also support quiet positive complexity, such as gratitude underneath embarrassment, affection during an argument, or relief mixed with excitement. A successful simulation sometimes produces **no outward sign** of a secondary feeling.

### Scope of the first release

- One existing primary mood plus **up to two** secondary feelings per character per chat. A secondary feeling can exist while the outward mood is neutral.
- Each secondary has its own cause, strength, visibility and lifetime. An unanswered concern is a still-active feeling with a concrete cause. It can return when the topic comes back.
- A secondary can influence a choice, a hesitation, an act of care or what goes unsaid. It never forces a confession, cooperation, forgiveness or a plot event.
- No new score bars, permanent grudges, personality taxonomy, inferred facts about the user's mind, off-screen events or separate memory store. Long-term associations that resurface months later belong in a later Journal design.
- V1 keeps the existing mood as the **lead emotion the character expresses**. Private feelings live in the secondary slots. A calm exterior with strong private fear is possible. A fully independent simulated public mask for every primary emotion is outside this first release.

## 2. Fit with the current engine

The existing [mood design](mood-with-bite.md) already models inertia. [MoodState and applyMoodJudge](../../lib/services/chat/mood_physics.dart) own the label, intensity, cause and held count. [Mood effects](../../lib/services/chat/mood_effects.dart) turn them into behavior. Standing Mood adds context from needs, time and weather. A fixation can already occupy the character's thoughts.

Keep those contracts. Put the two secondary slots beside MoodState in the Realism registers. Do not overload the primary cause, the fixation, the inter-character relationships map, or a Journal entry. Avoid copying the primary mood into three separate sources of truth.

### One turn, in order

1. At the existing pre-turn capture, save a deep snapshot before any skip, evaluation or other mutation. Pin the session, reply attempt and speaker. Use the same speaker-visible transcript the judge already receives.
2. After time-skip settling, pin the speaker and turn for the existing evaluation. The feature switch must leave the judge inputs unchanged.
3. Apply the existing mood result through normal processing, including verification where enabled. Once the result is accepted, the local rules can update this speaker’s two slots.

4. Use the resulting state for the existing reply. Keep the update provisional until the turn succeeds. Only the speaking character gets their own cue.
5. On acceptance, persist the after-state with the existing message variant and session save. Post-generation can restamp state but cannot judge or age a second time. On cancel, stale response, failure or rejected variant, restore the appropriate snapshot.

### Call budget by path

Counts below cover the pre-generation judges only. Existing verification, provider recovery, normal reply generation, clock and post-generation work retain their own scheduling.

| Existing path | Current scheduled work | Inner Life piggybacks on | Added calls |
| --- | --- | --- | ---: |
| Standard | Relationship, emotion, narrative | Emotion only | 0 |
| One-Shot | One fused evaluation | Emotional fields inside that evaluation | 0 |
| Trust repair | Repair, then emotion and narrative, including the existing conditional repair retry | Emotion only, even when One-Shot is selected | 0 |
| Director Mode | Directed speaker's scene mood evaluation, with optional desire | Same scene evaluation, whether Afterglow is on or off | 0 |
| Director verification | Existing individual or batched verification when enabled | Consume the final accepted result once | 0 |
| Continue, load, swipe selection, edit, delete, time controls, sidebar | Existing work only | Restore, render or settle locally | 0 |
| Realism off, unjudged speaker, unsupported card or skipped evaluation | No eligible mood result | Nothing | 0 |

Preserve Auto/On/Off routing and existing local backend choices. Never turn on Realism, the clock, the Journal, verification or any other feature to satisfy Inner Life.

## 3. Preserve the existing judgment

Standard, One-Shot and directed mood checks ask the judge to weigh both sides of a change when both matter. The same twelve-word `emotion_cause` can hold “proud of them but worried about the distance.” A held primary mood can keep its previous cause while Inner Life reads the new explanation. The [contrast rules](../../lib/services/chat/inner_life_language.dart) check either clause for the speaker’s feeling and prefer the side that contrasts with the dominant mood. A promotion or move alone triggers nothing. Enabling the feature never reinterprets an existing reply.

Dreams stay in the transcript. Reply history labels them as dreams. Recent exchange windows for Realism skip them and use the preceding waking messages within the same speaker’s visible history. A dream also cannot break the chain of prior mood readings.

Both switch positions use the same prompts, shared prefix, schemas, token limits, verification and recovery behavior. When a group window includes earlier user turns, standard and One-Shot judges receive a boundary immediately before the latest user message. This helps separate an updated plan from earlier proposals and other speakers’ choices. The group correction applies with Inner Life off too. A callback belongs to one session, attempt and speaker. It runs at most once on the accepted result. No private state is needed to score a relationship or mood.

The [local rules](../../lib/services/chat/inner_life.dart) check the parsed emotion and intensity against the applied mood. A missing or unusable reading cannot age the slots. The English wording of the accepted mood cause can identify a distinct secondary feeling, for example fear in “pride masks the terror of losing our shared home.” If the cause gives no clear secondary feeling, a strong prior mood can linger through a change to the opposite emotional tone. Relief and the end of the prior feeling suppress that fallback. Losing a routine does not automatically undo pride. A repeated cause can preserve the subject across brief reactions. The local rules consider up to four consecutive stamps of the same mood from that speaker, within the last 16 visible messages.

The engine uses limited English cues for concealment, openness, strengthening, easing and resolution. Resolution normally needs the existing label, an ending and topic overlap with the cause or scene. A relieved reading that explicitly ends a threat can also settle related sadness or anxiety when the explanation names the topic or the current turn explicitly confirms that subject is safe again. Low trust and other scores never create a feeling. These rules can miss paraphrases or misread ambiguous language. They cannot correct an inaccurate primary reading. There is no additional pass to fill gaps.

## 4. How feelings live and fade

The intensity bar shows how strongly a character feels something now. A separate lifetime controls how long the subject can still matter. A character can feel calm after a few exchanges and still be afraid of a separation when the move comes up again.

[Feeling](../../lib/services/chat/inner_feeling.dart) tracks accepted readings for that speaker and elapsed story days. A feeling expires at the first limit reached. These are defaults chosen for the simulation. A relevant resolution can end a feeling earlier.

| Secondary feeling | Accepted readings | Story days |
| --- | ---: | ---: |
| Embarrassment | 4 | 1 |
| Ordinary reaction | 8 | 2 |
| Disappointment | 10 | 3 |
| Pride or excitement | 18 | 5 |
| Jealousy or insecurity | 30 | 7 |
| Grief or heartbreak | 84 | 14 |
| Fear or worry about losing someone or separation | Until resolved | Until resolved |

The existing version 1 slot keeps its cause, strength, disclosure and short reminder cooldown. Two additive fields preserve age through reload, group handoff and variant selection. For old slots, the previous quiet count supplies the known reading age and elapsed days start at zero. An empty slot stays empty. The transient reply cue disappears on reload.

```json
{"v":1,"A":{"feeling":"fear","level":1,"share":"private","why":"scared of losing him","quiet":3,"turns":8,"days":2}}
```

### Deterministic rules

1. Strength eases one step every four accepted readings or each story day, down to mild. Stronger evidence about the same subject renews its lifetime. Easing alone never renews it. A definite cancellation of the move with a relieved reading can settle a relocation concern. A fear of losing a person needs a resolution about that person. Losing a possession follows the ordinary lifetime.
2. Retain up to two distinct feelings. Hide a lasting feeling while it leads. Fear and worry about the same separation share one slot. An arriving separation concern can replace a passing fear with the same label or use a slot that expired on this reading. A direct fear of separation may also carry across a return to calm even when it was mild.
3. The story clock ages enabled members once. A [long skip](../../lib/services/chat/long_skip_settle.dart) settles the primary mood without charging additional days. The clock event records the affected owners for rewind. Real-world time has no effect.
4. Changed feelings have first priority for the single reply cue. A topic from the accepted cause or visible user turn can remind the character of a lasting feeling after three quiet readings or a story day. A reminder keeps the original intensity and expiry schedule. A moderate or strong reaction can still get the original second-reading cue. The current speaker's primary mood is excluded. Ties favor strength, then slot order.

### What reaches the reply

[EmotionInjection](../../lib/services/chat/prompt_injection/emotion_injection.dart) can place one canonical label in the existing Realism state after the conversation fits. Use the existing history token count and subtract any retrieved memory cost before inserting the hint. Skip it if the final window lacks room. The hint never copies the stored reason. Existing primary mood prose can independently mention the same topic.

> Underneath, there is also pride. Keep the lead mood intact. Keep it unspoken. It may color a pause or small choice.

An open feeling may show naturally in solo chat. All group hints ask the speaker to keep the feeling unspoken. The model still chooses the actual reply.

## 5. Storage, rewinds and ownership

### Save format

- **1:1** — Add a nullable JSON text column `inner_life` to Sessions beside the mood fields in `lib/database/database.tables.core.dart`. Add an additive migration at the next schema version, regenerate Drift and test upgrading populated databases. The reason for a dedicated column is that a session may have live state without a current reply stamp. Keep the existing primary columns unchanged.
- **Groups** — Use `innerLife` in each member's existing Realism JSON through `GroupRealismKeys` and `GroupMemberRealism`. Keep the solo column null on group saves. Use the speaker id resolved from the message. No shared group feeling, cross-chat carry or implicit copy from the selected sidebar member.
- **History** — Include `innerLife` in the complete `realism_state` after-stamp and corresponding pre-turn snapshots. Explicit empty state clears old slots. An older complete snapshot missing this field reads as empty. A partial patch unrelated to mood leaves the slots alone. Avoid aliasing mutable maps between swipes, members and live registers.
- **Compatibility** — Read old, null, invalid or unknown versions safely. Log a bounded diagnostic for corrupt data without recording causes. Hydrate the active session only. Preserve untouched disabled state on save. Remap group owners in full chat packages, branch at the selected variant, and keep full-fidelity backups distinct from readable transcript exports. No new independent database rows or cleanup jobs.
- **Ownership** — Add the new state to the same capture/restore contract as `captureCadenceAndFeelings` and `restoreFromMessageState`. Prefer the mood register for serialization with a shared paired restore, since the current snapshot already captures mood beside relationship state. Audit callers that restore only relationships. Avoid two competing copies.

### Turn-event matrix for implementation and tests

| Event | Required result |
| --- | --- |
| Normal 1:1 send | Snapshot before the turn, judge through the user's message, apply once, inject once, stamp the chosen reply. Never derive new feelings by reading back the generated reply. |
| Group send, rotation, successive speakers | Load, judge and save each eligible speaker separately using the same reducer. Preserve everyone else's state except explicit shared day transitions. Respect absence, missed scenes, guests and per-member Realism. No new guest evaluation. |
| Directed speaker, narration and observer | Use the directed character's eligible scene evaluation only. Keep bond, trust and fixation toward the off-stage user held. Narration alone does not create a speaker or a new pass. |
| Continue | No new emotion judgment, aging, clock tick, full state block or consumption of one-shots. Keep the existing before/after records, history-safe suffix, pre-Continue text plus new body and post-gen handling of only the new part. |
| Regen and failed regen | Restore the rejected reply's speaker-specific pre-turn baseline, including pre-skip state. Use the prior accepted same-speaker snapshot or opening seed for legacy fallback. Run existing judges once on the same inputs. Restore the original variant if the attempt fails. Identical accepted judge data must give the same transition. |
| Swipe at tip | Select the variant's exact after-state without evaluation. A primary-only legacy variant clears both slots. Restore the message speaker even if another member is selected. |
| Buried swipe, edit or deletion | Invalidate affected downstream Inner Life stamps, including inactive variants and pre-turn copies, from the first changed input. Restore the last unaffected state per potentially affected speaker. Where dependency is uncertain, invalidate the suffix conservatively. Do not replay old model calls. Keep the existing Journal and Growth rewrite paths together. |
| Delete bot or user tail, undo, walk back | Restore the correct remaining baseline, including the first reply, missing older history, shared skip effects and empty transcript. A discarded user action cannot leave a private feeling behind. |
| Stop, timeout, retry, switch sessions | Reject late results by session, attempt and speaker identity. Roll back provisional mutations. Try Again starts from the original before-state. A failure after another member succeeded must preserve that member. |
| Reprocess Feelings | Use the existing explicit rescore operation and its allowed target. Restore the input slots, replace the successful reading once and reapply the days recorded for this speaker on this variant, including manual clock advances. Preserve the prior state on failure. Reprocess Needs never evaluates feelings. |
| Greetings and mid-chat activation | Start new and alternate greetings with empty slots. Preserve authored seeds and existing Read the Room behavior. Suppress the extension during greeting/catch-up. Enabling Inner Life alone never scans history. |
| Save, restart, fork, import/export and deletion | Round-trip chosen variants and owners. A fork inherits the current local switches and the shared timeline through the fork point. Solo-to-group conversion follows the existing explicit character carry decision. An unrelated new chat starts empty. Session deletion and cleanup leave no independent records. |

Start the wiring audit at `doors/turn/send_handoff.dart` (`kRealismPreTurn` and `kRealismPreTurnBySpeaker`), `doors/realism/regen_baseline.dart`, `realism_restores.dart`, `doors/turn/try_again.dart`, `doors/edits/reprocessor.dart` (`_kJudgedRegisters`), `message_editor.dart`, `swipe_variants.dart` and `doors/session/walk_back.dart`. A user stamp alone cannot distinguish multiple replies by the same speaker to one user message. Keep a per-reply before-state for those replies and directed turns without a user message.

For a shared day transition, store the small per-member before/after maps once on the event that advances the day. Restore them on reversal, including members who did not speak. Never infer them from the last active member. Verify interactions with tip-stamp patching so a provisional change cannot overwrite the prior accepted reply.

### Prompt paths and related systems

| Path or system | Contract |
| --- | --- |
| Full generate, mobile, voice and group | Same speaker-scoped Realism assembly and history-safe text. Respect current state-zone and card-type gates. |
| Continue partial, suffix, overflow and tiny context | No new state block in partial paths. Omit the optional cue on overflow. Never copy it into continuity text or raw thinking. |
| Impersonate and Director narration | No character-private cue in the user's voice or narrator prompt. Directed character speech uses its own gate. |
| Bond, trust, promises, repair, inter-character feelings | May inform expression through existing context. No score deltas, trust repair window, promise or relationship milestone triggered by a secondary feeling alone. |
| Standing Mood, Needs, Afterglow, posture, Pockets, time | Preserve their own gates, clocks, fused reply-facts handling and rewind behavior. No second evaluation when these change. |
| Journal, Growth, RAG, recap, Dreams, fixation, objectives | Existing visible events and primary mood remain the inputs. Do not index, cite, summarize, promote or seed tasks from private records. Dialogue actually spoken can be remembered normally. |
| Portraits, chips, voice and expressions | Keep current lead mood and existing speech/expression paths. No extra classification. A private cue may influence written delivery. Never substitute a hidden label for the outward one. |

## 6. Controls, privacy and parity

**Default** — Opt in under Settings → Porch Life, next to Standing Mood. One global **Inner Life** switch plus **Show inner feelings** beneath it, both initially off. The second is a spoiler preference and never changes generation. Character State also has an **Inner Life** switch for this chat or the selected group member. It defaults to on when the global feature is enabled. The local choice is saved separately from rewindable mood history.

- The live gate requires the global Realism permission, the effective speaker Realism gate and Inner Life. Turning it off freezes and hides the stored slots, including day aging. Existing history selection, reset and invalidation still restore the correct timeline. Resume on the next eligible turn without backfill. Apply switch changes at a turn boundary.
- With reveal off, omit the secondary data from general web responses, UI, tooltips, accessibility labels, streamed evaluation previews and ordinary diagnostic text. The local switch stays available while the global feature is on. The primary mood shows its own three-segment strength bar whenever Realism has a mood, independent of both Inner Life switches. With reveal on, show a collapsed **Inner Life** row after bond bars in the default Character State order. Preserve customized ordering. Scope it to the selected member. Show each active label, strength, short cause and whether it is private or open. For an empty list use “No other feelings right now.” No generated inner monologue, percentage or extra call to expand.
- Audit live prompt inspection, persisted reply context, verifier metadata, debug logging, downloads and sharing. Keep a separate display-safe projection for the context viewer before storage and web serialization. Hide secondary cues in that projection, including for older variants after toggling reveal off. Inspect Prompt shows whether the cue was included for that send. The receipt is stored with the reply variant and survives text pruning. Older replies without a receipt display an unavailable status. Reprocessing never retroactively changes a prompt. Do not expose one member's private state to another member through the transcript.
- Explain that **private means unspoken within the story**. The selected model provider receives the cue, the local library and full chat backups contain it, and a generative model may still voice it. Do not promise confidentiality. If model trials regularly disclose private causes, simplify private cues to behavior only and repeat the trials before shipping.

Desktop and web ship together. Reuse the settings snapshot/writer and `ChatRealismRead` projections for both 1:1 and group. Use identical wording, order and behavior in desktop, web wide and web phone, including the phone tools and member focus. Use theme tokens, keyboard navigation and screen-reader labels. Never use color as the only distinction.

## 7. Build order and code map

| Step | Outcome |
| --- | --- |
| 1. Measure | Count real provider attempts in the [paired live harness](../../test/live/inner_life_live_test.dart). |
| 2. Protect the judgment | Retire both experimental formats and compare complete pre-reply request bodies, mood, intensity, cause, bond and trust within each pair. |
| 3. Build the reducer | Keep the immutable slots, codec, evidence rules and cue selection in inner_life.dart. |
| 4. Connect evaluation | Consume accepted results through Realism evaluations, verification and the directed scene path. |
| 5. Make it rewindable | Persist schema 81, group JSON, session and variant state, pre-turn snapshots and clock changes. |
| 6. Generate and expose | Add the optional hint after budget checks. Expose settings and a collapsed Character State disclosure on desktop and web. |
| 7. Validate | See the [phase 7 report](inner-life-phase7.md) for the completed trials and the open preference gate. |

## 8. Proof that it costs no extra calls

Compare actual provider attempts by purpose with the feature off and on, including retries and post-generation work. Keep the model, backend, sampling settings, context, initial state and input fixed. Check for identical pre-reply requests and applied primary readings. The optional cue should affect only generation and what follows it. Investigate any reproducible added request, lost primary field or cross-speaker leakage. The following targets describe release coverage.

### Automated coverage

Use existing suites under `test/services/chat/` where applicable. Add a dedicated feature suite only for behavior without a current home. Demonstrate each new guard failing with its production change removed, then passing. Scripted inputs may test parsing, counters, routing and rollback. They cannot establish emotional judgment quality.

| Coverage | Starting suites |
| --- | --- |
| State, effects, prompts, prefix and gates | `mood_physics_test.dart`, `mood_with_bite_test.dart`, `realism_prompt_builder_test.dart`, `realism_shared_prefix_test.dart`, `realism_permission_test.dart` |
| Transport, correction, branch parity | `realism_evals_test.dart`, `one_shot_parity_test.dart`, `fused_eval_fire_test.dart`, `structured_eval_reasoning_salvage_test.dart`, `director_rewrite_omission_test.dart`, `director_mode_engine_test.dart` |
| Actual interaction and rewrite paths | `regen_rewind_cadence_and_feelings_test.dart`, `swipe_tip_only_rewind_test.dart`, `swipe_buried_journal_test.dart`, both `generate_reply_rescore` suites, `continue_finalize_test.dart` and `continue_speaker_identity_test.dart` |
| Save and ownership | `group_member_realism_wire_format_test.dart`, `fpchat_stamp_keys_test.dart`, `fpchat_synthetic_roundtrip_test.dart`, `fpchat_group_fork_test.dart`, plus a populated database upgrade and restart journey |

Add a group journey where the speaker, the selected member and the next speaker differ. Verify the old variant after reopening the chat. Include a multi-sentence sanitized Continue. Verify that disabled requests, serialized web responses and history-safe prompts have no extra private content. Run targeted Flutter tests, analyzer, preflight, the desktop interaction suite, web lint/tests/build and web journeys. Follow the repository's test-change approval rules for existing files.

### Live model and visual acceptance

Use at least 30 synthetic conversations per backend, half ordinary or positive, with paired on/off runs. Include mixed good news, genuine indifference, anger with care, a resolved misunderstanding, a public-to-private transition, a missed group scene and a long skip. Review the replies blind before inspecting the state. Record whether the character stayed in voice, the second feeling had evidence, it changed a choice naturally, the cause stayed private when appropriate, and the issue stopped resurfacing after resolution. Require a clear preference for enabled replies in mixed scenes and no new pattern of friction or over-disclosure in ordinary ones. If the model always omits the extension, the cost test alone cannot count as success.

Render seeded before/after screenshots of settings and Character State for solo and group, reveal off/on, empty and populated. Compare desktop at 1440 and 1920 px, web at 1440 and 400 px, a short window and a non-Porch theme in light and dark. Add a shared-surface golden and parity coverage. Include the comparisons in the PR body with pinned URLs, the hand-check, test evidence and attribution required by [CLAUDE.md](../../CLAUDE.md).

## 9. Five-minute check after implementation

1. Turn on Realism and Inner Life in a synthetic chat with a reserved partner. Leave Show inner feelings off. Announce good news that comes with a move. Check whether the response fits the character.
2. Turn on Show inner feelings and expand Character State. Check that doing so makes no model request. Change the subject and see whether a concern can persist quietly.
3. Continue, regenerate, switch back to the first swipe and reopen the chat. Check that the first version's feelings and strength return. Delete the triggering exchange and confirm the concern is gone.
4. Repeat in a group with a member who missed the news. Switch focus between members on desktop and phone. Check that only the informed speaker has that concern.
5. Work out a concrete plan for staying in touch, then move on. Look for easing without a forced confession. Compare the model request trace with the same flow from a clean copy with Inner Life off.
