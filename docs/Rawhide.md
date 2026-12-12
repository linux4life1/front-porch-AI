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

- **iPhone no longer zooms in when you tap a text box** — Focusing the chat box, search, a setting or any other field on an iPhone used to magnify the whole page. On a touch screen those fields now stay at least 16px, and pinch-zoom still works. On the web app.

- **ZONOS3 voices for scenarios** — Enable local ZONOS3 Mini on Windows, macOS, or Linux, then assign a voice and optional Irish or Australian accent to a character or group member. Import a WAV reference or choose a preset, and preview the voice before saving on desktop or in the web app.
