# Issue #836 — Manage Chats visual evidence

## Native desktop

The 1440 × 900 desktop images were captured using the actual Flutter production
dialogs under the Midnight light and dark themes. The before images render the
original Rawhide Manage/Continue widgets; the after images render the shared
history dialog, with two of three synthetic chats selected. The in-chat Manage
fixture includes the same Import Chat and Export Chat controls used by the
production entry point; library Manage and Continue omit those actions. The
fixtures include saved model metadata on two rows and verify that the third
does not claim a model.

These are Flutter widget-renderer captures, not recordings of a full native
application. Running a live local desktop process was blocked by the cloud
environment's display/socket restrictions. The local widget tests exercise the
same production controls, confirmation, selection, busy feedback and transfer
callbacks separately from seeded real-service/SQLite tests.

## Web

The wide (1280 × 860) and phone (390 × 844) unmasked captures are actual app
renders from the pinned Ubuntu 24.04 / Flutter 3.50.3 CI integration harness,
using its desktop Chromium project at both viewport widths:

[Update Goldens run #52381481495](https://github.com/linux4life1/front-porch-AI/actions/runs/52381481495).

The eight unmasked before PNGs come from the same pinned workflow running
on a test-only branch off exact Rawhide
`f18e9e781ef301a176b814eca4f84b2af55aa3b3`:
[before evidence run #52385031081](https://github.com/linux4life1/front-porch-AI/actions/runs/52385031081).
That branch differs from the base only in the capture fixture, not production
code or workflows. Each case creates three genuine persisted greeting-only
chats and waits for the old app's actual Midnight surface token. Old history
displays its automatic "New Conversation" preview for those unnamed chats;
the after fixture uses explicitly saved names and descriptions. We preserve
that real before/after difference rather than fabricating matching titles.

The after visual case creates three chats through the real app API and verifies
newest-first ordering, current-chat status, checkbox selection, and enabled
bulk deletion. Their greetings do not contain saved generation metadata, so
the "Last recorded model" field is correctly absent. Separate service and
component tests cover recorded model rendering, including selected swipes.
Only the clock-derived date/count line is masked in the CI comparison goldens;
the screenshots in this directory are genuine unmasked captures. No existing
golden was refreshed or replaced as part of the new web baseline set.

The phone screenshot is Chromium at a phone viewport, not a WebKit device
emulation. The repository's visual golden workflow runs Chromium only. The
normal phone-WebKit end-to-end suite still covers the actual interaction
journeys and should run in PR CI.

## One UI review

Both surfaces use the same title, New Chat/Import/Export actions (where
applicable), centered selection controls, card layout and metadata order,
current styling, destructive action, confirmation, and bottom Close control.
The phone may wrap or scroll to fit without removing actions. Native Continue
Chat is an existing desktop-only chooser; tapping a web library card still
opens its most recent conversation, while its Manage Chats action exposes the
same history controls without introducing a new navigation step.
