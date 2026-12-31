# Inner Life implementation and checks

The [phase 7 report](inner-life-phase7.md) updates the coverage and limitations of these earlier runs.

**Decision** — Leave the Realism evaluation alone. Read the accepted mood locally, preserve a strong feeling through a reversal when warranted and use at most one short hint in the existing reply. Inner Life and Show inner feelings both default to off. See the [design](inner-life.md) and [local rules](../../lib/services/chat/inner_life.dart).

The original array trial triggered an extra text fallback on a question about toast. The compact string trial held request counts steady but shifted the text One-Shot reading of the move from wistful to betrayed, bond −4 to −8 and trust 0 to −5. Both experimental formats have been removed. An additional capability check triggered by changing a preference was also caught in testing. The two Inner Life preferences now bypass that backend check.

See the [longer conversation results](inner-life-conversations.md) for the subsequent group scoring correction, speaker selection fixes and follow-up tests. The measurements below describe the original single-turn comparisons.

## Dark Scarlett 27B

These paired synthetic runs used the same model and starting state on both sides. Counts include model requests made through the instrumented provider, including retries. The full turns used ChatService with a real local model and temporary storage. The isolated calls exercised one existing evaluation each.

| Paired cases | Off | On | Outcome |
| --- | ---: | ---: | --- |
| Native standard, new scene | 8 | 8 | Wistful, bond −4, trust 0. The existing explanation supported pride. The reply got a hint. |
| Native standard, previously proud | 8 | 8 | Wistful, bond −4, trust 0. Pride remained underneath and reached the reply prompt. |
| Native One-Shot, new scene | 6 | 6 | Hollow, bond −4, trust 0. No secondary feeling or hint. |
| Native isolated evaluations | 3 | 3 | Move, resolution and toast. Resolution cleared a seeded fear. Toast added nothing. |
| Text standard, previously proud | 8 | 8 | Guarded, bond −4, trust −3. The existing cause explicitly described terror behind pride. The hint used fear. |
| Text isolated evaluations | 6 | 6 | Standard, One-Shot, care, toast, resolution and directed speech. The previously unstable One-Shot case stayed wistful with bond −4 and trust 0. |
| **Four full pairs and nine isolated pairs** | **39** | **39** | Matching request purposes and counts. |

The [live harness](../../test/live/inner_life_live_test.dart) compared sorted pre-reply request bodies byte for byte, allowing parallel judges to arrive in different orders. For the applied readings it also compared the primary mood, intensity, cause, bond and trust. The isolated directed call exercised detection only. The ordinary case checks that no secondary feeling appears. Its lead mood was still wistful. The local rules do not correct the base model’s interpretation.

**Limits** — These are within-mode comparisons. The two transports can disagree. A cue can change the reply, later dialogue and future readings. Each run observed the selected provider through 250 ms after completion. Other services, later background work and token counting are outside that count. The separate local tokenizer was unavailable and the app used its normal estimate. Timing optimization is deferred. The final local negation and rescore guards were added after the live runs and covered by the subsequent regression run.

## Reproduce the live comparisons

Serve the existing local `Dark-Scarlett-27B-v2.0-Q3_K_M.gguf` with llama.cpp on loopback. The run used `--host 127.0.0.1 --port 18763 -c 4096 -np 1 -t 10 -ngl 99 -b 512 -ub 256 --jinja --reasoning off --seed 17`. The request name below is an alias for the single loaded file. The chat used temperature 0.1 and a 90-token reply limit. Needs ran in full turns. Verification, clock progression, Objectives, promises, Pockets and Journal were off.

```bash
export FPAI_INNER_URL=http://127.0.0.1:18763/v1
export FPAI_INNER_MODEL=local-qwen
FPAI_INNER_TOOLS=1 FPAI_INNER_CASES=judge,judgeResolve,judgeOrdinary,standardReversal,standard,fused flutter test --no-pub --tags live -r expanded test/live/inner_life_live_test.dart
FPAI_INNER_TOOLS=0 FPAI_INNER_CASES=judgeFused,judge,judgeCare,judgeOrdinary,judgeResolve,directed,standardReversal flutter test --no-pub --tags live -r expanded test/live/inner_life_live_test.dart
```

Inspect the `INNER` rows in pairs. Use synthetic scenes only. Existing model logs can include raw text.

## Path-complete checklist

| Turn event or twin | Evidence and remaining checks |
| --- | --- |
| Solo send, standard, One-Shot | Live pairs above. The reply hint is optional, gated on a current reading and available space. |
| Group rotation, directed speaker, narrator and guest | Group ownership and rotation regressions, isolated directed call and Director tests. The follow-up includes live two-speaker chats. No live observer journey. |
| Continue, partial history and suffix | Continue speaker and finalize suites. The hint is restricted to normal generation. No live voice, sanitized partial or tiny-context journey. |
| Regen, retry, cancellation and session switch | Regen rewind, Try Again, clock cancellation and group rotation suites. Code checks speaker, session and attempt. No live mid-request cancellation or session switch. |
| Tip and buried swipe, reload | [Inner Life tests](../../test/services/chat/inner_life_test.dart) cover a saved solo session, disabled restore, switching a buried reply, reopening, different group speaker and selected member, and a shared day change. |
| Edit, delete, clear, undo and walk back | Shared rewind and clock paths reviewed. Buried rewrite and existing timeline regressions ran. Full edit, delete and undo journey with the feature enabled remains unchecked. |
| Reprocess Feelings and Needs | Existing rescore and permission suites. Rescoring keeps the prior slots when no new mood was accepted. No dedicated live rescore. |
| Greetings, Realism gates and settings | Greeting reset, live gates and disclosure reviewed. Saved state and reveal tests ran. No end-to-end alternate greeting or mid-chat activation journey. |
| Time, long skips and branches | Clock skip, fork and swipe regressions plus group day reversal. No live long-skip scenario. |
| Storage, import, export and fork | Populated schema 80 database upgraded to 81 with its original cause intact. Existing package, group fork and ownership suites ran. Cross-library remapping with a shared day change remains unverified. |
| Journal, Growth, Needs, Pockets and Objectives | No new readers of private state in these systems. Buried Journal, Needs and Pockets regressions ran. No live Growth, Journal or Objectives journey. |
| Verification, trust repair and recovery | Existing verification, rewrite and recovery suites. No paired live repair, verification, provider failure or context compaction runs. |
| Desktop and web | [Synthetic comparison](../screenshots/inner-life/comparison.png) shows Flutter widgets, wide web and phone web in Slate light and dark. These are component renders. Full application screen journeys and the broader release corpus remain open. |

The final focused Flutter run passed 272 tests across 36 files. The two Slate references passed the [Flutter golden test](../../test/golden/widget/inner_life_golden_test.dart). Web build, lint and all 335 web tests passed. Dart analysis was clean for the changed handwritten source and tests.

The new guards caught incorrect buried-swipe restoration, a missed same-tone secondary feeling and a false positive for “no hidden fear” before their fixes. Four existing tests pinned the previous schema version. Their assertions were updated for the new nullable session column after failing with expected 80 and actual 81. A PR touching those tests needs the repository’s `approved-test-change` label.
