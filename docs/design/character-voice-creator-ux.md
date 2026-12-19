# Character voice creator interaction design

Authors can audition a newly designed voice in dialogue before applying it to a character. The same actions and their order apply in Flutter desktop and hosted web. The host generates the audio locally using the provider the author selects.

This design pairs with the [runtime and acceptance plan](character-voice-creator.md). The rendered prototype demonstrates authoring interactions using fake host responses and fixed synthetic audio from the local fixture. The prototype has in-memory saves, approximate Harbor tokens, and no app integration. The existing app screenshots in the PR are the layout baselines.

## Entry points and ownership

| Editor | Evidence in Rawhide or #806 | Placement and final action |
| --- | --- | --- |
| Manual create | `creator_identity_step.dart`, `CreateCharacterPage.tsx`, [desktop baseline][desktop-create], [web baseline][web-create] | Below the TTS voice picker in Identity, after **Import WAV reference**. **Create character** applies the staged take as part of creating that card. |
| Edit character | `edit_character_details_tab.dart`, `CharacterEditPage.tsx`, [desktop baseline][desktop-edit], [web phone baseline][web-edit] | Below Voice in Details, after **Import WAV reference** and before the existing ZONOS3 accent, strength and Preview voice controls. **Save character** applies it. |
| AI creator Review | Flutter `steps/review_step.dart`, web `components/aichargen/ReviewStep.tsx` and `CreateAiCharacterPage.tsx` | One Voice section immediately below the portrait. The existing quick saves and portrait action leave the candidate staged. **Save & Finish** flushes the fields before claiming the pending voice. |
| Scenario facilitator | Same desktop and web character editor. Log the actual target identity on the Scenario entry route during parity proof. | The creator title identifies the facilitator. **Save character** applies the voice to that card. Browsing the Scenario roster never starts synthesis. |
| Private group member | Desktop `EditCharacterPage.onSaveOverride` and web `GroupMemberEdit` route to a group member writer. | The creator title and edit header identify the member and group. The member’s existing save action applies the voice to that private copy. The library card and other group members retain their saved voices. |

[desktop-create]: https://github.com/josh-hemphill/front-porch-AI/blob/f7ca8913ea39ffa7d11de14a96e9e8765fd2b8b4/docs/screenshots/zonos3/desktop-create-1440.png
[web-create]: https://github.com/josh-hemphill/front-porch-AI/blob/f7ca8913ea39ffa7d11de14a96e9e8765fd2b8b4/docs/screenshots/zonos3/pwa-create-1440.png
[desktop-edit]: https://github.com/josh-hemphill/front-porch-AI/blob/f7ca8913ea39ffa7d11de14a96e9e8765fd2b8b4/docs/screenshots/zonos3/desktop-edit-1440.png
[web-edit]: https://github.com/josh-hemphill/front-porch-AI/blob/f7ca8913ea39ffa7d11de14a96e9e8765fd2b8b4/docs/screenshots/zonos3/pwa-400.png

The editor uses an installed generator. When both or neither are installed, it starts with Qwen VoiceDesign because it needs less disk and memory. **Change generator** offers MOSS. Setup downloads only the missing generator and dialogue renderer. The app checks space and free RAM first. Settings also offers individual downloads. The host owner controls generation, WAV import, model installation, renaming and deletion. Guests can choose an existing voice.

## Dialog and playback

1. Describe the sound. Review the generator, free memory requirement and total remaining download before consenting. Keep the description after a failed transfer.
2. **Generate voice** produces a take. With two takes, **Replace take 1** (or the other unselected number) preserves the selection until a successful result arrives. Numbers stay stable. If the new take finishes just before Stop, the editor keeps the selected take and shows which replacement finished.
3. **Hear in dialogue** uses the selected take with the card’s current accent. Playback must start to enable **Use this voice**. **Play original sample** is optional. Use **Stop** to return to the initiating control.
4. Check the editable name. **Use this voice** returns to the editor. The pending row replaces the old selector until Undo or Save. **Preview this voice** uses the pending take with any new accent. **Change voice** keeps the description and name for a new attempt. Cancelling a replacement preserves the earlier selection. If the editor recovered an interrupted save, check the replacement box before choosing **Use this voice**. Unchecking it keeps both the recovered selection and the new takes available while the dialog is open.
5. Review speech readiness. Changing the chat engine affects the host and requires a separate decision. Save in the editor to publish the voice. Reopen with ZONOS3 enabled to play a test line. Exported cards carry the ID and accent. The editor and playback warn when the receiving computer lacks that ID.

An auditioned draft can wait up to 24 hours between uses in the running app. Other drafts expire after 30 minutes. The pool retains the eight-draft and 32 MiB caps. A durable interrupted publication follows the separate recovery rules below.

The character picker includes saved local voices even when speech is off or another engine is active. With another engine active, chat uses its global voice and keeps the local assignment for ZONOS3. Open **Voice & Media settings** to check the renderer, download its model and enable chat speech without losing draft edits.

**Manage voices** shows the host owner usage counts and the names of assigned characters, private members and their groups. Guests cannot open this list. Rename changes the saved name while keeping assignments intact. The picker distinguishes names across the whole list, including voices from other engines. Rename edits the original name. Closing the library refreshes the editor’s choices, including changes from a second editor.

Reassign the global voice, active cards and private members before deleting a voice. Delete requires confirmation and checks usage again under the publication and database locks. If a voice disappears while an author is choosing it, Save requests a replacement. Unchanged references on imported cards survive unrelated edits.

At wide sizes the panels sit side by side. Narrow layouts use a single column. Short phone screens scroll the whole dialog to keep the controls reachable. The web dialog restores keyboard focus on close.

## Download language and placement

Use the Kokoro and Whisper settings pattern for all three packs. Each row shows the model name, required download size, Download, a progress bar with percentage when known, Verifying, then Model ready or Retry download. Verification is a separate state and the ready label describes a usable local pack. Settings lets the host owner prepare models in advance. The creator shows the same host state, offers the same Download action on first use, and shows an owner instruction when that action is unavailable.

A transfer continues when the author closes a dialog or moves between settings and the editor. The reopened view can resume observing progress without starting a duplicate request. Selecting MOSS or Qwen just changes the intended provider for a future take. The three rows track independent capabilities. The editor bundles the cost of missing packs in one action. Keep download, generation and playback status near their own controls. Use explicit Download clicks for these large packs. Merely opening a card, opening settings or changing a selection checks status.

## Failure and persistence

| Starting state and action | Visible result | Saved result |
| --- | --- | --- |
| No usable provider, install forbidden, or memory below threshold | Specific reason per provider and a next action if one exists. Leave the regular selector/save available. | Existing voice or explicitly selected ordinary voice. |
| Download interrupted, retry | Model stays missing with an inline error. Retry only the selected model. | Existing voice. |
| Prior take auditioned, next generation fails or is cancelled | Previous take stays playable. Retry preserves the description. | Existing voice. |
| Job in flight, switch target or close editor | Revoke old job and preview. New target starts with its own selection. Ignore any late completion. | Each target retains its own saved voice. |
| Dialogue unavailable, or playback fails | Sample stays available with renderer install/retry. Explain the failure near the relevant preview control. | Existing voice. |
| Accept a take, then dismiss just the creator, or discard the editor | Closing the creator retains the staged take. Discarding the editor resets the Voice selector to the latest saved value. | Existing voice. |
| Accept and Save, commit fails | Retain the selected take, status and retry. | Previous assignment remains authoritative. |
| Edit or AI Review races another voice selection | Show the latest saved voice. Cancel leaves the draft unchanged. **Use saved voice** releases the pending choice. **Reapply my choice** keeps the take and refreshes the expected voice. Both require another Save. Resubmit only edited fields over the current card. If both authors edited the same text, stop and show the conflict. If the saved accent changed, show the latest setting and require another explicit selection, including Off. | Latest saved voice until successful commit. |
| Catalog activation is interrupted | Keep the selected take for retry and allow explicit discard. Activate the catalog before committing the new assignment. | Previous card, export and playback. |
| Reopen, start live playback or reimport | Show and play the committed reference under the existing TTS settings. A destination missing the reference uses the normal fallback. | The reference ID and any existing accent travel with the card. |

## Review gates and owners

| Owner | Evidence required before requesting review |
| --- | --- |
| Flutter and web UI | Record real app **before and after** screenshots for every entry-point row in Harbor light and dark. Use desktop 1440 and 1920, web 1440 and 400, and a 320 px reflow check. Confirm app components, labels, order and keyboard equivalents against the baselines. Record a real screen-reader pass on both platforms, verify status announcement and touch targets, and add the shared-surface golden and parity entry. Include the screenshots in closed-by-default disclosures in the PR description. |
| Runtime and release | Verify exact artifact and codec licenses, hashes, packages and CPU capability for each provider/platform. Record actual generated preview, dialogue at the card’s accent, Stop and playback after reopening. Verify local playback, cancellation and preemption independently of subjective model quality. Report unsupported resource and platform states visibly. |
| Persistence and security | Exercise direct desktop and authenticated browser routes with real app state. At each pre-commit and activation fault, examine catalog and files, row, reader snapshot, and playback after restart. Cover two editors, two sessions, private member vs. source, AI portrait and debounce writes and replay of the same operation. |
| PR owner | Rebase on the merged #806 SHA and rerun the before/after checks against that actual baseline. Run focused integration tests, browser preflight, goldens and ready-for-review Chromium/WebKit journeys. Report real-model execution, CI links and any remaining release holds. |

The interactive prototype and its check report are the evidence for the design review. Windows, macOS and Linux creator binaries, app accessibility and durable behavior are release evidence to collect during implementation.
