# Voice creator verification

## Installed application

The following captures show the editors running against an isolated library of fictional characters. They use live model output.

| Step | Desktop | Hosted web |
| --- | --- | --- |
| Open the editor | [Character details](../screenshots/voice-creator/implementation/desktop-editor.png) | [First setup](../screenshots/voice-creator/implementation/web-setup.png) |
| Compare takes | [Dark](../screenshots/voice-creator/implementation/desktop-dialog.png) and [light](../screenshots/voice-creator/implementation/desktop-dialog-light.png) | [Wide](../screenshots/voice-creator/implementation/web-wide-dialog.png) and [narrow](../screenshots/voice-creator/implementation/web-phone-dialog.png) |
| Preview before saving | [Pending choice](../screenshots/voice-creator/implementation/desktop-staged.png) | [Pending choice](../screenshots/voice-creator/implementation/web-staged.png) |
| Check usage before deleting | [Manage voices](../screenshots/voice-creator/implementation/desktop-library.png) | [Manage voices](../screenshots/voice-creator/implementation/web-library.png) |

To reproduce, build with the native creator and renderer. Set `FPAI_VOICE_TEST_MODELS` to a directory containing the pinned Qwen and ZONOS3 pack directories. The tests copy the packs into a sandbox. To capture images, point `FPAI_VOICE_PROOF` to an existing output directory. Run the desktop test and the browser host in sequence because both builds replace the same application bundle.

```sh
flutter test -d linux integration_test/voice_creator_real_test.dart
flutter test -d linux integration_test/web_ui/browser_test.dart
```

The browser suite includes `voice-creator.spec.ts` and `voice-editor-paths.spec.ts`. With the pinned models, the latter exercises manual creation, Scenario, AI Review and a private member, and reimports exported PNG and JSON cards after removing the original local recording. The recovered-voice UI check supplies a pending reservation, then uses a real new Qwen take. Separate service tests cover interrupted saves and reservation recovery. The full-library and retry UI checks control the server response.

Without model packs, the browser suite still checks the clean setup path. The delayed model discovery and guest UI cases control the status response. Separate server tests check authorization. For a live transfer check, run `FPAI_VOICE_LIVE_DOWNLOAD=1 flutter test test/services/tts/voice_lifecycle_test.dart`. This interrupts a real MOSS download, checks that the active stage survives concurrent cleanup, shuts down the service and verifies a fresh Qwen download of about 2.8 GB. The test deletes its temporary library.

The native runtime workflow checks the packaged application during Qwen generation. It requests shutdown, forcibly kills a fresh parent, then starts a new generation and shuts down again. Linux and macOS also exercise SIGINT and SIGTERM separately. Windows uses forced termination to exercise parent loss. Only on hosted Macs reporting less than 7 GiB available, the probe reports measured memory and injects an admission budget only in the test executable. It interrupts the real Qwen worker after 150 ms of startup. Windows, Linux and Macs with sufficient memory use the ordinary memory check and interrupt after 1.2 seconds. This verifies process lifetime. It does not establish full generation on the hosted Macs. The helper exception still requires a maintainer decision.

## Historical prototype checks

The following sections describe the earlier browser prototype. Use the installed application checks above to assess the shipped workflow.

Prototype checks exercise local browser UI and actual audio playback of four fixed, synthetic WAV fixtures. Provider downloads, inference, authoring contexts, editor ownership, and persistence are simulated. A “saved voice” here is the prototype’s separate in-memory saved selection. The [release gates](character-voice-creator.md#acceptance-before-merge) cover real Flutter/PWA, worker measurements, and persistence.

### Prototype workflow evidence

| Browser fixture | Starting point and action | Visible outcome | Saved fixture outcome |
| --- | --- | --- | --- |
| Desktop and hosted web × Create, Edit, AI Review, Scenario facilitator and private member | Describe → Generate sample → Hear in dialogue → Stop → Use this voice → editor Save → select global and Save | Selected the take’s stable generated ID in the ordinary picker and used the context-specific save action. AI Review also exercises an early portrait save and going back and returning to Review. | Original voice before Save, named voice after Save, global after explicit reset. |
| Two providers | Enter description, generate MOSS take, play sample and dialogue and Stop each. Change to Qwen, generate again, select Qwen, play both previews, stage it, reopen and Cancel, then Discard changes. | Kept both takes. Use unavailable until selected take previewed. Cancel retained prior staged selection. Discard reset selector. | Original voice throughout. |
| No providers, lower memory and non-owner | Open creator with no providers, or pick MOSS when Qwen alone is ready. Leave creator and select/save another ordinary voice in the unavailable case. | Precise unavailable, memory or owner message. Qwen capability was independent. Ordinary selector and Save remained available. | Ordinary choice saved explicitly. Memory and permission paths did not change the voice. |
| Shared settings/creator job | On desktop 1440 and hosted web 1440/400, select a missing MOSS, open Voice & Media, start Download, close settings and reopen the creator. Observe verification, inject a failure, retry there and return to settings. | Same host job progress and distinct verifying phase. Failed state retains Retry; ready appears after successful verification. The test counts one launch plus the intentional retry and no start from selection or either screen opening. | Prior voice and draft unchanged. |
| MOSS alone ready | On desktop 1440 and hosted phone 320, choose missing Qwen, confirm Generate is disabled and install Qwen explicitly. | MOSS is independently ready. Qwen becomes playable after install. | Original voice. |
| Missing model and interrupted installation | Choose missing MOSS while Qwen is ready, install, encounter an injected failure, change the description, install again and generate. | Failure stayed visible across editing. Retry installed MOSS and enabled generation. | Original voice. |
| Renderer prepared before first use | On hosted phone 400, start ZONOS3 before generating a take. | Both creator and settings confirm Ready from the same model state. Focus returns to the ready provider so the author can describe a voice. | Original voice. |
| Missing renderer | Generate a take with the base pack missing. Play sample and Stop, install ZONOS3, play dialogue and Stop. | Sample played immediately. Dialogue and Use initially blocked. Same take available after install. | Original voice. |
| Generation failure | Audition a good take, start a second, inject failure and retry. | First take preserved and usable. Retry added a second. | Original voice. |
| Cancel and target change | Start a delayed generation, cancel, start again, switch private target and reopen before the old result returns. | Cancel acknowledged. New target header, breadcrumb, body and dialog identity, empty description, and no take after older completion on hosted phone 400. The source target’s saved fixture state is also checked. | New target’s original voice. |
| Playback error | Inject failure starting dialogue, retry and Stop. | Retry message, Use blocked until successful playback, Stop returned focus. | Original voice. |
| Failed Save | Stage new voice, save with an injected error, then retry. | Pending take and retry status survived initial failure. | Original voice after error, new voice after retry. |
| Duplicate name and saved custom choice | On desktop 1440 and hosted phone 320, stage a generated take named Savannah, save it, stage another, then return to the previous saved custom voice in the picker. | Ordinary Savannah and new Savannah have different option IDs. The saved custom voice stays present while another take is pending. | New Savannah’s generated ID after Save. Explicitly returning to it after staging another preserves that same saved ID. |
| Reuse an accepted voice | On desktop 1440 and hosted phone 320, save a voice for a private member, reset the member to global, then select and save the generated voice on a second private member. | The generated option remains in the picker with the same ID in both editors. The second member opens with their own voice. | Original member stays on global. Second member keeps their old voice until explicitly saving the generated ID. |
| Focus while generating | On desktop 1440 and hosted phone 320, tab to an existing take during a new generation. Separately switch to a provider requiring the owner, and cancel or let the original job end. | Take radio keeps focus when results arrive. After Cancel disappears, focus lands on the selected provider when Generate is unavailable. | Original voice. |
| Renderer needs host owner | On desktop 1440 and hosted phone 320, generate and play the sample as a non-owner while ZONOS3 is absent. | Sample plays and stops. Renderer action explains owner requirement. Dialogue and Use stay unavailable. | Original voice. |
| Another editor saves first | Stage a take, inject concurrent change, try saving again before resolving it. Exercise keep and reapply separately. | Explicit resolution required. Keep reloads the actual saved option. Reapply requires an explicit subsequent Save. | Concurrent editor’s value until explicit successful reapply. |

### Prototype layout evidence

The reference run passed 40 Chromium workflow cases, eight Chromium layouts, and one 400 px WebKit exercise covering playback, Escape and focus return. Tested active text contrast minima were 7.36:1 dark and 5.79:1 light. Tested essential control minima were 3.66:1 dark and 4.30:1 light.

The comparisons use [#806’s current baselines](character-voice-creator-ux.md#entry-points-and-ownership). The existing voice picker, WAV import, accent, strength and Preview voice controls establish the placement. Closed-dialog captures show the resulting order on desktop, wide web and phone. The new modal keeps the same control order in the prototype’s desktop and hosted web renderings. Side-by-side panes collapse to a single scrollable column and keep the title and footer available. The screenshot files in the PR depict this prototype, using fictional seeded data.

The browser checks cover dialogs labeled by the heading, status text on success and failure, the input’s description association, 44 px actions, no horizontal overflow, pinned footer, focus containment, forwards and backwards wrap, Escape and focus return, and reduced-motion CSS. Contrast is computed for the tested text, error, selection, essential border and focus pairs in each prototype theme. These are browser DOM, pixel geometry and interaction checks. The implementation gate includes assistive-technology testing and production theme tokens.

### Reproduce the prototype checks

Use the repository’s Playwright version, its installed Chromium, optional WebKit, and Node 24. Supply the four WAV fixture files below through `VOICE_FIXTURES`. For a layout/workflow reproduction, any short audible WAV may be substituted at these four paths. Use the original clips to reproduce the audio used in the review. The sample and dialogue WAVs are recordings from the prior listening comparison, each using the provider’s own designed reference.

```text
raw/references/moss/maeve.wav
raw/references/qwen/maeve.wav
raw/zonos3/maeve-moss-01.wav
raw/zonos3/maeve-qwen-01.wav
```

```sh
PLAYWRIGHT_PACKAGE="$PWD/web_ui/package.json" \
VOICE_FIXTURES=/absolute/path/to/fixture-directory \
VOICE_SCREENSHOTS=/absolute/path/to/screenshot-output \
VOICE_WEBKIT=1 \
node docs/design/voice-creator-prototype/verify.mjs
```

`VOICE_WEBKIT` is optional. With a nondefault browser install, set `PLAYWRIGHT_BROWSERS_PATH`. Each playback check uses a real local WAV and verifies play and Stop independently of the simulated generation. No application account, external services or voice model is needed for the prototype check.
