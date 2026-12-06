# Golden tests

This directory holds the **pixel golden** tier: rendered-pixel snapshots of
curated UI surfaces that fail loudly when the UI drifts. There is exactly one
kind — the text/JSON logic-golden tier was purged in #788's redesign ahead of
the rebuild and did not return (deterministic logic belongs in unit tests;
pixels belong here).

| What it captures | Stored as | Runs on |
|------------------|-----------|---------|
| Rendered pixels of curated surfaces, real production theme, light + dark (+ non-Porch themes on the theme-matrix surfaces) | `widget/_goldens/<group>/<name>.<light\|dark>.png` (extras: `<name>.<themeId>.<light\|dark>.png`) | Linux / CI only (tagged `golden`, gated `@TestOn('linux')`) |

## The system as it stands (rebuilt 2026-12-06)

- **Harness**: `support/golden_app.dart` — `pumpGolden` / `expectThemedGoldens`
  pump every surface through the REAL app theme (`AppTheme.build`, the same
  call the app makes) with the committed Inter TTFs, at a fixed physical
  surface and `devicePixelRatio: 1.0`. `themes:` adds non-Porch pairs
  (e.g. Midnight dark); the default pair stays Porch light + dark so baseline
  filenames keep their historical `<name>.<mode>.png` shape.
- **Fonts**: `../flutter_test_config.dart` disables `google_fonts` runtime
  fetching and loads the committed Roboto/Fraunces (test-only families) plus
  **Inter** from `assets/fonts/inter/` — the goldens lock production
  typography, not Ahem boxes.
- **Image determinism**: `pumpGolden` precaches every mounted `Image` before
  capture (`pumpAndSettle` does not await real decode frames); keep that.
- **Curated, not exhaustive**: surfaces are chosen deliberately (the ledger is
  [COVERAGE.md](COVERAGE.md)); the full 14–18-suite batch waits on
  maintainer sign-off of that list.
- **CI**: the `Widget Golden Tests` job in `.github/workflows/ci.yml` runs
  `flutter test --concurrency=4 --reporter expanded --tags golden test/golden`
  on **ubuntu-24.04**, path-scoped to UI changes via the `changes` job's
  `golden` output. On failure it uploads `test/golden` (the `.fail.png` /
  `.diff.png` files `matchesGoldenFile` writes next to the baselines).

## Authoring rule: the pinned image

Pixel goldens are render-sensitive: anti-aliasing differs between runner
images, and the pre-#788 baselines were orphaned exactly that way (authored on
ubuntu-latest, which rolled 24.04 → 26.04 on 2026-11-14). Baselines are
authored **only** on the pinned ubuntu-24.04 image — CI's `Update Goldens`
workflow or `scripts/ci-local.sh update-goldens` (the same image,
`fpai-golden:3.47.7`) — never on a dev machine. `@TestOn('linux')` makes the
suite auto-skip on macOS/Windows, where a local run compiles but cannot
produce valid bytes.

## Running

```bash
# The pixel suite (Linux / CI only; skips elsewhere):
flutter test --concurrency=4 --tags golden test/golden

# CI parity inside the pinned Docker image:
scripts/ci-local.sh golden

# The rest of the repo, excluding the pixel suite:
flutter test --concurrency=4 --exclude-tags golden
```

## Updating goldens (after an *intentional* change)

A golden diff is a behavior change. **Never blind-update** — regenerate on the
pinned image, then review the `git diff` and justify it in the PR.

```bash
# Regenerate on the pinned image and rsync the PNGs back into the tree:
scripts/ci-local.sh update-goldens

# Or let CI do it (never pushes): dispatch the workflow, download the
# `updated-goldens` artifact, drop the PNGs in place, commit.
gh workflow run update-goldens.yml --ref <your-branch>
```

The baselines live under `test/golden/**/_goldens/`, so test-integrity guards
every modification behind the maintainer's `approved-test-change` label.

## Quality-guard compliance (mandatory for every golden body)

The test-quality census (`test/quality/`) resolves assertions made through
**in-file** helpers only. `expectThemedGoldens` lives in this directory's
harness file, so the census cannot see it and counts a golden call as **zero**
assertions. A golden test body whose only assertion is `expectThemedGoldens(…)`
fails rule Z (hard fail, no baseline). Every golden body therefore carries its
own direct matcher(s) proving the surface rendered — e.g.
`expect(find.byType(TheSurface), findsOneWidget)` plus a content `find.text`
— in addition to the golden call. Every suite file also registers ≥2 test
bodies (rule G). See `test/quality/test_quality_census_test.dart`.

## Layout

```
test/golden/
  README.md                  # this file
  COVERAGE.md                # the curated surface ledger (what's covered / proposed)
  support/golden_app.dart    # widget harness (pumpGolden / expectThemedGoldens / themes:)
  support/fakes*.dart        # service doubles for provider-backed goldens
  support/creator_test_support.dart  # path_provider mock + makeGoldenStorage
  fonts/                     # committed Roboto/Fraunces (test-only families)
  widget/                    # widget golden suites + widget/_goldens/<group>/*.png
```

The orphaned pre-#788 PNG baselines are gone: the 166 the rebuilt suite does
not re-cover (including the whole `stoop_comments/_goldens/` tree, whose suite
#788 deleted) were removed once all 18 curated surfaces landed. The 183 PNGs
under `widget/_goldens/` are exactly what the 16 suite files in `widget/`
write — that ledger ([COVERAGE.md](COVERAGE.md)) is the contract.