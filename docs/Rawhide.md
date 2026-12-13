# Rawhide — What's New (Nightlies)

These notes are the in-app "Update Available" text for Rawhide builds. The
nightly takes every bullet under **Unreleased** as that build's release
body. When that nightly finishes, a follow-up action runs
`tools/rotate-rawhide-notes.sh` and deletes each bullet that was already in
this file at the commit it built, then records the tag on the "Last shipped
nightly:" line. A note is read here once and lives on in the GitHub release.
A bullet added after that commit stays. Write one bullet per change, on one
line, with a bold title. Nothing else goes in this file.

Last shipped nightly: `nightly-rawhide.20261212.7dd6791f1`

## Unreleased

- **Classic Trust** — Turn it on in Porch Life under The Engine to use the original single trust system. Turn it off to return to Short-Term and Long-Term Trust with your saved long-term progress.

- **Short-Term and Long-Term Trust** — Trust now has two bars: Short-Term Trust (what it was) and Long-Term Trust, which grows slowly from sustained trust and has levels that each take more to reach than the last. Existing trust values are kept; the trust bar is re-segmented to match its tier names.
- **Trust drift** — Short-term trust now drifts back toward neutral — one point every three turns once it has been quiet for ten turns — so trust reflects how things feel in the moment.
- **Trust tiers** — Trust tier names now go all the way up to Implicit Trust and Blind Trust, and the trust bar fills in step with the tier shown.
- **Betrayal** — A single betrayal can cost at most one level of long-term trust; a pattern of betrayals costs more.
- **Recent swings** — After a big jump or drop in trust, the character reacts to that moment first, while long-term trust stays in the background.
- **Repair retry** — A failed trust-repair check now gets one automatic retry.

- **iPhone no longer zooms in when you tap a text box** — Focusing the chat box, search, a setting or any other field on an iPhone used to magnify the whole page. On a touch screen those fields now stay at least 16px, and pinch-zoom still works. On the web app.
- **ZONOS3 voices for scenarios** — Enable local ZONOS3 Mini on Windows, macOS, or Linux, then assign a voice and optional Irish or Australian accent to a character or group member. Import a WAV reference or choose a preset, and preview the voice before saving on desktop or in the web app.
