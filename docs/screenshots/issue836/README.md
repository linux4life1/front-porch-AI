# Issue #836 — desktop dialog renderer evidence

These 1440 × 900 images are captured from the actual Flutter widgets, using
Midnight light and dark themes and the same three seeded chat summaries. The
before images render the original Rawhide widgets; the after images render
the shared Manage/Continue history dialog. They are widget-renderer fixtures,
not captures of a running desktop application.

Live desktop and wide/phone WebUI verification remains required before
opening a PR. The cloud test environment cannot create the sockets required
by a native display or Chromium process.
