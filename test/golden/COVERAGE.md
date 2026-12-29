# Golden coverage ledger (curated)

The T2 surface list for the rebuilt pixel golden system. **This list awaits
maintainer sign-off before the batch PRs spend render time** — the pilot row
landed first to prove the harness; the rest are proposals extracted from the
pre-#788 ledger's ✅ rows (`git show 79edc4390~1:test/golden/widget/COVERAGE.md`).

Status: 🔶 in progress (pilot) · ⬜ proposed (awaiting sign-off) · ✅ covered
(flip when the suite lands with CI-authored baselines).

Every surface renders through `expectThemedGoldens` (real production theme,
committed Inter TTFs, fixed surface, light + dark). Baselines are authored on
the pinned ubuntu-24.04 image only. Every body carries direct matchers per the
quality-guard rule in README.md.

## Infrastructure (landed with the pilot, 2026-12-06)

- ✅ `support/golden_app.dart` — `pumpGolden` / `expectThemedGoldens` on the
  REAL `AppTheme.build` (palettes + Inter + corners), `themes:` parameter,
  fixed physical surface, `devicePixelRatio: 1.0`, image precache.
- ✅ `flutter_test_config.dart` — google_fonts fetch disabled; Roboto/Fraunces
  (test-only) + **Inter** (production typography) loaded from committed TTFs.
- ✅ `Widget Golden Tests` CI job (ci.yml, ubuntu-24.04, path-scoped on the
  `changes` job's `golden` output, failure-diff artifact upload).
- ✅ `Update Goldens` workflow (dispatch or `[update-goldens]` sentinel;
  regenerates, uploads changed PNGs, never pushes).
- ✅ `scripts/ci-local.sh golden | update-goldens | all` modes, byte-identical
  to the CI commands.

## T2 surface list (proposed — maintainer sign-off pending)

| # | Surface | Pre-#788 coverage | Theme matrix | Status |
|---|---------|-------------------|--------------|--------|
| 1 | One-UI sidebar parity: Character State 1:1 baseline + group member (all on / Realism off / Needs off) + Group Dynamics | ✅ (real ChatService, in-memory DB) | porch l+d; **midnight dark demo on Group Dynamics** | 🔶 pilot (this PR) |
| 2 | Chat sidebar sections: scene-time, author-note, summary, nsfw, chaos, lorebook, objective, realism | ✅ (FakeChatService) | — | ✅ T2 batch A (`sidebar_sections_golden_test.dart`: time-strip evening/dawn, author's note on/off, summary, chaos, lorebook, objectives; nsfw/realism strips live in Character State = row 1) — 16 baselines (8 bodies × porch l+d) |
| 3 | Navigation sidebar (`lib/ui/widgets/sidebar.dart`: Home/Settings selected, update badge) | ✅ | midnight dark + highContrast l+d | ✅ T2 batch A (`sidebar_nav_golden_test.dart`: home, settings, update badge) — 15 baselines (3 bodies × 5 themes) |
| 4 | Home character grid (empty library + 3-character grid) | ✅ | midnight dark + highContrast l+d | ✅ T2 batch A (`home_grid_golden_test.dart`: empty + 3-character grid) — 10 baselines (2 bodies × 5 themes) |
| 5 | Chat bubbles (user, AI plain, AI + realism chips) | ✅ | midnight dark + highContrast l+d | ✅ T2 batch A (`chat_bubbles_golden_test.dart`: user, AI plain, AI + realism chips) — 15 baselines (3 bodies × 5 themes) |
| 6 | Chat overlays: generation-status bar, objective-check overlay, realism-processing overlay | ✅ | — | ✅ T2 batch B (`chat_overlays_golden_test.dart`: status bar idle / generating / prefilling, objective check, realism eval / greeting / verifying) — 14 baselines (7 bodies × porch l+d) |
| 7 | Creator wizard steps (all 7 steps; `childBuilder` + `afterPump` navigation) | ✅ | — | ✅ T2 batch B (`creator_wizard_steps_golden_test.dart`: mode select, quick config, realism, review, greetings at rest / writing, profile at rest / writing, outfit hint, profile hint, review rewrite row) — 22 baselines (11 bodies × porch l+d) |
| 8 | Settings tabs: general, appearance, generation (wide 1440 + phone 400) | ✅ | appearance tab: midnight dark + highContrast l+d | ✅ T2 batch B (`settings_tabs_golden_test.dart`: general / generation / appearance × wide + phone) — 18 baselines (general + generation 2 bodies × porch l+d each, appearance 2 bodies × 5 themes) |
| 9 | Dialog: chat settings | ✅ | midnight dark + highContrast l+d | ✅ T2 batch C (`chat_settings_dialog_golden_test.dart`: local backend defaults, openRouter remote branch) — 10 baselines (2 bodies × 5-theme matrix) |
| 10 | Dialog: UI settings | ✅ | — | ✅ T2 batch C (`settings_dialogs_golden_test.dart`: global defaults, fantasy chat theme active) — 4 baselines (2 bodies × porch l+d) |
| 11 | Dialog: background settings | ✅ | — | ✅ T2 batch C (`settings_dialogs_golden_test.dart`: "none" background selected) — 2 baselines (1 body × porch l+d) |
| 12 | Dialog: model settings (remote backend branch) | ✅ | — | ✅ T2 batch C (`settings_dialogs_golden_test.dart`: openRouter remote settings) — 2 baselines (1 body × porch l+d) |
| 13 | Dialog: update prompt | ✅ | — | ✅ T2 batch C (`update_dialog_golden_test.dart`: prompt stage, downloading stage) — 4 baselines (2 bodies × porch l+d) |
| 14 | Dialog: tags | ✅ | — | ✅ T2 batch C (`tags_dialog_golden_test.dart`: character with tags, without tags) — 4 baselines (2 bodies × porch l+d) |
| 15 | Leaf widgets I: needs bar/grid, fixation chip, realism progress row | ✅ | — | ✅ T2 batch D (`leaf_widgets_i_golden_test.dart`: needs bar healthy/critical/mini, needs grid full 7-need set, fixation chip compact/expanded with lifespan, realism progress bond "Close"/trust negative) — 16 baselines (8 bodies × porch l+d) |
| 16 | Leaf widgets II: realism/needs form sections, slider-with-input, styled dropdown, nsfw toggle | ✅ | — | ✅ T2 batch D (`leaf_widgets_ii_golden_test.dart`: realism form enabled, needs form with all baselines, slider mid-range float, dropdown three options, nsfw toggle off/on) — 12 baselines (6 bodies × porch l+d) |
| 17 | Model manager page (My Models tab, empty local list) | ✅ | — | ✅ T2 batch D (`model_manager_golden_test.dart`: empty local list + seeded Q4_K_M 8B model) — 4 baselines (2 bodies × porch l+d) |
| 18 | World management page (empty state) | ✅ | — | ✅ T2 batch D (`world_management_golden_test.dart`: empty world list + seeded place world with lorebook entry) — 4 baselines (2 bodies × porch l+d) |
| 19 | Field expander: shared inline field + open full-page editor | new in field-expander release 1 | porch l+d; **midnight dark; high contrast l+d** | ✅ `field_expander_golden_test.dart`: inline + open editor — 10 baselines (2 bodies × porch l+d + midnight dark + high contrast l+d) |
| 20 | Saved chat archive search dialog: initial scope + populated character and group results | new (#838) | porch l+d; midnight dark | ✅ `archive_search_dialog_golden_test.dart` — 6 pinned CI baselines (initial/results × porch l+d + midnight dark; run 52383050482) |

20 surfaces; the plan's 14–18 window plus the approved field-expander and saved archive search surfaces. Rows 9–14 are the "4–6 key dialogs"
spread across two batch PRs if render time is a concern.

## Theme matrix (the non-Porch rule, in pixels)

CLAUDE.md: "Check new UI under a non-Porch theme before calling it done." The
harness enforces it on the five surfaces the plan names — home grid (#4), chat
bubbles (#5), settings appearance tab (#8), navigation sidebar (#3) and one
dialog (#9, chat settings): each additionally captures **Midnight dark** and
**High Contrast light + dark** via `themes:`, filenames
`<name>.midnight.dark.png`, `<name>.high_contrast.light.png`,
`<name>.high_contrast.dark.png`. The pilot demonstrates the mechanism on
Group Dynamics (row 1) with Midnight dark.

## Known gaps carried over from the old ledger (not proposed yet)

- Memory sidebar section + `rag_setup_dialog.dart` — need an
  `EmbeddingSidecar` double.
- Full chat page golden — needs `FakeExpressionClassifierService` + a seeded
  `ChatService` message list; component-by-component (row 5) is the route.
- Image studio surfaces; remaining settings tabs (voice-media, backend);
  `lib/ui/layout/main_layout.dart`.
- 🚫 not pumpable (private widgets / real platform channels in initState):
  `_hoverable_card.dart`, `kcpps_selector.dart`, `rocm_guidance_dialog.dart`,
  `lorebook_entry_dialog.dart`, `data_bank_dialog.dart`,
  `database_cleanup_dialog.dart`.
## Character voice creation

- Shared model-download status and controls in Harbor light and dark, including cancel during download and retry after failed verification. Covered by `widget/voice_creator_model_download_golden_test.dart`.

### Optional Aero chrome
The ninth theme shares native palette, static skyline geometry, pane and action gradients with WebUI. The production library rail/grid (Porch before, Aero after, both modes), gallery picker and chat header/tag dialog have targeted native fixtures in `aero_theme_golden_test.dart`. Real host-wide picker, library and chat at wide and phone sizes in both modes are covered in the WebUI visual suite. Existing themes stay flat; ambient scene choices remain independent.

### Optional Aqua chrome
The tenth theme shares opaque native-derived pearl/graphite gradients, original static pinstripes and jewel action controls with WebUI. Targeted Aqua production library, picker, chat header/message bubbles and WarmDialog fixtures live in `aqua_theme_golden_test.dart`. The independent Aqua addition in `web_ui/e2e/visual/visual.spec.ts` exercises the real host picker/reload, library/chat light and dark, folder prompt and narrow picker, including actual computed bubble ink and static CSS texture. Old Aero remains ninth, unchanged except the adjacent new gallery card.

### Optional Oxygen chrome
The eleventh theme shares opaque satin gradients, focus and recessed controls with WebUI. New Oxygen production library, picker, chat header/message bubbles, folder dialog and full actual canvas-stop weather contrast matrix are covered by `oxygen_theme_golden_test.dart`. Independent real-host Oxygen visual case exercises persisted picker, wide/phone library and chat both modes, native-derived bubble ink, compact focus and no repeated texture or backdrop blur. Earlier Aero and Aqua remain ninth and tenth.
