# Voice creator design Council

The three independent reviewers used GPT-6.2 Sol with high reasoning effort. All three approved [rubric V2](council-rubric.md). The 9.8 threshold applied to each category, with the median, at least two passing votes and no demonstrated mandatory failure required. Each reviewed the same hashed candidate and app baselines for each round.

The first rubric ballot requested clearer native and hosted coverage, reproducibility, explicit release gates, and rules for unavailable evidence. V2 adds those requirements and keeps production qualification distinct from the browser prototype.

## Round 1

Frozen revision `011222941cd7ebd18b95ebe25ea3e83c9290736bb28481732041e96a0e7b3b42`.

| Criterion | A | B | C | Median | Result |
|---|---:|---:|---:|---:|---|
| Author workflow and recovery | 9.4 | 9.2 | 9.3 | 9.3 | Fail |
| UI clarity, layout and accessibility | 9.5 | 9.4 | 9.4 | 9.4 | Fail |
| Engineering design and product scope | 9.6 | 9.8 | 9.8 | 9.8 | Hold for the demonstrated journal gap |
| Verification and rollout | 9.6 | 9.5 | 9.6 | 9.6 | Fail |

A generated voice could share an ordinary voice’s name and resolve to the old picker item. The picker also dropped a previous custom choice. A private target change reused the previous header and description. Browser probes showed lost keyboard focus during new-take rendering and cancellation with an unavailable model selected. The closed editor prototype dropped the existing accent strength and voice preview controls. The save plan needed a durable source for the previous complete snapshot after the row commits.

The updated design uses stable voice and target IDs, retains saved choices while a different take is pending, restores focus during asynchronous updates, and preserves the baseline controls. It exercises the AI Review early portrait save and navigation, both providers’ independent availability, a missing renderer for a non-owner, and private target isolation. The activation journal now defines prior row and PNG snapshots, publication order, the visibility transaction, and restart and retry checks.

## Round 2

Frozen revision `195987d9b06f9aedf3801cea2535cb9b02f5c23199f847e1b17029a08ef8f5cb`.

| Criterion | A | B | C | Median | Result |
|---|---:|---:|---:|---:|---|
| Author workflow and recovery | 9.9 | 9.8 | 9.7 | 9.8 | Hold for committed voice retention |
| UI clarity, layout and accessibility | 9.8 | 9.8 | 9.8 | 9.8 | Pass |
| Engineering design and product scope | 9.9 | 9.8 | 9.9 | 9.9 | Pass |
| Verification and rollout | 9.8 | 9.8 | 9.7 | 9.8 | Hold for missing retention case |

Reviewer C reproduced an additional state error after the earlier fixes. Changing the assigned voice to global and saving made a previously finalized voice disappear from the picker. It was also missing when opening a different private member. The prototype now keeps a host-wide committed catalog independent of each target’s saved assignment. Tests prove that a voice remains selectable across reassignments and can be used by another member after explicit Save. The footer now names each editor’s ordinary commit action.

## Round 3

Frozen revision `77f609e077479ec5f93415f85b07fe647666379d93e65b806290f057d4984e44`.

| Criterion | A | B | C | Median | Result |
|---|---:|---:|---:|---:|---|
| Author workflow and recovery | 9.9 | 9.9 | 9.9 | 9.9 | Pass |
| UI clarity, layout and accessibility | 9.9 | 9.8 | 9.9 | 9.9 | Pass |
| Engineering design and product scope | 9.7 | 9.9 | 9.9 | 9.9 | Hold for mixed catalog publication |
| Verification and rollout | 9.8 | 9.8 | 9.9 | 9.8 | Pass |

Reviewer A traced the current WAV-import writer in #806. It counted only published voices, so an import could exceed capacity or duplicate a digest when a creator had reserved the last slot and activation was pending. The final plan gives both writers a common reservation-aware policy and explicitly covers same-digest and distinct-digest races, the last slot and restart recovery. The rendered prototype and browser evidence are byte-identical between Rounds 3 and 4.

## Round 4

Frozen revision `c6b767100fa378804743b8e2157251c8477723158bdeea64a8380b8b5bcc1946`. The [reviewed candidate manifest](council-candidate.sha256) lists the reviewed files. From the repository root, run `sha256sum -c docs/design/voice-creator-prototype/council-candidate.sha256` to verify their identities.

| Criterion | A | B | C | Median | Result |
|---|---:|---:|---:|---:|---|
| Author workflow and recovery | 9.9 | 9.9 | 9.9 | 9.9 | Pass |
| UI clarity, layout and accessibility | 9.9 | 9.8 | 9.9 | 9.9 | Pass |
| Engineering design and product scope | 9.9 | 9.8 | 9.9 | 9.9 | Pass |
| Verification and rollout | 9.9 | 9.9 | 9.9 | 9.9 | Pass |

All three reviewers passed all four criteria. They verified the frozen render and test evidence, reviewed how the present WAV-import entry points reach the common writer, and confirmed the plan covers both kinds of publication across interruption and recovery. In implementation, reuse the existing normalized WAV digest and map the retryable catalog result to actionable feedback in both WAV-import interfaces. Real model execution, app accessibility and durable recovery remain release gates.
