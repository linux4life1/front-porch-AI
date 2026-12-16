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

A provider-ready default may be MOSS or Qwen. A host with neither model ready starts with no selected provider and a reason. Choosing a missing model shows its download size and Download action, or the host owner requirement. Voice & Media offers the same action before opening an editor. The ready model stays available throughout. Host capability text belongs to the model, never to the character. Present desktop pack and hosted server requirements in the same location. Preserve the existing Voice control, including **Use the global voice** and **Import WAV reference**, when no creator backend is available.

## Dialog and playback

1. **Describe the voice** shows model names, per-model state and installation size, then a description and the exact English sample script under a disclosure. Give the author a pitch/pace/delivery example. Accent instruction in the description may affect a take. The card’s separate ZONOS3 accent is the supported control for playback steering.
2. **Generate sample** starts an explicit job. Indicate queued, loading, generating or stopping near the button. An error gives the next action there. **Generate another** retains the prior useful take. With two valid takes, select one to audition and keep a selected prior take while replacing the unselected one.
3. **Audition takes** plays the raw sample and the held-out dialogue. Both use the same **Stop** control in the pinned footer and its action ends the current audio before any new preview. The dialogue uses the draft’s ZONOS3 accent and the selected take’s prepared embedding. If the base pack is absent, show **Download ZONOS3** to the host owner as soon as the creator opens. Play sample stays usable once a take exists. Show an owner action message to everyone else. If that accent’s steering file is unavailable, identify the dialogue as a neutral preview before playing.
4. **Use this voice** requires a validated candidate and a successful dialogue preview start. It places the named voice into the existing Voice selector using a stable voice ID and **Pending voice** and returns focus to **Create voice**. The footer names the editor’s existing save action. The host-wide voice catalog makes committed voices available for later selections on either editor, even after returning the original card to its global voice. The editor’s own save action commits it. Cancelling an active audition or discarding the editor aborts any job and discards its uncommitted candidates. A duplicate display name is distinguished in the picker. Previously saved choices remain available when a different take is pending. Closing only the dialog preserves the prior staged voice, if any.

Use a centered dialog with Describe and Audition side by side at wide sizes. Use a full-height single-column dialog on a short phone with independently scrollable content and a pinned title and footer. At 320 CSS px buttons may wrap and remain reachable. Keep label text and tab order in DOM order across sizes. Put the live status near its action with an accessible name and announce errors once. Focus the dialog title for context, keep Tab inside it and restore focus to the opener on close or Escape. After stopping playback, restore focus to the button that started it. When action availability changes while holding focus, move it to the nearest recovery control. Keep normal labels at WCAG 2.2 AA and the focus indicator and essential boundaries at 3:1. Use at least 44 CSS px handset touch targets for actions, and avoid moving or animating the scrolling region. The implementation uses the application’s current Harbor and other active theme tokens.

## Download language and placement

Use the Kokoro and Whisper settings pattern for all three packs. Each row shows the model name, required download size, Download, a progress bar with percentage when known, Verifying, then Model ready or Retry download. Verification is a separate state and the ready label describes a usable local pack. Settings lets the host owner prepare models in advance. The creator shows the same host state, offers the same Download action on first use, and shows an owner instruction when that action is unavailable.

A transfer continues when the author closes a dialog or moves between settings and the editor. The reopened view can resume observing progress without starting a duplicate request. Selecting MOSS or Qwen just changes the intended provider for a future take. The three rows track independent capabilities. ZONOS3’s row appears before the first generation when dialogue preview needs setup. Keep download, generation and playback status near their own controls. Use explicit Download clicks for these large packs. Merely opening a card, opening settings or changing a selection checks status.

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
