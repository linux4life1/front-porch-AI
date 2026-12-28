# Saved archive search (#838) — screenshot evidence

All captures use synthetic conversations. The production native Flutter dialog is rendered through the pinned widget-golden harness in Porch light/dark and Midnight dark; these are dialog renders, not a capture of the entire native application window. The unmasked WebUI captures are the actual local app rendered in Chromium at 1440×900 and 400×820. The phone-sized browser test also verifies a 400×540 constrained viewport with independent result scrolling and visible Close. This is phone-sized Chromium, not an iOS WebKit/on-screen-keyboard run.

Source: pinned Ubuntu 24.04 Update Goldens run 52383050482 (both jobs successful). Native canonical snapshots are in `test/golden/widget/_goldens/archive_search/`; WebUI visual snapshots are in `web_ui/e2e/visual/_goldens/`. The latter mask only wall-clock dates, while the review screenshots here are unmasked. No existing Rawhide baseline was replaced.
