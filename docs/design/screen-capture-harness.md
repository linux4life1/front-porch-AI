# Screen-capture harness (desktop)

A local camera for PR screenshots: boot the real app against a throwaway
sandbox and a fake backend, frame the screen you changed, and get a PNG plus a
captures index you can paste into `## Screenshots`.

It is **not** a golden suite, **not** CI coverage, and **not** an assertion
library. The harness lives in `integration_test/support/`, the E2E carve-out
that holds no `expect()`; the calling test owns any assertion.

## Quick start

Write a scratch test next to the other integration tests (do not commit it),
run it on Windows, and copy the shots you want into the PR:

```dart
// integration_test/capture_my_change_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:front_porch_ai/ui/layout/main_layout.dart';
import 'package:front_porch_ai/ui/pages/home/widgets/home_mode_toggle.dart';

import 'support/capture_harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('capture: my change', (tester) async {
    final h = await CaptureHarness.boot(tester);

    // Wait for something the screen owns, not for a fixed sleep.
    await h.waitFor(find.byType(MainLayout));
    await h.shot('home', caption: 'The library, seeded');

    // A region: the finder's rect plus padding. The home screen has no
    // AppBar; its header is the Chats / Porch Stories / Waifu Coder toggle.
    await h.shot(
      'home-header',
      of: find.byType(HomeModeToggle),
      padding: const EdgeInsets.all(8),
    );
  });
}
```

```powershell
# Optional: keep captures somewhere else instead of build\fpai_captures.
$env:FPAI_CAPTURE_DIR = "$env:TEMP\fpai_shots"

flutter test integration_test/capture_my_change_test.dart -d windows
```

The run prints `[capture] writing PNGs to <dir>` at boot and one line per
shot, with the file path and pixel size.

## Where the files go

Resolution order:

1. `captureDir:` on `CaptureHarness.boot`
2. `FPAI_CAPTURE_DIR`
3. `build/fpai_captures` in the project checkout (found from the package
   location, so it does not depend on the working directory)

`FPAI_CAPTURE_DIR` matches the `FPAI_` convention the E2E suite already uses
(`FPAI_SWEEP_LIST`). The resolved directory is created at boot and printed, so
you never have to guess. `build/` is ignored by git, so the default output
never shows up as files to commit. `captures.md` in that directory is truncated
per run and appended per shot. At the start of a run, the PNGs that the
previous run listed in `captures.md` are deleted, so old screenshots do not
linger; any other file in the directory is left alone:

```markdown
## home

![home](home.png)

The library, seeded
```

PNGs are scratch. Commit only the shots a PR needs, under
`docs/screenshots/<topic>/`, and force-add them because the repository ignores
`*.png`:

```powershell
git add -f docs/screenshots/group-away-on-chip/desktop_leaf_away.png
```

Use seeded or synthetic data only - never the real installation's chats,
characters or names.

## API

| Member | What it does |
| --- | --- |
| `CaptureHarness.boot(tester, {...})` | Sandbox + fake backend + `app.main`, waits for `MainLayout`, places the window, registers teardown. Cleanup is registered as soon as the sandbox exists, so a boot that fails partway still cleans up. |
| `boot(captureDir:)` | Per-suite output directory, overriding the env var. |
| `boot(windowSize:)` | Fixed logical window (reproducible frames). Without it the window goes full screen, best effort. |
| `boot(prefs:)` | Merged over the capture defaults (realism, Needs and passage of time on; update check and LLMerta import off; fake OpenAI-compatible backend). |
| `boot(replyPieces:)` | The fake backend's streamed chat reply. |
| `boot(guardPort:)` | Refuses to run while 127.0.0.1:5001 answers, so a real KoboldCpp can never be treated as a zombie. On by default. |
| `h.shot(name, {...})` | Full window, or `of:` a finder (+ `padding`), at `pixelRatio` (default 1.0). Writes the PNG and manifest entry, returns the `File`. |
| `h.waitFor(finder)` / `h.waitGone(finder)` | Real-async pumps with a deadline and a precise failure message. |
| `h.settle([duration])` | Pump for an animation with no findable end state. |
| `h.frame(finder)` | `ensureVisible` + settle; a no-op for widgets outside a scrollable. |
| `h.scrollUntilMounted(target, dragFrom: ...)` | Drags until a lazily built widget exists (sidebar sections, long lists), then settles. |
| `h.close()` | Stops the fake server and drops the sandbox. Registered as a teardown; safe to call twice. |
| `h.db`, `h.groupRepository`, `h.storage`, `h.context` | Provider handles for seeding and navigation. |

## Framing recipes

**Lazy sidebar sections.** A section body is not built until it scrolls into
view, and `ensureVisible` cannot reach a widget that does not exist:

```dart
await h.scrollUntilMounted(
  find.byType(TimeStrip),
  dragFrom: find.text('Director'),
);
await h.frame(find.byType(TimeLeaf));
await h.shot('leaf', of: find.byType(TimeLeaf));
```

Pick a drag handle inside the pane you mean (`dragFrom`); the default gesture
lands on the first scrollable, which is usually the message list.

**Dialogs.** Pump until the trigger is gone before the next tap - a closing
dialog keeps its buttons mounted through the exit animation and absorbs taps:

```dart
await h.waitGone(find.text('Edit group'));
await h.waitFor(find.text('Save'));
```

**Stable comparisons.** Pass `windowSize: const Size(1280, 800)` so repeated
captures frame identically; full screen is clamped by the OS work area and
varies with the taskbar and display.

## Why these behaviours are baked in

- `fullyLive` frames: the live app keeps animations and async work running;
  `pumpAndSettle` would never settle.
- The hit-test error filter: a physical mouse over the test window trips a
  framework bookkeeping assert that is noise for a capture run.
- Window placement is best effort: `window_manager` can throw or clamp under a
  virtual display, and a capture must not fail for it.
- The port-5001 probe: the app's zombie cleanup can kill a real backend it did
  not spawn. Captures must never risk the operator's server.
- The rect is clamped to the window; an off-screen finder fails instead of
  writing a blank PNG.

## Limits

- Desktop only. Web screenshots are Playwright's job (`web_ui/e2e/`).
- Captures are evidence for a PR, not a gate. Nothing here runs in CI: a
  committed `integration_test/*_test.dart` would run on three platforms, so
  keep capture tests scratch.
- The harness asserts nothing. `integration_test/support/` is the harness
  carve-out; `fail()` with a reason is the only way it reports a problem.
