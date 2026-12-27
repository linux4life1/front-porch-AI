# Waifu Coder feature tracker

This page describes [draft PR #842](https://github.com/linux4life1/front-porch-AI/pull/842), which targets Rawhide. Waifu Coder is permanently desktop-only. Linux live checks and a maintainer macOS run preceded the scoped approval changes.

## In this draft

| Area | Available now | Current limits |
| --- | --- | --- |
| Projects and setup | Start or resume a folder in the Aero workspace. Choose a library character and review the project’s access settings before starting. | Windows startup and path handling still need verification. |
| Context meter | Click the meter to switch between a percentage and tokens used out of the context limit. Hover for exact numbers. | Usage follows the latest model step. Estimates are marked with ≈. |
| Coding and review | Managed OpenCode runs in Plan, Build or Yolo. The workspace shows permissions, questions, tool calls and the latest change preview. Compact, undo and redo are available. | The compact preview covers the latest turn. Open **Full diff** to inspect the captured patch. |
| Board and team chat | Invite library characters. Assign cards, move them between lanes, draft a message to the owner or pick a reviewer for a card in Review. Press Send to start a turn. | The roster takes turns in one OpenCode session, with the same project permissions. Lane changes track status. |
| Team management | Open **Model Settings** with `/model` and select a teammate. Assign a role or remove the member and transfer their cards. | The last teammate stays. Roles guide responses without changing permissions. |
| Coding models | Use the shared model, a local GGUF or a saved OpenAI-compatible backend in **Model Settings**. | Local overrides require managed KoboldCpp. Banter and project learning use the shared model. |
| Character voice and team banter | Focus, Pair and Chatty set how much the speaker talks while working. Chatty supports short comments during tool calls and occasional teammate asides after a conversation, edit or handoff. | Exact delivery depends on the model. A background aside waits for idle time and can be cancelled by new work. |
| Friendship, respect and rivalry | Set friendship and playful rivalry in each direction. Closing a completed review earns friendship and respect, advances enabled rivalries and saves a shared milestone. Pin an aside to save it as a running joke. | Two to four full characters per tracked team. Lite characters sit out. Credit is once per card, and the project keeps the most recent 24 shared memories. |
| Task review history | Open **Task history** from a Board card. Switch between Conversation and Changes, select a work or review turn, and open a file for its full patch. | Captures new turns sent with a Board task heading. The team still shares one OpenCode session. |
| Project memory | Add or edit lessons and recall relevant ones on later turns. **Learn automatically** is optional and uses a separate tool-free extraction after the coding turn. | Off by default. This is local project memory inspired by Hindsight. Extraction uses the shared model, which may be remote, and can return incorrect notes. |
| Practice and commands | Select **Take the tour** on the Waifu Coder home screen before opening a project. Use `/help` in a sit-down for the 17 workspace commands. | Practice uses the project wizard and workspace with a simulated OpenCode session. Only the practice checkpoint persists. |

## Team banter and relationships are implemented

Chatty supports live teammate asides, and Team Dynamics supports manual and earned friendship, earned respect, evolving friendly rivalry, shared milestones and pinned running jokes. Model delivery varies. These features are part of this branch.

## Clock workshop

Choose **Take the tour** beside the Waifu Coder heading, with or without saved projects. Choose **New project**, open **clock-workshop**, select **Use this folder** and pick a coworker. Review access and mode on the Start screen. Use **Build** with folder access to practice approvals. Follow the outlined controls and the guide below the workspace to send a message, assign a task, check the diff, undo and redo, invite a reviewer and save a lesson. Practice fills in the text for you. In a live project, type your own questions, task titles and lessons.

**Resume practice** rebuilds the last milestone with sample data. It does not restore typed messages, custom task names, approvals or lessons. **Finish** resets the tour. Attachments, language tools and live settings require a real project.

## Build approvals

Build handles routine inspection automatically, including simple Git status and diff commands. It checks the full shell input and each operation in a chain. Unrecognized syntax, unverified commands, installs, publishing and access outside the project cannot earn remembered approval. Plan still refuses edits and shell commands. Yolo skips prompts within the existing limits.

- **Remember for project** lets the team repeat a recognized job such as `flutter test`, `dart analyze` or `npm run build` in this project after reopening. Only trust projects whose code you are willing to run. Scripts can change files, access the network and run other programs. Folder mode is not an operating system sandbox.
- **Allow file this session** covers edits to the named relative file until you leave. Both types of approval apply in Build with folder mode enabled.
- Open **Approvals** from the question mark menu or type `/approvals` to revoke a grant or review the last 30 decisions in this session. **Allow once** never creates a grant.

## Quick routes

- **Roles and transfers.** Choose Generalist, Builder, Reviewer, Tester or Architect. Removing a teammate transfers every assigned card, including completed cards, to the teammate you choose. Past messages, review turns and patches retain their authors. Pending review credit clears on reassignment. Reinviting the same character restores the original relationship history and role, with the shared model selected.
- **Local models.** Start the shared KoboldCpp model and add local models through Model Manager. Assign one under **Backend** on a teammate’s tab. Selecting a speaker does no loading. Sending work or compacting context waits for the chosen model, then restores the app default afterward. A different 27B model can mean two large loads per turn. A missing or failed model blocks dispatch. Correct the preset or select **Shared model** and resend.

- **Team review.** Move a card to Review, choose **Draft review** and send it to a teammate. The review keeps the original owner. Use Plan for read-only inspection. A completed response records the reviewer. Interrupted turns and failed tools can’t earn review credit.
- **Task history and full diffs.** Keep the task heading when you send an owner draft, review draft or follow-up. Task history saves the conversation and available patches by turn. For a Git project, OpenCode can supply snapshot patches with the net change for that turn. Otherwise the app shows patches reported by successful edit tools when available. Binary files and unavailable text patches are listed without a text diff. The app keeps whole patches within a 524,288-character budget and up to 100 patch entries per turn.
- **Friendship and rivalry.** Select a speaker and open **Team dynamics** below Working style. Mark a reviewed card Done to award 5 friendship points to each side. The owner earns 2 respect and the reviewer earns 1. Two credited reviews advance an enabled rivalry to Growing rivalry. Four advance it to Friendly rivals. Switching it off resets that direction’s rivalry progress.
- **Shared history.** Select **Remember this line** below a teammate aside. Open **Shared memories** for the pair to inspect or forget milestones and jokes. In Chatty, a recent milestone and saved joke can inform a callback in an existing request.
- **Banter timing.** After an eligible turn, Chatty waits two idle seconds before making one tool-free request, capped at 160 tokens and ten seconds. The aside appears in the project transcript. Three user turns must pass between asides. Typing, sending work, switching speakers or changing working style cancels pending banter.
- **Project lessons.** Open **Project memory** from the question mark menu. The team recalls up to three matching or general lessons from a maximum of 24. Automatic extraction waits for idle time and runs after any teammate aside. Project lessons and character memories serve separate purposes.

## Workspace commands

| Commands | Action |
| --- | --- |
| `/help` | Show workspace commands. Return to the Waifu Coder home screen to resume or restart the Clock workshop. |
| `/board`, `/chat`, `/model` | Open the Board, chat or Model Settings. |
| `/approvals` | Review recent decisions and revoke saved approvals. |
| `/plan`, `/build` | Change coding mode. Select Yolo in the UI. |
| `/focus`, `/pair`, `/chatty` | Change working style. |
| `/compact`, `/undo`, `/redo`, `/stop` | Fold older turns, revert, restore or stop work. |
| `/memory`, `/remember text`, `/learn` | Manage lessons, draft a note or turn the last reply into a lesson. |

Start with `//` to send a literal slash. These commands belong to the workspace.

## Verified

- The Linux release build, branch preflight and 81 focused Waifu Coder and GPU routing tests passed. Light and dark desktop renders cover the current workspace and Board, settings, setup and practice.
- In the Linux release app, Qwen3.8 27B asked a multiple-choice question through OpenCode. Clover waited for the answer and separate read and edit approvals before updating a disposable Git project. Undo restored the original file. Redo restored the change and its preview.
- A separate Linux test switched a managed KoboldCpp engine from Qwen3.8 27B to Dark Scarlett 27B for a real completion, rejected overlapping work, restored Qwen after an interrupted turn and blocked dispatch with a malformed preset. The test exercised the model routing service directly.
- With a local 27B model on KoboldCpp, Clover worked in character through read and edit approvals. Her duration formatter passed 14 fixture checks. Luna reviewed work on the Board, with the owner retained across reopens.
- Qwen3.8 27B generated an attributed teammate aside in a live Linux run. A later run verified that reviewer attribution persisted after reopening and that credit, milestone and a pinned line persisted after Done. That run used a line seeded from an earlier live response because it produced no usable aside.
- In a disposable Git project, a live Qwen3.8 27B edit produced an OpenCode snapshot patch. The task turn and its full patch were restorable and viewable from the Board.
- A live project learning run saved a formatting convention. A fresh OpenCode session recalled and applied the note with new extraction switched off.

## Still to verify

- Run a complete multi-character Board assignment, coding, peer review and handoff in the release desktop app.
- Windows startup, paths and file handling.
- Longer coding sessions, rendering cost during inference, and consistency across more models and cards.

## Screenshots

[Approvals](screenshots/waifu-coder/approvals-dark.png) · [Model Settings](screenshots/waifu-coder/teammate-settings-dark.png) · [Card transfer](screenshots/waifu-coder/teammate-transfer-light.png) · [Workspace](screenshots/waifu-coder/workspace-approvals-dark.png) · [Board review](screenshots/waifu-coder/relationship-review-light.png) · [Task conversation](screenshots/waifu-coder/review-conversation-dark.png) · [Full patch](screenshots/waifu-coder/review-full-diff-light.png) · [Shared history and banter](screenshots/waifu-coder/relationship-progress-dark.png) · [Project memory](screenshots/waifu-coder/current-memory-light.png) · [Practice setup](screenshots/waifu-coder-tour/folder-light.png) · [Practice board](screenshots/waifu-coder-tour/board-dark.png)
