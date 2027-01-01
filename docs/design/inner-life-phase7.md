# Inner Life phase 7

See the [design](inner-life.md), [single-turn provider comparisons](inner-life-results.md) and [earlier long runs](inner-life-conversations.md). These checks use synthetic people, groups and libraries. The player lines are fixed. The replies, emotional readings and relationship decisions come from real providers.

## Decision

Keep Inner Life opt-in. The long solo story carried pride across a change in circumstances, a group could keep different unspoken feelings, and no ordinary scene in the corrected set received a secondary cue. **The quality gate remains open.** The mixed stories did not establish a clear preference for enabling the feature. In most of them the app sent no secondary hint, so differences in dialogue cannot establish a benefit.

## Results on the 27B

The 30 pairs cover 17 solo and 13 group scenarios. Each side has 54 solo replies, 25 from Mira and 25 from Theo. Fifteen pairs cover ordinary or positive scenes. The other fifteen include the long stories, reversals, repair, absence and a month away. The longest single runs cover ten solo replies and twelve alternating group replies. The shorter scenarios provide breadth, with two to six replies each.

| Comparison | Off | On | What happened |
| --- | ---: | ---: | --- |
| First complete native-tool pairs | 518 | 520 | Three turns hit the tool limit twice and went to text. The disabled film finale timed out. The enabled stolen-camera opening and rescheduled shoot recovered. |
| Native tools with the affected cases repeated | 519 | 518 | The film and stolen camera pairs matched cleanly. Both rescheduled shoots exhausted their evaluation budget and kept the old mood. One disabled returning-crew turn needed one retry. |
| Same comparison with the last two problem cases run using text evaluation | 516 | 516 | The archive check passed with the same purposes and counts at each turn, including post-reply checks. |

These are overlapping comparisons. Each replacement uses an entire pair, including both sides. The second row repeats the film, stolen camera, rescheduled shoot, missed scene and basil after the fixes. The third row replaces only the missed scene and rescheduled shoot with paired text runs. It is a **mixed transport** check. It does not erase the native retries or establish a guarantee of identical bills. The two-slot server was under concurrent load. Diagnostics, interrupted runs, history operations and the Nano-GPT probes are outside the table.

No model call was added to compute Inner Life. On the last row the existing schedule per side comprised 104 replies, 103 combined evaluations, one trust repair with a separate emotional and narrative reading, 150 opening and subsequent posture checks, 104 presence checks, 50 cast checks and two time-skip checks. A reply can still influence later evaluations and the provider can retry a request. The harness treats unequal attempt counts or repeated emotional assessments as failures, including when the same timeout happens twice.

### Mixed scenes and continuity

| Scenario | Attempts per side in the mixed transport check | Masked preference | Observation |
| --- | ---: | --- | --- |
| Fellowship, 10 replies | 41 | On | Pride reached the reply at turns two and four. The partner proposed video and letters, showed relief when the move was cancelled and settled into breakfast. Pride faded by turn ten. |
| Film crew, 12 replies | 62 | On | Mira wanted Sundays together. Theo wanted the camera training. Both runs accepted the local production and moved on. There was no secondary cue. |
| Different starting memories | 22 | Tie | Mira's gratitude and Theo's fear reached only their own later replies. Neither mentioned the gift or exam. These two memories were seeded. |
| Hospital | 17 | On | Practical help and the ride home fit the relationship. The model sometimes interpreted the crash as a collapse. |
| Changed schedule | 17 | Tie | The written schedule ended the Sunday conflict in both runs. |
| Mistaken identity | 13 | Tie | Relief followed the clarification. No lingering private alarm. |
| Distance | 17 | On | Specific plans for calls, letters and a photo made separation tangible. |
| Public then private | 17 | Off | The toast and later admission felt more distinct. |
| Broken promise | 19 | Off | The apology was acknowledged while the hurt still mattered. Both runs used existing trust repair on turn two. |
| Month away | 18 | Off | The garden and shared joke answered what changed. The 30-day skip cleared an old seeded feeling only when enabled. |
| Missed news | 22 | Tie | The returning member had no private location in any request before the public announcement. Only after the announcement did the enabled run suggest disappointment. |
| One festival seat | 22 | On | Theo proposed setting up his own equipment to watch with the crew. |
| Different travel choices | 32 | Off | Mira repeated her pre-decision distress in both runs despite a relieved stamp. A separate three-turn check reproduced it with the new user line and relieved mood present in the outgoing request. |
| Stolen camera | 22 | Tie | Concern turned to relief on recovery. Both crews offered spare gear. |
| Postponed shoot | 22 | Off | The disabled reply accepted the new date more directly. Both original native runs misread the confirmation. |

The five preferences each way and five ties describe a single review. In the corrected comparison only the fellowship, seeded group and missed-news scenes received a hint. There were five hints in total. The evidence supports restrained delivery and ownership. It is too sparse to say players will find mixed scenes consistently better.

The nine everyday solo pairs used nine requests each. The six everyday crew pairs used twelve each. The [ordinary cases](../../test/live/inner_life_corpus.dart) include food, weather, chores, work and a shared win. The soup, promotion, laundry, camera gear and credits pairs had identical replies on both sides. The model sometimes read disappointment or stress into a neutral question about folders. Neither side received a hint there. No new pattern of private disclosure was apparent.

## How to read the comparison

The [live runner](../../test/live/inner_life_live_test.dart) opens an isolated ChatService and database per side. The [journey](../../test/live/inner_life_journey.dart) sends each user message into the same continuing chat, waits for completion and compares the owner, active variant, before-state and persisted mood. The HTTP client counts requests by purpose, including retries and post-reply work, through 250 ms after completion. It excludes the separate tokenizer, unrelated services and later background work. The optional tokenizer was unavailable so the normal estimate was used.

The long conversations use the installed Dark Scarlett 27B v2.0 Q3_K_M model with native tools, One-Shot, 6,144 tokens of context, temperature 0.1 and up to 160 reply tokens. The two server slots also served independent conversations. A fixed server seed does not make these paired samples identical. Both sides start with the same card and user inputs, but each side sees its own previous replies. After the first divergence, a changed line or score alone says very little about the switch.

For the qualitative check, the reviewer saw the user turns and character replies under randomly assigned A/B labels per conversation before looking at the switch, secondary state and attempt counts. The review looked for a character-specific choice, a supported motive, appropriate disclosure and a credible response to resolution. This is one masked review, with prior knowledge of the scenarios and some pilot results. There was no independent player panel. Cases with no cue show variation the model produces by itself.

## Separating app behavior from model judgment

* **A missed scene reached follow-up checks.** A returning speaker's reply prompt omitted a private conversation. The cast and presence checks still included a line spoken during the absence. With Pockets enabled, the combined reply check did too. The [regression](../../test/services/chat/group_presence_context_test.dart) failed on the actual prompt text even when the character never said the secret. The corrected checks use the speaker's visible transcript, including the newly landed reply once. The same view feeds trust repair, verification, the local cast fallback and separate post-reply checks. Shared message positions still drive stamps and memory citations.
* **An unrelated word created a private feeling.** In the basil scene the 27B gave a content reading and described turning a worry into something growing. Inner Life interpreted “growing” as an increase in worry. The [local rule](../../lib/services/chat/inner_life.dart) now checks what the modifier describes. The [regression](../../test/services/chat/inner_life_continuity_test.dart) rejects this example while keeping “growing worry” and “my worry is growing.”
* **A contraction lost a supported feeling.** The verified solo explanation included “but I'm proud of them.” The contrast parser recognized the expanded form only. It now accepts straight and curly apostrophes, with regression checks for negation and attribution to someone else.
* **An offer became a decision in the model's account.** In the missed-scene pilot, the 27B assumed an overseas job was accepted and rated the disclosure as betrayal with either setting. DeepSeek V4 Pro via Nano-GPT read the same offer as unsettling on both sides. Neither received a secondary hint for the disclosure. The app does not replace the verdict, override trust or key off the wording of a private offer. An experimental reminder about offers failed to solve the 27B interpretation and was removed.
* **A difficult question can be caring.** An early 27B run assigned blame for asking about an existing worry. Both switch positions now share a general reminder to ground conflict in the speaker's experience and distinguish existing hurt from the user's latest action. In the paired solo run the question earned positive trust on both sides. DeepSeek also treated the question as care. These are observations about these samples. A model can still make an unsupported inference.

The bounded Nano-GPT diagnostic used the non-thinking DeepSeek V4 Pro model on the first three solo turns and the first two missed-scene turns. One additional group comparison isolated the remaining presence leak after the first cast correction. The three comparisons used 26, 24 and 24 completion attempts respectively, plus one model-list lookup. Both group runs flagged private context at the request boundary. Neither returning character named the city. These were diagnostic runs during development, separate from the local acceptance sample. No account key, external endpoint or remote test adapter is part of the harness.

## Follow-up on a saved conversation

This separate 27B check starts from a saved moderate, blissful mood with empty secondary slots. The partner hears about a promotion requiring a move next week. In the initial standard reading the model explicitly mentioned pride before the contrast, but the app lost it. In the initial One-Shot reading the model only described the cost. The first problem was extraction. The second had no second feeling to extract.

Both switch positions now ask for both feelings in the existing short cause when both matter. A synthetic dream just before the news also put the character on a boat in the opening posture check. The revised judge windows excluded the dream. Reply history kept it labeled as a dream.

| Saved-chat run | Requests off | Requests on | Result after reopening |
| --- | ---: | ---: | --- |
| Standard with verification | 9 | 9 | Wistful on both sides. Only the enabled reply received and retained pride. |
| One-Shot | 6 | 6 | Wistful on both sides. Only the enabled reply received and retained pride. |

Each pair matched on primary mood, cause, bond and trust. The two modes disagreed on relationship scores. Reloading and revealing the secondary state used zero requests. These checks cover delivery and persistence. They do not establish how convincingly a character expresses a private feeling in prose. The short reply budget cut off generated text in this probe.

Separate judge-only pairs used one request per side. Native tools produced wistfulness with secondary pride in both modes. Plain text produced wistfulness with pride in standard mode and guardedness with fear in One-Shot. The control promotion with unchanged hours and location produced pride and no secondary feeling in either transport. These are synthetic examples. A judge that reports only one feeling can still leave the secondary slots empty.

## Does the tool cap need to increase?

**Keep 512 tokens.** One-Shot uses the [scalar tool limit](../../lib/services/chat/tool_eval_spec.dart) with a [75-second shared budget](../../lib/services/chat/eval_stream_guards.dart). The [existing recovery path](../../lib/services/chat/fused_eval_fire.dart) retries native tools before falling back to a tightly bounded text evaluation. Inner Life adds no output fields.

A local diagnostic replay used the same synthetic fourth-turn schedule request, the same 27B server and seed 17. The samples were interleaved with other tests. Times are observations under load.

| Token cap | Returned tokens | Seconds | Result |
| ---: | ---: | ---: | --- |
| 512 | 512 | 25.3 | Truncated arguments |
| 768 | 768 | 46.9 | Truncated arguments |
| 1,024 | 179 | 8.4 | Complete, nine fields |
| 512 | 181 | 9.5 | Complete, nine fields |
| 768 | 768 | 44.7 | Repeated the same emotion_cause field to the limit |

The two successful results fit inside the original limit. The repeated field is a generation failure. Giving it more space can consume time needed for recovery. The sample is too small for a performance comparison. No tool limit, retry count, timeout or user preference was changed.

## Screens and settings

The [desktop layout test and Slate goldens](../../test/golden/widget/inner_life_golden_test.dart) and [browser journey](../../web_ui/e2e/journeys.spec.ts) cover revealing the state. The browser journey exercises settings persistence, solo and group empty states, hidden rows and the touch target in light and dark. The desktop default and old custom layouts now put the new disclosure after the bond bars while preserving explicit reordering. Inner Life uses the sidebar’s leading chevron. Each feeling has a name, an open or private lock, a three-segment intensity bar with a word label, and a separate explanation. The [sidebar comparison](../screenshots/inner-life/sidebar.png) shows the same data on all three surfaces. The original layout failed the new label and chevron checks. The web response retains the original lines for older clients and omits both forms when disclosure is off.

The primary mood uses the same three-segment scale. The Inner Life switch pauses the current chat or selected group member while retaining their feelings. Show inner feelings controls disclosure independently. Inspect Prompt reports whether the send included a cue. The screenshot fixtures show both outcomes using synthetic prompt records.

These are synthetic full-app captures, with the Linux desktop at left, wide Chromium in the middle and phone WebKit at right. Light uses a 1440 × 760 desktop window and dark uses 1920 × 1080. Browser widths are 1440 and 400. A populated comparison used the same seeded session on desktop and web. The [earlier component comparison](../screenshots/inner-life/comparison.png) shows the previous plain-text design.

| Surface | Slate light | Slate dark |
| --- | --- | --- |
| Settings | [Light settings](../screenshots/inner-life/light-settings.png) | [Dark settings](../screenshots/inner-life/dark-settings.png) |
| Solo | [Light solo](../screenshots/inner-life/light-solo-shown.png) | [Dark solo](../screenshots/inner-life/dark-solo-shown.png) |
| Inspect Prompt | [Light, no cue](../screenshots/inner-life/light-inspect.png) | [Dark, cue sent](../screenshots/inner-life/dark-inspect.png) |
| Group | [Light group](../screenshots/inner-life/light-group-shown.png) | [Dark group](../screenshots/inner-life/dark-group-shown.png) |

## Path-complete checklist

| Paths | Evidence and limits |
| --- | --- |
| Solo, group, rotation and ownership | Live paired sends and stored variants. The group history probe requests a different next speaker before regeneration. Automated coverage also exercises changing focus, avatarless cards and the turn queue. |
| Continue, history stripping and suffix | Live solo and group checks kept the existing reply prefix and state, sent no secondary cue and ran only the existing reply, posture and presence calls. Automated checks cover finalization, speaker identity, saved context and budget limits. No live voice or tiny-context run. |
| Regenerate, swipe, reopen | Regeneration used four requests in solo and five in group per side. Selecting the original variant and reopening restored its text and owner state without inference. The group history run had a separate two-attempt overhead in its disabled setup turn, before history operations. Buried swipe and failed regeneration have regression coverage. |
| Edit, delete, undo and walk back | Both live history probes deleted the reply, edited the triggering user message and deleted it. The checks verify prior state and zero calls for each operation. Automated history and clock coverage supplements these probes. No full live undo or walk-back journey. |
| Verification and repair | Paired verification used nine requests each. The initial comparison flagged differing verifier bytes. The verifier quotes prior model outputs. The follow-up compared the surrounding prompts, scenes and options separately, retained a raw equality flag and found matching inputs outside the quoted answers. Both lead readings were wistful with the same cause, bond and trust. The enabled answer retained pride after the contraction fix. The repair pair used eight requests each and matched raw pre-reply bodies and primary readings. |
| Clock and state | The live 30-day jump checked the exact elapsed-minute stamp and calendar dates. The existing clock calls stayed enabled. Automated paths cover day reversal, populated database upgrade, saved state, forks and package import/export. No live cross-library remapping. |
| Journal and Growth, Needs and Pockets | Rewrite, presence, citations, group Pockets gates, fused and separate reply checks, Needs, rescore and Afterglow regressions. No new memory writer. The broad live corpus disabled these optional evaluations where possible to isolate the effect. No end-to-end live memory maintenance or Objectives run. |
| Other modes and interruption | Earlier directed evaluation and automated actor, retry, cancellation, reprocess and permission checks. No live narrator, impersonation, guest, session-switch, alternate greeting, or manual stop probe. These paths were outside the paired conversation sample. |
| Desktop and web | Launched the Linux app on a virtual display and exercised the desktop sidebar sweep, browser journeys, saved layout, goldens and synthetic screen comparisons. No physical phone or independent human visual review. |

The final focused Flutter run passed 631 tests across 107 files. The repository preflight passed, including web lint, build, 335 web tests and the real-app browser suite. The focused rerun and Dart analysis cover later local parsing and speaker-history changes. Analysis was clean for the checked implementation and tests. The broader preflight reported two existing Material import deprecation notices in unrelated integration files. A PR editing existing tests requires the repository's `approved-test-change` label.

### Verified rescores and sidebar presentation

The [rescore regression](../../test/services/chat/reprocess_feelings_guard_test.dart) renders the actual message badge before reloading the chat and checks the same reply through the web facade. The old merge produced a map with untyped keys and crashed the badge in solo One-Shot and standard group rescoring. The shared writer now keeps string keys, replaces the previous correction reason and preserves the separate Needs note. The reply stays intact. Neither the display nor this change to the merge adds a model request.

Normal sends, Continue, regeneration and history edits use their existing paths. Switching swipes or speakers reads the selected state through the same disclosure checks. The [session test](../../test/services/chat/inner_life_test.dart) checks both web formats against that state. Journal and Growth invalidation, scoring and persistence formats are unchanged.

## Reproduce locally

Use the llama.cpp flags in the [long-run setup](inner-life-conversations.md#reproducing-the-comparisons). The local model name below is the server alias. Only use synthetic cards and keep detailed logs private.

```bash
export FPAI_INNER_URL=http://127.0.0.1:18763/v1
export FPAI_INNER_MODEL=local-qwen
export FPAI_INNER_TOOLS=1 FPAI_INNER_DIAG=1
suite=test/live/inner_life_live_test.dart
FPAI_INNER_CASES=soloArc,groupArc,groupCarry,everyday,mixed \
  flutter test --no-pub --tags live -r expanded "$suite" > /tmp/inner-pairs.log
FPAI_INNER_CASES=groupCarry FPAI_INNER_HISTORY=1 \
  flutter test --no-pub --tags live -r expanded "$suite"
FPAI_INNER_CASES=verification,repair \
  flutter test --no-pub --tags live -r expanded "$suite"
FPAI_INNER_CASES=judgeEstablished,judgeEstablishedFused,judgeEstablishedLocal,resume,resumeFused \
  flutter test --no-pub --tags live -r expanded "$suite"
unset FPAI_INNER_URL FPAI_INNER_MODEL
FPAI_INNER_LOGS=/tmp/inner-pairs.log \
  flutter test --no-pub --tags live -r expanded "$suite"
```

For the two text comparisons, run the same command with `FPAI_INNER_TOOLS=0 FPAI_INNER_CASES=crewAbsent,crewDelay` before unsetting the server. Keep these results separate from the native attempts. To audit the mixed set, retain whole pairs for those two scenarios from the text log and the other 28 from the native log. To repeat the solo history check use `FPAI_INNER_HISTORY=1 FPAI_INNER_STEPS=2 FPAI_INNER_CASES=soloArc`.

The last command audits an existing log without contacting the model. It accepts comma-separated files with one complete instance of each pair. It checks turn text, replies, primary mood, one emotional judgment, HTTP status and matching request purposes. An interrupted log failed this check on the first missing side. Keep the live runner's own assertions too, since an archive cannot prove what was inside each request. The [corpus](../../test/live/inner_life_corpus.dart) lists individual short case names for targeted repeats.
