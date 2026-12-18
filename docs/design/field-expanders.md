# Field expanders — approved first release

## Scope

This release adds one consistent expander to 13 named desktop/web field pairs. It also gives the World editor's **Description (place prose)** its first expander on both platforms. All other expanders and `MacroField` callers retain their existing behaviour until a later round is separately approved.

## Shared behaviour

- Eligible fields show an expander at the trailing edge of the label row, named and tooltipped **"Expand <visible field label>"**.
- The expander opens a full-page editor with **Cancel** and **Apply**.
- Opening snapshots the current form draft, including unsaved inline edits. The editor changes only a working copy. **Cancel**, **Escape** and the platform back action discard it; clicking the backdrop does not close it.
- **Apply** commits the draft to the form as one normal edit and does not save. The field's existing form **Save** is still the persistence step.
- Unchanged Apply is a no-op. Applying an empty value is a valid edit distinct from Cancel.
- Existing limits, validation, helper text, hints and macro highlighting are preserved. Character/group fields keep macro highlighting; World description is plain prose.

Character/group desktop adopt `ExpandableTextField` and `showExpandedTextEditor` in `lib/ui/widgets/`. Web adopts `ExpandableTextField`, `DraftTextEditor` and `HighlightedTextArea` in `web_ui/src/components/`. The legacy live-edit `MacroField` and desktop `styledField(expandable: true)` paths remain for out-of-scope callers.

## Field register

| # | Screen | Backing field | Visible label(s) | Desktop source | Web source |
|---|---|---|---|---|---|
| 1 | Character edit (also group-member edit) | `description` | Description / Role (bot) / Scene notes (scenario) | `lib/ui/pages/edit_character_page/edit_character_details_tab.dart` | `web_ui/src/pages/CharacterEditPage.tsx` |
| 2 | Character edit | `personality` | Personality / Narration style (scenario) | `lib/ui/pages/edit_character_page/edit_character_details_tab.dart` | `web_ui/src/pages/CharacterEditPage.tsx` |
| 3 | Character edit | `scenario` | Scenario / Scope (bot) / Setting (scenario) | `lib/ui/pages/edit_character_page/edit_character_details_tab.dart` | `web_ui/src/pages/CharacterEditPage.tsx` |
| 4 | Character edit | `firstMessage` | Opening Message / Opening message | `lib/ui/pages/edit_character_page/edit_character_dialogue_tab.dart` | `web_ui/src/pages/CharacterEditPage.tsx` |
| 5 | Character edit | `mesExample` | Example Conversations / Reply examples | `lib/ui/pages/edit_character_page/edit_character_dialogue_tab.dart` | `web_ui/src/pages/CharacterEditPage.tsx` |
| 6 | Character edit | `systemPrompt` | System Prompt | `lib/ui/pages/edit_character_page/edit_character_details_tab.dart` | `web_ui/src/pages/CharacterEditPage.tsx` |
| 7 | Character edit | `postHistoryInstructions` | Post-History Instructions | `lib/ui/pages/edit_character_page/edit_character_details_tab.dart` | `web_ui/src/pages/CharacterEditPage.tsx` |
| 8 | Group edit | `personality` | Personality | `lib/ui/pages/edit_group/edit_group_prompt_cards.dart` | `web_ui/src/pages/GroupEditPage.tsx` |
| 9 | Group edit | `scenario` | Scenario | `lib/ui/pages/edit_group/edit_group_prompt_cards.dart` | `web_ui/src/pages/GroupEditPage.tsx` |
| 10 | Group edit | `systemPrompt` | System Prompt | `lib/ui/pages/edit_group/edit_group_prompt_cards.dart` | `web_ui/src/pages/GroupEditPage.tsx` |
| 11 | Group edit | `postHistoryInstructions` | Post-History Instructions | `lib/ui/pages/edit_group/edit_group_prompt_cards.dart` | `web_ui/src/pages/GroupEditPage.tsx` |
| 12 | Group edit | `firstMessage` | Opening Message | `lib/ui/pages/edit_group/edit_group_dialogue_tab.dart` | `web_ui/src/pages/GroupEditPage.tsx` |
| 13 | World edit | World `description` (place prose) | Description (place prose) | `lib/ui/pages/world_management/world_basics_section.dart` | `web_ui/src/pages/WorldsPage.tsx` |

The pairing is by backing field. Editor titles and expander names use the label currently shown for that card type.

## Deliberately out of scope

- Character and group alternate greetings. Character alternate greetings remain a desktop/web parity gap (desktop has an expander, web does not); group alternate greetings have no expander on either platform. Both are follow-ups.
- Other desktop expander callers (creator cards, persona forms, lorebook dialog).
- Other web `MacroField` callers (AI character helper/review cards, profile and greeting cards, lore entries). They keep their Done/live-edit/autosave behaviour.
- Autosave and asynchronous AI-rewrite conflict handling. No autosaving or rewrite-capable field is in this release.
- Journal/Growth, community, story, settings/prompts, images, persona and lorebook coverage. These require a separate evidence-based scope decision.

## Verification

- Desktop widget tests: `test/ui/expandable_text_field_test.dart`.
- Web component tests: `web_ui/src/components/ExpandableTextField.test.tsx`.
- Golden coverage is recorded in `test/golden/COVERAGE.md` and the widget golden in `test/golden/widget/field_expander_golden_test.dart`.
- Behavior screenshots belong in the implementing PR body for desktop, web wide and web phone under light, dark and a non-Porch theme.
