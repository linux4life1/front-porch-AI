# Known CI flakes

A failed check is read before it is re-run. This is the list of failures
that have been infrastructure or timing rather than the change under test,
with how to tell, and what fixed or would fix each. A failure not on this
list, or one that fails twice, is a regression until shown otherwise.

How to read a failed job: `gh api repos/linux4life1/front-porch-AI/actions/jobs/<job id>/logs`,
then look for the test name and the first `[E]`, `Test failed` or
`##[error]` line. A job whose cancelled step is "Install Linux desktop
dependencies" never ran a test.

## Infrastructure (re-run once, no diagnosis needed)

- **Linux job cancelled inside "Install Linux desktop dependencies"** — the
  apt mirror hung; the job's own limit (45–60 min) was the only clock.
  First fix: every apt step got `timeout-minutes: 10` and
  `Acquire::Retries=3`, so it failed in minutes and was re-run. It came back
  as a timeout on #618 and #620: one E2E Linux shard pulled ~150 packages
  from azure.archive.ubuntu.com at several seconds each while its siblings
  took 40 s, and Playwright's `--with-deps` sat on the same mirror for 27+
  minutes. Fixed: `.github/actions/linux-desktop-deps` caches the .debs
  (Actions cache, keyed on the runner image and package list), gives every
  apt network call its own clock, and after a failed first attempt moves
  apt to archive.ubuntu.com for one retry and the rest of the job.
  Playwright's browser libraries go through the same action, and the
  browsers themselves are cached. The nightly, release and beta-release
  Linux builds (step "Install Linux desktop dependencies" there too) call
  the same action, release.yml with the .deb cache off, after the first
  Rawhide nightly timed out on its own plain apt step the same way. The
  scheduled nightly runs main's copy of nightly.yml, so it is covered once
  Rawhide is promoted. The log line `apt-retry: attempt 2
  (fallback mirror) succeeded` means the mirror was slow again and the
  fallback absorbed it; `failed on both mirrors` is still infrastructure.
  Expected in these logs, not regressions: apt's `Download is performed
  unsandboxed as root … couldn't be accessed by user '_apt'` (the cache
  directory sits under the runner's temp folder, which `_apt` cannot
  write; harmless); `Unable to reserve cache … another job may be creating
  this cache` when several shards finish a cold key at once (one saves, the
  rest warn; not a failure); and an install step with no clock of its own,
  on purpose: only the step's `timeout-minutes` bounds it, so no inner
  clock can stop dpkg halfway.
- **Windows E2E shard: "Building native assets failed" with no cause line**,
  while the other shards built the same commit — runner toolchain.
- **GitHub runner death**: jobs "cancelled" at about 20 minutes with no
  logs at all (`BlobNotFound`), steps without conclusions.
- **Phone WebKit "Target crashed"** mid-sweep — the browser, not the page;
  `web_ui/e2e/support/fixtures.ts` already gives it one retry on CI for a
  crash only.

## Timing in a test (fixed at the cause; listed so a recurrence is noticed)

- **`integration_test/model_downloader_test.dart`**: the tap on the
  "Search / Download" tab landed on the page transition's IgnorePointer
  right after `appState.setIndex(2)`, then a 3-minute wait for the Search
  button. Fixed: `tapWhenHittable` (in `support/e2e_sandbox.dart`) waits
  for the control to be under the pointer.
- **`integration_test/persona_folder_test.dart`**: the same shape, for "New
  Persona" (Windows) and "Move to Folder…" (Linux). Fixed the same way.
- **`web_ui/e2e/sweep.spec.ts` screens 15 and 18 ("every control works",
  90 s)**: the sweep pressed a story job starter (Autopilot, Redistill,
  Outline scenes, Interview) that launched a real run in the app, and every
  tap after it waited out `settle`'s network-idle on a server that never
  went idle, on that screen and the ones after it. Fixed: those verbs are
  on the sweep's skip list with the other job starters.
- **macOS E2E `group_realism_wiring_test`**: "after a reload, no outbound
  prompt carried the stored emotion across two turns" — macOS shard only,
  seen once after the refractory change; the wait around the reload is the
  suspect if it recurs.
- **E2E `message_actions_test`** (macOS, then Linux): "the bubble … was not
  reachable by scrolling the chat list", with only the last three of five
  bubbles built. #403 made the reveal step the list's own ScrollPosition,
  which was needed but not the cause; it came back on 2026-10-10. The
  cause was in the app: the fake backend's two replies are word for word
  the same, and when the second line and its reply landed between two
  rebuilds, the transcript window took them for older history loaded
  above (same last line, longer list) and slid its mounted rows down by
  two. The greeting and the first line left the list, and three short
  rows do not scroll, so nothing could bring them back. Fixed in
  `isTranscriptPrepend` (desktop `transcript_auto_scroll.dart`, phone
  `transcriptAutoScroll.ts`): rows added with the oldest row unchanged are
  an append. Pinned by `transcript_same_reply_append_test.dart` and
  `ChatMessageList.repeatReply.test.tsx`.
- **`web_ui/e2e/journeys.spec.ts` Director Mode journey: the line never
  sent.** The narrator's or the whisper's line never shows (the
  "Narrator" director note not found, or the whisper note missing), on
  phone WebKit (#627) and desktop Chromium (#623). No `POST
  /api/chat/send` for that line is in the trace. Two causes. (1) Enter
  while the page still thought a reply was streaming: `waitIdle` checked
  Send before it polled the host, so it could pass while the composer
  showed Stop, and `send()` keeps the line in the box then, by design.
  #621's second `waitIdle` narrowed this, it did not close it. (2) On
  phone WebKit the narrate `fill()` never reached the box: the trace
  shows it empty at Enter, so `send()` had nothing to send. Fixed:
  composer lines go through `sendLine` (`web_ui/e2e/support/composer.ts`).
  It waits for `waitSendable` (the host not generating, settling, opening
  the chat, busy with a guest or narrating, then the page showing Send),
  checks the box holds the line, and checks Enter emptied it. It tries
  again only while the line is still in the box, so nothing sends twice.
  A `Composer line retried` warning on a passing run means it caught one;
  the warning says what the box held, which tells WebKit dropping the
  text from the app changing it.
- **`web_ui/e2e/journeys.spec.ts` buried-host regen journey: the `/join`
  line silently refused (409).** The guest never joins, the chime never
  lands, and the later "Regenerate main character" assertion fails
  (`element(s) not found`) with no earlier error. `waitSendable` polled
  the host idle, the page showed Send, `fill` put the line in the box —
  and the `POST /api/chat/send` still came back `409 "A reply is still
  being written. Send it again once it finishes."`. The host was
  generating again in that gap — by elimination the autonomous-turn path
  (the idle-autonomy class in `lib/services/chat/`); no other caller
  raises `isGenerating` after a turn closes. The refusal is correct product behavior — production
  users get the toast and resend — but the page clears the composer
  optimistically, so the old "retry only while the box still holds the
  line" rule could not see a refused line: it was gone by the time the
  box check ran, and the journey sailed on with a missing guest. Fixed
  in `sendLine` (`web_ui/e2e/support/composer.ts`): it watches the
  `POST /api/chat/send` response for the line it just pressed and, on a
  409, resends after the next `waitSendable`, logging a `Composer line
  retried` warning naming the refusal; a 409 that survives every retry
  throws with the host's reason instead of losing the line. The resend
  is the protocol the refusal text itself prescribes. Pinned by
  `web_ui/e2e/composer409.spec.ts`: the first POST is refused 409 (both
  mocked, the shared server untouched), the probe asserts the line is
  posted exactly twice and the box ends empty — without the 409 branch
  the old box-only check would accept the lost line as a success.
  Harness caveat found while pinning it: once the PWA's service worker
  controls a page, webkit answers the page's fetches through the worker
  and neither `page.route` nor `context.route` intercepts them (zero
  hits, real host reply; Chromium intercepts either way) — that spec
  runs `serviceWorkers: 'block'` for exactly this reason. Any future
  webkit route-interception probe must do the same or it will mock
  nothing while appearing to watch everything. The page-problems
  watcher carries the matching carve-out (`POST 409 /api/chat/send`
  in `KNOWN`, `web_ui/e2e/support/fixtures.ts`): once the harness
  resends as prescribed, the refusal itself is the endpoint's normal
  answer and must not count as page damage — a send refused on every
  attempt still fails loudly from `sendLine` with the host's reason.
- **`web_ui/e2e/journeys.spec.ts` Director Mode journey: the whisper won't
  clear.** Phone WebKit only: after "Clear the whisper to Porch Tester"
  the whisper note stays (expected 0, got 1), and the trace has no `POST
  /api/chat/director/whisper`. The tap missed. `/whisper` updates the host
  twice: the pinned note first, then the cast banner line ("Only Porch
  Tester knows this now."). Each lands on its own refresh. On a phone the
  new banner is one line where the old one ("This is a group now…") was
  two, so the strip moved up 15 px between Playwright's stable check and
  the tap, and the tap landed below the ✕. Desktop Chromium keeps both
  banners on one line, so nothing moves. Fixed: the journey waits for the
  banner line before it taps. Seen on Rawhide a9eea396 (run 40403232144);
  the "step out of a scene…" failure in the same run was this one, carried
  into the serial group's retry.
- **`test/services/auth_service_test.dart` TOTP enrolment**: a 30 s limit
  under a loaded runner; passes alone.
- **`test/services/chat/start_fresh_chat_test.dart` "an empty persona id
  leaves the active persona alone"**: `UNIQUE constraint failed:
  personas.id` once under `--concurrency=4`; a test-isolation slip in that
  file.
- **`Update Goldens` dispatch, web screenshot job: `chat-transcript-
  desktop-chromium.png` comes back structurally different from its committed
  baseline** — a render race in the transcript area the existing masks do not
  cover. Observed in dispatch runs 47694477442 and 47701023291 (two
  consecutive dispatches); the comparison jobs stay green on the same commit,
  so this only bites when someone trusts the regenerated PNG. Rule: never
  commit web PNGs from a single dispatch without comparing them against a
  control run; the widget-goldens artifact (`updated-goldens`) is unaffected
  and is the one batch PRs commit.
- **`web_ui/e2e/journeys.spec.ts` creator-interview journey ("the
  creator's Interview card switches off…"), desktop-chromium**: fails at
  teardown with `page problems while the test ran` carrying one attached
  problem, `HTTP 404 from GET /api/chargen/review`, while every assertion
  of the journey itself passed — the Review card rendered its content. The
  route 404s when the facade cannot find the card (`cardByDbId`), so an
  early Review probe most likely raced the library seeing the character
  the journey had just saved; whatever rendered the card found it. Seen
  during the v1.7.2 freeze at `dc51a79cf` (run 47748347424, the #809 tip,
  which touched a different journey in the same file); re-ran green on the
  same commit and PR #812 passed both projects. How to tell: a lone
  chargen/review 404 attached to green assertions. Would fix: let the
  journey `allowHttp` that 404 the way it already allows the
  `/api/image/studio/ready` 500, or retry the probe until the card
  resolves.

## Workflow concurrency (draft → ready race)

- **A `ready_for_review` run cancelled ~2 s in by a `synchronize` run whose
  payload snapshotted `draft: true`, and the survivor skips every heavy job.**
  Pushing a commit to a draft PR and immediately marking it ready can lose
  the `ci.yml` concurrency race (`cancel-in-progress: true`): the ready run
  starts, then the synchronize run — queued with the older payload that still
  says the PR is a draft — lands and cancels it. The surviving synchronize
  run reads `pr.draft == true` and skips golden, E2E and the test shards, so
  the PR looks ready-for-review with no heavy checks running and nothing
  red. Observed on PR #807: ready run 47706229574 cancelled by synchronize
  run 47706229881. Fix: `gh pr ready --undo` then `gh pr ready` re-fires
  `ready_for_review` on the same head; its `changes` job reuses the passed
  shards and runs the heavy jobs. A ready PR whose run shows the heavy jobs
  skipped is this race until proven otherwise — re-fire the ready event, do
  not re-run individual jobs.

## Not flakes, though they look like one

- **"Guard protected paths" red on a PR that edits an existing test, a
  golden, a baseline or `.github/`**: it is asking for the
  `approved-test-change` label, which a maintainer applies after reading
  the change. A promotion candidate (`release/promote-*`) is exempt.
- **Dependabot alerts that stay listed after the fix merged to Rawhide**:
  they are computed against `main` and clear on the next promotion.
