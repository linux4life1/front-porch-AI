# Rawhide — What's New (Nightlies)

These notes are the in-app "Update Available" text for Rawhide builds. Each
nightly publishes bullets under **Unreleased** that have yet to appear in a
published Rawhide nightly. The follow-up action removes previously published
bullets from this file and records the most recently published tag. Write one
bullet per change, on one line, with a bold title.

Last shipped nightly: `nightly-rawhide.20261219.f81ec2125`

## Unreleased

- **More chat export formats** — Export Chat can save Plain Text (.txt) and HTML (.html) copies with a Configuration Info header, including per-swipe model metadata when it was recorded (#837).
- **Voice-design models stay out of the LLM list** — Qwen VoiceDesign, MOSS, and ZONOS3 GGUF packs under `models/` no longer appear in Model Manager or the KoboldCpp picker.

- **Copy a chat message** — User and AI bubbles get a Copy message button that puts the raw text on the clipboard (#843).

- **Engine updates without a restart** — the "Up to date" buttons on Settings → Backend re-check KoboldCpp and OpenCode when tapped and confirm, like the app updater (#826).

- **Update prompt stays a normal size** — the "Update Available" window no longer stretches across the whole screen on wide displays (#824).
