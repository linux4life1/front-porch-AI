# Aero theme visual evidence

Source under test: `1b42034c189c0cb6c28c917c50668e05de4a87ec`.
Pinned Ubuntu 24.04 golden workflow: [run 52391554120](https://github.com/linux4life1/front-porch-AI/actions/runs/52391554120).

Library and web folder proof screenshots were refreshed after integrating the Search chats toolbar at `d5e10463c7755af0e8bfe7a2b4edbf94d84a1bee`, using pinned [run 52402337950](https://github.com/linux4life1/front-porch-AI/actions/runs/52402337950). Remaining proofs retain the original render.

- **Native**: Flutter golden harness renders real production library grid, sidebar, appearance picker, chat header/message bubbles and WarmDialog with synthetic data, in both modes. These are production-widget fixtures, not screenshots of a live OS desktop window. The old Porch before-images were captured in the same harness.
- **Web**: actual seeded host app in Chromium at desktop and phone viewports. Aero library and chat light/dark, selected picker wide/phone, folder prompt wide/phone, and Porch library before are original unmasked browser captures. The two explicitly named `before-masked` images are pre-existing Rawhide Playwright goldens included only for comparison.
- No chat history or personal character data was used. No generated mockups. The screenshot files are direct copies of CI outputs, except the two existing before-image goldens as cited above.

The modal, rail, card and composer use optional translucent glass; the static city has no animated Flame layer, rain or new atmosphere setting. Old themes, chat ambient options and explicit user-selected chat colours stay independent.
