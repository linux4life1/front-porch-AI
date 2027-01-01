# Inner Life over several turns

The [phase 7 report](inner-life-phase7.md) updates the coverage and limitations of these earlier runs.

This follows the [single-turn tests](inner-life-results.md). Each conversation used the installed Dark Scarlett 27B model with real ChatService turns, a fresh test database and synthetic cards. Only user messages were planned. Every character response and evaluation came from the model. The next turn included the conversation so far.

## What changed in the longer chats

| Conversation | Replies per side | Requests off | Requests on |
| --- | ---: | ---: | ---: |
| Fellowship and distance, solo | 10 | 41 | 41 |
| Film crew, two speakers | 12 | 62 | 62 |
| Two existing private feelings, two speakers | 4 | 22 | 22 |
| **Total** | **26** | **125** | **125** |

The pairs matched by request purpose on each turn. The 125 requests per side comprised 26 replies, 26 combined Realism evaluations, 31 posture readings including opening positions, 26 presence checks and 16 cast evaluations. The totals cover completed comparisons only. Exploratory runs that exposed bugs or sentence truncation are excluded.

In the group scene Mira values the shared household. Theo wants a chance to work abroad. After the film won, Mira went from proud to wistful when she heard about the move, while Theo stayed excited about the opportunity. On turn seven, the user asked the studio to film locally. The earlier pilot had misread this as a betrayal. With the group correction, Mira was reassured with trust +15 in the enabled run and relieved with trust +25 in the disabled run. Her next turn used the ordinary judge both times. The group pair used the revised scoring window. Only the enabled side was exposed to the later-discovered false fear described below.

In solo chat the partner started proud. News of the two-year move made them wistful. Pride remained underneath and reached the reply on turns two and four. By turn six the partner was tender, with mild pride and moderate sadness. The partner suggested video calls and letters. On turn seven the fellowship became remote and the partner felt relieved.

The solo runs diverged in pace. The enabled partner remained wistful through the tea break, while the disabled partner became tender two turns sooner. Both were relieved on turn seven and content by turn ten. These examples show continuity within each run. They do not establish that one response is always preferable.

For the shorter group check, Mira started with gratitude for a handmade present and Theo with fear about an upcoming eye exam. Each speaker’s quiet counter advanced only when they spoke. The existing reply requests carried gratitude for Mira on turn three and fear for Theo on turn four. Neither response mentioned the present or the exam. With the feature disabled both counters stayed at zero. This check ran after the final local changes.

### Corrections checked against the recorded readings

The live solo run still carried sadness on turn eight. The live group run generated fear on turn eleven from an ambiguous “overwhelmed” reading. I replayed all 22 enabled lead readings through the corrected local rules, preserving the order, owner, mood, strength, stored explanation and user turn. This checks state transitions without asking the model to write new dialogue. A stored explanation may differ from the raw evaluation when a mood holds.

* The replay retained the original Sunday-morning concern through the intervening conversation, cleared sadness on turn seven and sent no sadness hint on turn eight. The remaining pride faded by turn ten.
* No secondary fear appeared on Mira’s celebratory turn. The corrected group replay did not infer a second feeling anywhere in that particular scene. The separate group memory check starts with one existing feeling per member to exercise ownership directly.

The model can still introduce unsupported details. Theo mentioned moving into his apartment even though no one had agreed to that. The local rules govern emotional continuity. They cannot guarantee factual consistency or force the reply to express a hint.

## What the pilots caught

| Observation | Change | Check |
| --- | --- | --- |
| Selecting Theo after Mira gave Mira two turns. Their missing portraits both resolved to the empty path. | Use the same member ID for the turn picker and Realism. | Repeat the live conversation with the same avatarless cards. Check direct selection, queue, rotation and regeneration in [the regression tests](../../test/services/chat/inner_life_continuity_test.dart). |
| A request to move the production back home was scored as abandoning the household. Trust dropped by 40, even though the reply recognized the concession. This started a repair pass on Mira’s next turn. | Separate the last user turn from earlier plans in the existing group evaluation. Keep the same speaker-visible window. This applies to both switch positions. | Check the actual score and response at turn seven and the next turn for that speaker. No trust value or emotion is hard-coded in the app. |
| The transition from proud to wounded lost the pride. A reference to Sunday mornings being gone also counted as the end of pride. | Recognize hurt as a low mood for this local transition. Distinguish the loss of a routine from the end of the named feeling. | Exercise both forms, including explicit denials and actual resolutions. |
| Several consecutive readings of the same mood could replace the subject with a follow-up that got cut off mid-sentence. | For an overlong cause, look back through up to four consecutive readings from the same speaker for a complete cause. Stop on a missing stamp or different mood. Related relief can settle a specific concern. | Test repeated follow-ups, a change of topic, singular and plural wording and the start of a new mood. |
| A celebratory “overwhelmed” was mapped by the portrait vocabulary to fear. A later happy turn then received a spurious hint. | Ambiguous portrait labels alone cannot establish a reversal. Explicit mixed feelings can still come from the mood explanation. | The guard for the transition between overwhelmed and grateful failed before the change and passed afterward. |
| A long transcript could suppress the hint when its byte length exceeded the token budget. | Use the existing token counts after fitting history and retrieved memories. Omit the cue with 160 or fewer tokens left. | Check the same long history with and without memory pressure. The history stays intact. |

## Reproducing the comparisons

Use the local file `Dark-Scarlett-27B-v2.0-Q3_K_M.gguf` with llama.cpp. These runs used `--host 127.0.0.1 --port 18763 -c 12288 -np 2 -fa on -ctk q8_0 -ctv q8_0 -t 10 -ngl 99 -b 512 -ub 256 --jinja --reasoning off --seed 17`. The server name in requests is an alias. Each chat has 6,144 tokens of context, temperature 0.1 and a 160-token reply cap. The early pilot with a 76-token cap cut off sentences and was excluded from the paired measurements. The later chats ask for brief dialogue.

```bash
export FPAI_INNER_URL=http://127.0.0.1:18763/v1
export FPAI_INNER_MODEL=local-qwen
export FPAI_INNER_TOOLS=1
FPAI_INNER_CASES=soloArc,groupArc,groupCarry flutter test --no-pub --tags live -r expanded test/live/inner_life_live_test.dart
```

[The scenarios](../../test/live/inner_life_journey.dart) run through the [provider counter](../../test/live/inner_life_live_test.dart). Each starts with Inner Life on and repeats from scratch with it off. Use `FPAI_INNER_DIAG=1` only on synthetic data to inspect the actual cause and response. Review the `ARC` rows in turn order and compare the sorted provider requests on each matching turn. Each side generates its own replies, so later histories can differ. A different mood later in a conversation by itself is not a regression.

Needs, story-time progression, verification, Pockets, objectives and Journal were disabled. The count includes generation and evaluation attempts through the selected provider and 250 ms of observation after each turn. Token counting, unrelated services and later background activity are outside the measurement. The separate tokenizer was unavailable, so the normal estimate applied.

The focused regression run passed 414 tests across 59 files. Dart analysis was clean for the changed handwritten code and tests. The new guards first failed for speaker identity, group decision boundaries, reversal handling, resolution, ambiguous moods and budget fit.

## Path-complete checklist

| Event | Coverage |
| --- | --- |
| Solo and group sends | Real turns with One-Shot, per-turn provider counts, speaker ownership and reply stamps. Standard and One-Shot evaluation windows have automated coverage. |
| Continue and impersonation | Normal generation alone can add the hint. Continue identity, finalization and saved reply context tests ran. No live impersonation. |
| Regeneration, swipe, retry | Rotation, queued speaker, avatarless selection, same-speaker rewind and tip and buried swipe regressions ran. |
| Delete, edit and restore | Group deletion during a turn, stored variants, history rewrites, database migrations and reloads covered by the focused suites. No live edit or deletion journey. |
| Memory and history | History limits, RAG budgeting, group visibility, Journal and Growth alignment covered by regression suites. No additional memory writer. |
| Trust repair and verification | An early pilot triggered repair. Standard repair still uses the existing separate judges. No paired live verification test. |
| Desktop and web | Both consume the same engine and group picker. No UI change or full-window manual test in this follow-up. |
