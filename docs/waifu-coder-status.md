# Waifu Coder feature tracker

Desktop work on [draft PR #842](https://github.com/linux4life1/front-porch-AI/pull/842). Implemented means available on this branch. Release and platform testing are separate.

## Available now

| Feature | How to use it | Current limit |
| --- | --- | --- |
| Projects | Start or resume a folder from Waifu Coder. | Desktop only. |
| Team chat | Invite library characters, then select who replies next. | One speaker at a time. The team shares one OpenCode session and project permissions. |
| Board | Create a task, choose its owner and drag it through Backlog, In progress, Review and Done. | Lane changes track status. They never dispatch coding work. |
| Handoff | Click the speech bubble on a task. Review the draft and press Send. | The draft goes to the owner. Existing drafts are protected. |
| Character voice | Choose Focus, Pair or Chatty under the roster. | Chatty can show up to three short remarks per turn from read, edit and write calls. Wording and timing depend on the model. |
| Coding | Select Plan, Build or Yolo and choose the folder boundary. | The team shares the mode and file access. Review permissions before granting broader access. |
| Review | Expand the tool log and inspect the latest change preview. | The preview is clipped and belongs to the latest turn. Selecting a card does not load a separate diff. |
| Context | Click the header meter for percentage or token counts. Hover for exact numbers. | The latest model step determines usage. Estimates use ≈. Fold older turns near the context limit. |
| Appearance | Adjust the sky, glass and Flame rain in Atmosphere. | Narrow chat windows combine the two sidebars. |
| Model | Open Shared model in the top bar. | App-wide settings. Changing speakers keeps the current model loaded. |

## Verified on Linux

With a local 27B model on KoboldCpp, Clover spoke before the read and edit approvals, implemented a duration formatter and passed 14 independent checks. After reopening the project, a Board task went to Luna in the same session. Luna correctly explained the 3,601-second edge case without modifying the file. The task retained its owner and Done status after reloading.

The characters took turns under user control. Luna’s answer was technically correct but sounded generic. Consistent character voice across models is still a work in progress.

[View the saved conversation](screenshots/waifu-coder/dual-coop-dark.png) · [View the board](screenshots/waifu-coder/dual-board-dark.png)

## Still to verify

- Live question dialogs and undo/redo on a disposable project.
- Windows and macOS behavior, including paths and startup.
- More models and character cards, especially during longer tasks.

## Proposed work

- **Team banter.** Let a teammate respond to a finding or review request, with a limit on interruptions and an off switch.
- **Friendship and rivalry.** Decide whether relationships belong to the project or the character library before storing any state. No relationship scores currently affect coding.
- **Review workflows.** Add per-task conversation history, full diffs and an explicit reviewer handoff.
- **Model routing.** Keep one shared model by default. For different local models, schedule switches between turns, wait for readiness and recover from a failed load. Budget for reload time and loss of the previous prompt cache. Independent servers would need separate resource budgets.
- **Roster management.** Add roles, removal and reassignment without losing historical attribution.
