# Web UI ⇄ Desktop Parity Checklist (W8 sign-off)

This is the parity sign-off for the React/TypeScript web UI (`web_ui/`, served by
`lib/services/web/`) against the native Flutter desktop app. It is the authoritative
"desktop feature → web status" map called for by **W8** of the web-rewrite roadmap.

**Scope of "parity":** desktop/tablet ≈ 1:1 with the desktop app; phone = same
capabilities, adapted (drawers/sheets/overflow), never silently dropped. The web
layer is a thin API over `ChatService`, the `chat/` leaves, and the repositories —
so the Realism/Needs 1:1↔group behavior is identical by construction (it is never
recomputed in the web layer).

## Legend

| Mark | Meaning |
|------|---------|
| ✅ | Full parity on the web (desktop/tablet); adapted on phone |
| ◑ | Present and usable, intentionally simplified vs desktop |
| ⚙️ | Works on the web, but first-time *engine/hardware setup* stays on desktop (by design) |
| ❌ | Out of scope — confirmed no-go (see bottom) |
| ⏳ | Decision pending (not built yet) |

## Chat

| Feature | Status | Notes |
|--------|:--:|------|
| Send / stream replies (WebSocket) | ✅ | Tokens stream over the single multiplexed `/api/ws`. |
| Stop / regenerate / continue | ✅ | Buried-host regen included: when a Scene Guest chimes after the host's reply, the host bubble offers the desktop's "Regenerate main character (removes the NPC’s reply)" (`regenerableHostBelowGuests` in chat state, `target=mainCharacter` on `/api/chat/regenerate`). |
| Swipes (alt generations) | ✅ | |
| Edit / delete message | ✅ | |
| Thinking (`<think>`) blocks | ✅ | Collapsible per message. |
| Author's note | ✅ | The header on/off switch (keeps the text, sends none) and each group member's note switch ship on both. |
| Slash commands (`/join`, `/create`, `/promote`, `/speak`, `/exit`, `/turnorder`, `/scan`, `/expression`, `/afk`, `/image`, …) | ✅ | Routed through `sendMessage`, identical to desktop; `/`-cheat-sheet popup included, and its rows are served from the host (`GET /api/chat/slash-commands` renders `kSlashCommands`) so the sheet cannot drift from the desktop helper (ledger #14). |
| Inline images in messages (`![](url)`) | ✅ | `MessageContent` renders them (parity with desktop `ExternalImageWidget`). |
| Insert a generated image into chat | ✅ | "Insert into chat" in the image panel → appends to the latest message. |
| Sessions / conversations drawer | ✅ | List, resume, new. |
| Saved chat archive search (#838) | ◑ | Library **Search chats** on both native and web/phone; same local SQLite lookup, owner scope, result labels, paging and exact saved-message navigation. Pinned native production-dialog goldens and actual Chromium wide/phone-sized screenshots verified, including group filter, Cancel/restart and exact saved-session navigation; constrained phone viewport scroll/Close verified. Both clients automatically continue bounded scan chunks. Live native library/transcript capture and separate phone WebKit journey remain pending. |
| Macros (`{{char}}`, `{{user}}`, …) | ✅ | Expanded server-side in `ChatService`, so web inherits them. |

## Realism & Needs

| Feature | Status | Notes |
|--------|:--:|------|
| Bond / Trust / Emotion / Arousal / Fixation / Spatial / Time display | ✅ | Read from session getters; focus-scoped per cast member. |
| 7 Needs bars | ✅ | |
| Per-message Realism + Needs chips | ✅ | From `metadata['needs_deltas']` etc. — never recomputed on the client. |
| Realism value edits | ✅ | Via the sidebar tools. |
| Chaos Mode pressure + Chance Time | ✅ | |
| NSFW toggle + cooldown | ✅ | |
| Objectives (view / generate / set) | ✅ | Focus-scoped to the selected participant. |
| Memory / RAG per-chat toggle | ✅ | The toggle is present; embedding-sidecar *setup* is desktop-only (no-go). |
| Scene / time set | ✅ | |
| 1:1 ↔ group behavioral parity | ✅ | Guaranteed: web never reimplements the simulation. |

## Characters

| Feature | Status | Notes |
|--------|:--:|------|
| Library grid (search / sort / folders) | ✅ | Folder tiles are portrait tiles with a 2×2 member-portrait montage (up to 4) + "N characters · M groups", the desktop's `folder_grid_card.dart` (ledger #4): `GET /api/folders` carries `preview` rows (id + avatar version) and `FolderCard` reuses the `.group-art` montage CSS. |
| Open / start chat | ✅ | |
| Manual creation wizard | ✅ | Step-indicator wizard mirroring `create_character_page`. |
| **AI character creator** | ✅ | `/create-ai`: describe → generate (live steps over WS) → editor. Thin driver over the existing headless `CharacterGenService`. |
| AI creator **Realism step** | ✅ | PR 8c: a Realism step follows Greetings (Mode → Details → Output → Generate → Profile → Greetings → Realism) with the desktop's "Porch Life" title and paragraph and the shared Realism form, Needs inside, intimate rows only with 18+ on. It works on the already-saved character and saves as you go (the Realism values alone). The creator saves a new card with Realism where Porch Life has the engine (`realismDefault`). The outfit hint (#370) sits above Pockets & Wardrobe when the first message changed since the outfit was read, with Re-read and Keep (the record rides on the card, so it survives a reload). Its last button is the web creator's Open in editor (the desktop's is Save & Finish on Review). |
| AI creator **Review step**: portrait source (Upload / Generate / None), gallery + expression tagging, expression pack generate / ZIP import, tags, Save & Finish | ✅ | PR 8d: the web wizard ends on the desktop's Review step — the portrait rail (three sources, crop-and-apply, extra uploads tagged as a look or an emotion, ZIP sprite packs, the portrait prompt with its veto card, expression packs run straight to import), the card's name and tags, the editable Description / Personality / Scenario / First Message / alternate greetings with their opening-state forms / System Prompt, the example-dialogue and lorebook rewrites, the lorebook's keep boxes and per-entry dialog, and Save & Finish. Vision QC is held back (its own ⚙️ row). |
| Expression pack **Vision QC** | ⚙️ | Held back by maintainer ruling (2026-11-15, PR 8d): the web runs the creator's pack straight to import with no QC switch and no hold-back. Desktop-only. |
| Edit character (all fields) | ✅ | |
| Per-character lorebook editor | ✅ | |
| Multi-avatar management + set prime | ✅ | Upload / remove / set prime. |
| Expression portrait (mood-driven) | ✅ | Swaps on `chat_updated`. |
| Import character card (PNG / .byaf) | ✅ | Upload → desktop import path. |
| Delete character | ✅ | |
| Avatar **crop** UI | ◑ | Audited PR 8b. Where both surfaces upload, they match: Looks upload as-is on both; the Stoop profile photo is square-cropped automatically on both (no crop UI). The web also face-crops Expression uploads (`AvatarManager.tsx` → `ImageCropModal`), which the desktop gallery does not. Open gaps are missing upload controls, not missing crops: the desktop crops a picked portrait in the create-character Portrait step, the Avatar Gallery's Set/Replace portrait and Image Studio's accept-as-avatar; the creator's Review step now crops its portrait upload (PR 8d), the other two still have no upload entry point. Persona avatars are not cropped on the desktop and have no upload on the web. |
| Export character card | ✅ | Library actions download the PNG card and the JSON (`useLibrary.actions.ts`: `/api/characters/<id>/export.png`, `export.json`); groups export as PNG too. |

## Groups / Cast (unified model)

| Feature | Status | Notes |
|--------|:--:|------|
| Unified cast roster (host + guests/members) | ✅ | `CastBar`; one chat, changing cast. |
| Add character to scene (`/join`, `/join --full`) | ✅ | `CharacterPicker`. |
| Promote scene → group (`/promote`) | ✅ | |
| Per-speaker labels, focus-to-scope sidebar | ✅ | |
| Turn order, director mode, group system prompt / scenario / first message, per-member prompts | ✅ | Gated on `isGroupMode`; settings-only save (the old create-wizard was retired in WU3 in favor of the in-chat flow). |

## Worlds / Lorebooks · Personas

| Feature | Status | Notes |
|--------|:--:|------|
| Worlds list / detail / save (rename) / delete | ✅ | |
| Shared lorebook entry CRUD | ✅ | |
| Persona switch | ✅ | |
| Persona create / edit / delete | ✅ | Redesigned to the desktop page: hero card for the default persona, "All Personas (N)" grid with description previews, name subtitle when a title exists, tap-a-card-to-set-default + "Make default", kebab (Edit / Export JSON / Make a Character / Delete, Delete only while >1), and the `PersonaColors` palette circles. |
| Persona avatars | ✅ | Imported avatars paint from `GET /api/personas/<id>/avatar`; no avatar falls back to the palette circle + person glyph, like the desktop. |
| Persona JSON import / export | ✅ | Import JSON button feeds the desktop's `importFromJsonFile` (FPAI bundle, SillyTavern V2/V1, V2 card, generic name+description) over `POST /api/personas/import` (raw body); each card exports one persona as the ST file the desktop writes (`<name>_FPAIpersona.json`) over `GET /api/personas/<id>/export.json`, and the header Export All downloads every persona as `FPAI_personas.json` over `GET /api/personas/export-all.json` — the desktop's multi-persona name. Failure copy matches the desktop (ledger #15b). |

## Image generation

| Feature | Status | Notes |
|--------|:--:|------|
| Backend choose (remote API / A1111 / Draw Things) + config | ✅ | |
| Generate + download | ✅ | |
| Insert into chat | ✅ | See Chat. |
| Prompt workspace / style presets / history / variations | ◑ | Web has a focused prompt + generate panel; the desktop Image Studio's richer workspace (style preview grid, history, variations) is not fully ported. |

## Voice

| Feature | Status | Notes |
|--------|:--:|------|
| TTS playback (🔊 per reply) | ✅ | Synthesized on host, played on the **client** device. |
| STT dictation (🎤) | ✅ | Recorded on-device, uploaded; **gated on a secure context** (Tailscale/ngrok/localhost) — browsers block the mic over plain-LAN http. |
| Voice calls (1:1) | ❌ | Desktop-only forever: the browser round trip is too slow for conversation (maintainer ruling, 2026-11-13). |
| Voice-call settings (call model, voice buffer, call system prompt) | ❌ | Go with voice calls: desktop-only (ruling, 2026-11-13). Settings → Voice & Media on the web leaves them out. |
| Mic device list, Whisper model + download | ⚙️ | Host-side capture and first-time engine setup stay on desktop; a browser only sees its own devices (maintainer ruling, 2026-11-13). The web's STT card says where they live. |
| TTS/STT **engine + voice setup** (desktop "Configure") | ⚙️ | Voice uses whatever engine you configured on desktop; choosing engines / downloading voices stays in the desktop settings. The web's Text-to-Speech card shows the engine and voice, and keeps its on/off switch where the desktop has Configure. |
| Character voice creation | ✅ | Manual create, library or private group edit, and AI Review use the same host-side MOSS and Qwen downloads, generation, sample/dialogue audition, Stop, pending assignment and Save. Voice & Media offers advance downloads in both clients. |
| Settings → Text-to-Speech / Voice Input (STT) switches | ✅ | Host settings (PR 7c layout: the desktop's header + card per group). |
| Settings → Auto-send transcription | ✅ | Host setting, shown under Enable Voice Input while it is on (PR 7c). The web's own dictation honours it: into an empty box the transcript is sent; otherwise it joins the draft, as on the desktop. |
| Settings → Expression Images (enable, Classification, Display, Re-roll, Emoji Burst + size, Fallback) | ✅ | Host settings, same words and order, sub-controls only while enabled (PR 7c). |
| Settings → Expression ONNX model (ready check / download) | ✅ | Same button: green check when on disk, spinner while it downloads (polled), download otherwise; a failed download says so (PR 7c). |
| Settings → Photo Understanding (offline vision helper) | ✅ | Self-hiding like the desktop card: shows only while installed (Remove) or downloading (progress + Cancel) (PR 7c). |
| Settings → Image Generation switch | ✅ | Host setting (PR 7c). It shows or hides the desktop chat's Image Studio button; the web composer has no Image Studio button (the web reaches Image Studio from the nav). |
| Audio-missing notice under Text-to-Speech | ❌ | Not ported: it reports the desktop machine's sound libraries, and web replies play on the browser's own device. |

## Models / Backends

| Feature | Status | Notes |
|--------|:--:|------|
| LLM Local ↔ API choose + edit + flip | ✅ | |
| Switch local model (restart Kobold) | ✅ | Confirm dialog (interrupts generation). |
| Installed-models filter | ✅ | The desktop's "Filter models…" field (case-insensitive name substring, `model_manager_page.dart:364`); local to the list, no round trip. |
| Models-folder ops (Change folder / Reset / Open in File Manager) | ⚙️ | Host-only (ledger #15c): a remote client must not point an internet-exposable server at an arbitrary host directory, and a browser cannot open the *host's* file manager. The path shows read-only (`GET /api/backend/models-folder`, `backend_facade.dart:196-202`); the ops stay in the desktop app. |
| Import model from computer (.gguf / .kcpps upload) | ⏳ | By design for now — one-chat-ux.md:284: the GGUF control on the web stays the served dropdown + HF downloader; a multi-GB upload over the PWA needs its own chunked story. |
| HuggingFace browser + downloader (progress) | ✅ | Polled progress. |
| Backend start / stop / restart + status | ✅ | |

## Settings · Account · Remote access

| Feature | Status | Notes |
|--------|:--:|------|
| Backend / model selection, samplers, generation params | ✅ | |
| Account: username + Argon2id password + TOTP 2FA | ✅ | First-run setup, recovery codes. |
| Sessions: per-device, "log out everywhere" | ✅ | |
| Remote access: Tailscale / ngrok guided setup | ❌ | Desktop-only (maintainer ruling, 2026-11-13, PR 7a): a browser session exists only because a tunnel is already up, so managing tunnels in it is circular. The web's Advanced settings tab and `/remote` route are gone; setup lives in the desktop's Advanced tab. |
| PWA install (Add to Home Screen) | ✅ | `InstallHint`: `beforeinstallprompt` button + iOS manual steps; auto-hides once installed. |
| Theme — dark mode, per-device follow | ✅ | Dark mode is the host's: changing it in the browser changes the desktop and every open session follows (host-wide ruling, 2026-11-13). |
| Theme gallery, accent, UI font, corners | ✅ | Host-wide like dark mode (PR 7b): the gallery previews all eight themes from host-resolved palettes, the accent picker writes the desktop's accent (the host fits it for readability and says so), and the UI font and corners paint from the host. |
| Corners on every surface | ◑ | The corner scale drives the three radius tokens (`--radius`, `--radius-card`, `--radius-badge`); ~380 literal radii in `web_ui/src/styles` still ignore it. Migration follow-up, pinned by ruling 2026-11-13. |
| Chat colors | ✅ | Host settings since PR 7b: the six roles read and write the desktop's own colours (per brightness), with "Use the theme's chat colors". |
| Chat Font | ✅ | The desktop's 18-face catalog is served by the host so the two pickers cannot drift; the chosen face loads from Google Fonts at runtime like the desktop, with the system stack offline. |
| Per-character chat font and colours | ◑ | Painting ✅ (PR 8b): a card's own chat font and six chat colours paint its bubbles on the web as on the desktop (chat theme → card → global; in a group the speaking member's card on a reply, none on the user's lines), and a card saved elsewhere repaints an open chat. Editing: the font has no editor on either surface (it arrives with an imported card); the six colours are edited on the desktop in the chat's UI Settings dialog (no chat theme on), which the web's Chat theme panel does not offer. A reply still streaming wears the global look until it lands. |
| Hardware/GPU flags, KCPPS presets, cloud sync, backups, data-dir | ❌ | No-go (see below). |

## The Stoop

| Feature | Status | Notes |
|--------|:--:|------|
| Browse, card detail, comments, creator pages | ✅ | Through the `/api/stoop` relay; the PWA never talks to the backend directly. |
| Share a card (4-step upload wizard: Pick / Details / Content / Review) | ⏳ | The web Share tab is a "Sharing — coming soon" placeholder (`StoopSection.tsx`); the desktop wizard is `stoop_upload_page.dart` + `stoop_upload/` (~1,400 lines). Not built; next SOW candidate (drift ledger #11). |

## Accessibility / PWA (code-level — done here)

- Icon-only buttons carry `title` + (for the new emoji voice controls) `aria-label` / `aria-pressed`.
- Streaming reply region is an `aria-live="polite"` so screen readers announce incoming text.
- Esc closes drawers / cancels edits; Enter sends (Shift+Enter newline).
- Service worker + manifest via `vite-plugin-pwa`; install only offered in a secure context (the browser refuses SW/`beforeinstallprompt` on insecure origins).

## ⚠️ Needs YOU — manual sign-off (cannot be done in CI / headless)

These require a real browser/device and are the only remaining W8 items:

- [ ] **Safari (macOS)** — chat streaming, wizards, Realism/Needs panel.
- [ ] **Safari (iPadOS)** — tablet master/detail layout; touch.
- [ ] **Firefox (Windows)** — full pass.
- [ ] **iOS Safari + Android Chrome** — phone layout (single-pane, drawers), the Realism/Needs sheet.
- [ ] **PWA install** on a secure context (Tailscale MagicDNS / ngrok) — install, relaunch, confirm the session cookie persists.
- [ ] **Mic (STT)** in a secure context; **TTS playback** over Tailscale on the client device.
- [ ] Keyboard-only + screen-reader spot check.

## Out of scope (confirmed no-go)

Cloud sync (deprecated), backups / DB cleanup / vacuum, hardware/GPU/accel flags +
ROCm/CUDA wizard, data-dir / root-path settings, the app updater, process/log
viewers, raw `.kcpps` launch-flag authoring, and RAG/embedding-sidecar *setup*
(the per-chat "use memory" toggle stays). The app updater and these are
desktop-only by design.

## Porch Stories (novel generator)

| Feature | Status | Notes |
|--------|:--:|------|
| Project list (create / open / delete) | ✅ | `/stories`. |
| Setup wizard (concept, style, AI config, chat-history seed) | ✅ | 3-step StepIndicator wizard. |
| Story-bible dashboard (concept/cast/threads/lore/acts) | ✅ | Generate via architect / act-structure / autopilot; live progress over WS. |
| Act → scene → beat structure tree | ✅ | Generate scenes/beats/full-act; per-scene auto-write. |
| Beat-by-beat prose writer | ✅ | Per-beat (re)generate; auto-write scene; per-beat 🔊. |
| Reader | ✅ | Assembled prose in reading order, per-scene read-aloud (reuses voice). |
| Export (.txt / .md) | ✅ | |
| Export (.epub / audiobook) | ✅ | The Studio header's exports (`useStoryExports.ts`): the eBook downloads at once; the audiobook compiles on the host with live status over WS, then downloads. Routes: `/api/stories/<id>/ebook`, `/audiobook`, `/audiobook/status`. |

The whole pipeline is driven by the headless `StoryPipelineService` over the web
facade — no desktop code changed.
