# Group character perspective

Use **Settings → Porch Life → Memory & Heart → Group presence context**. The existing opt-in switch and its stored value carry over. One-to-one chats keep their existing rules.

## What a character can know

- Attendance belongs to the active version of each message. A returning character sees new conversation. Retelling part of a private scene gives them the retelling, including any mistakes in it. An addressed return can give them the invitation itself.
- You keep the full transcript. Legacy and imported messages without evidence of absence remain readable. A character may infer or invent something, and a character who actually knows a secret can still tell it. Use this feature for roleplay. It does not isolate data between human users.
- Open a member's **Journal** to plant, edit or retire a memory. For cards with source messages, **Hide source messages from** excludes those messages from that member's perspective. **Restore source messages for** removes that exclusion. Another card can still hide the same source. Restore cannot grant attendance at a missed scene.
- If a rewrite or the card limit removes a memory, the surviving source exclusions remain in place. Use **Restore sources from removed memories** to clear detached exclusions for that member on the active variants. Return to a different swipe to manage its sources. Restore a hidden last reply before continuing or rewriting it.
- With review enabled, each member has a separate **Update personal recap** choice. Decline one and keep another. An older uncited card can still contain information its owner should never have received. Review those cards manually. No automatic historical purge runs.
- With Realism and Needs active, a member marked **Away** can rest, eat, wash or use the bathroom during elapsed story time. Selecting a speaker alone does not bring them back. Mark them back or use an addressed return. Interrupting rest credits only the elapsed portion. Care adds no model request or separate switch. Simply writing a duration in dialogue does not set attendance or guarantee clock advancement.

## Matched synthetic evidence

The [30 paired replies](pairs.csv), [60 individual sends](results.csv), [owner audit](audit.csv) and [helper requests](helpers.csv) document the model experiment before final PR review. The original control was untouched Rawhide `3eaed9fad69b88465131b511e98183a146f444ec`. The PR carries that implementation onto `43d91517e12c7fb5609b415bcb439227c8841446` with additional review fixes. Treat the timing below as evidence from the original experiment. The UI and regression checks on the PR have a separate scope.

Each pair used the same engine, weights, history, audience, speaker, question, generation settings and 16,384-token app setting. Each send started with a fresh synthetic database. The engine stayed warm within each build. The history hash includes the speaker and question. TTFT measures elapsed seconds from Send to the first nonempty streamed chunk, excluding fixture setup. Settlement includes subsequent work. Runs were sequential, once per pair. Journal, Growth and retrieval were enabled, with real Nomic embeddings for the first 220 rows of long chats. Random chaos was off.

| Check | Rawhide | POV |
|---|---:|---:|
| GGUF boundary facts in prompts and correct answers | 4/4 | 4/4 |
| GGUF rows trimmed at 502–508 messages | 120 | 128 |
| GGUF median TTFT for those three sends | 47.402 s | 4.886 s |
| GGUF median processed prompt tokens | 15,619 | 1,417 |
| GGUF sends reprocessing at least 95% of long input | 3/3 | 1/3 |
| GGUF private material in forced Journal and Growth requests | 6/6 | 0/6 |
| GGUF unwitnessed Journal entries stored for the third member | 2 | 0 |
| oMLX unwitnessed Journal entries across two members | 3 | 0 |
| oMLX median TTFT over seven long sends | 7.275 s | 7.279 s |
| Energy after 20 minutes of interrupted rest on both engines | 30 → 29 | 30 → 40 |

**KoboldCpp** used Gryphe Gemma 4 31B StyleTune Q4_K_M and a one-slot keeper plan, with one available and saved slot on all 11 sends per side. The limit was simulated without inducing physical memory pressure. Ten ordinary sends isolated prompt layout with Realism off. The explicit absence and independent owner checks used Realism and Needs. At the boundary the two speakers recovered the cargo label and contents, buoy location and tide gauge location. The uninformed member answered unknown for both label and contents, then knew only the label after a partial retelling. No unauthorized tracked marker reached a direct reply on either build. The improvement was in background requests and stored memories.

The first 502-row prefill was slower on POV (43.10 vs 39.78 seconds), as was the 182-row same-speaker turn (4.26 vs 1.28). The two forced maintenance passes took 52.14 and 11.11 seconds versus 34.30 and 9.17. The long-turn counters measure prompt processing. Actual slot evictions were not counted. The reusable prefix separates earlier personal observations with passage anchors. The latest 16 source rows before the active turn keep chronological order. Frequent audience changes may cost more.

**oMLX** used Qwen4-35B-A3B-oQ8e-mtp, one concurrent request, paged cache disabled, chronological history and Realism and Needs on for 19 pairs. Both builds recovered all four boundary facts. On one earlier cargo question POV declined to repeat the facts despite receiving them. Seven inputs on each side reached 16,967–17,199 server tokens, beyond the nominal app setting. This comparison cannot certify a hard 16K oMLX ceiling. The legitimate telescope pledge reached the evaluator on both builds. Only Rawhide included an unrelated private seal.

The explicit absence tests checked the held status, message audience, 09:00 to 09:20 story clock, needs and return. Request counts fell from eight to seven on GGUF and twelve to eleven on oMLX because a background promise check lost its hidden trigger.

The synthetic probes cover selected facts and responses. They do not measure every possible paraphrase or represent hundreds of successive live memory passes. The full local captures retain the raw requests and storage snapshots. The CSVs contain the observed answers, per-pair inputs and timing metrics, plus per-owner and helper marker checks. In the CSVs, `verified` means GGUF and `mlx` means oMLX. The GGUF owner commands are separate from its 11 sends. On oMLX, probe 14 is the absence, 15 the automatic maintenance pass and 19 the legitimate pledge.
