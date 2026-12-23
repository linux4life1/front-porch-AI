# Waifu Coder feature tracker

Desktop work on [draft PR #842](https://github.com/linux4life1/front-porch-AI/pull/842). Implemented means available on this branch. Release and platform testing are separate.

## Available now

| Feature | How to use it | Current limit |
| --- | --- | --- |
| Projects | Start or resume a folder from Waifu Coder. | Desktop only. |
| Team chat | Invite library characters, then select who replies next. | One speaker at a time. The team shares one OpenCode session and project permissions. |
| Board | Create a task, choose its owner and drag it through Backlog, In progress, Review and Done. | Lane changes track status. They never dispatch coding work. |
| Handoff | Click the speech bubble on a task. Review the draft and press Send. | The draft goes to the owner. Existing drafts are protected. |
| Team dynamics | Select a speaker, expand Team dynamics below Working style, then click Friendship and toggle Playful rivalry for each teammate. | Project-specific and directional. Uses group chat’s two to four full character rule. Lite members sit out. |
| Review handoff | On a card in Review, choose Draft review and a teammate. Edit the message and press Send. | The owner and lane stay put. The draft asks for inspection without edits. Use Plan to enforce read-only mode. |
| Character voice | Choose Focus, Pair or Chatty under the roster. | Chatty can show up to three short remarks per turn from read, edit and write calls. Wording and timing depend on the model. |
| Coding | Select Plan, Build or Yolo and choose the folder boundary. | The team shares the mode and file access. Review permissions before granting broader access. |
| Review | Expand the tool log and inspect the latest change preview. | The preview is clipped and belongs to the latest turn. Selecting a card does not load a separate diff. |
| Context | Click the header meter for percentage or token counts. Hover for exact numbers. | The latest model step determines usage. Estimates use ≈. Fold older turns near the context limit. |
| Appearance | Adjust the sky, glass and Flame rain in Atmosphere. | Narrow chat windows combine the two sidebars. |
| Model | Open Shared model in the top bar. | App-wide settings. Changing speakers keeps the current model loaded. |

## Team dynamics

Choose Neutral, Friendly or Close from the shared group chat friendship scale. Playful rivalry is independent. For example, select Luna and set her friendship toward Clover to Close with rivalry on. Select Clover separately to set her side. Neutral with rivalry off clears that direction. Regular chat relationships stay separate.

Pair asks the next speaker to acknowledge the previous speaker’s work briefly. Chatty asks the reviewer to address their teammate directly. With rivalry on, the review draft also asks for one playful line about the code. Focus skips these social cues. Changing styles leaves an existing editable draft intact. The original Board review heading identifies the task owner even if a third person spoke last. Removing the heading falls back to the last teammate who spoke. These cues use the existing coding request and depend on the model. They do not add a turn, switch models or change permissions.

[Team dynamics](screenshots/waifu-coder/team-bonds-dark.png) · [Choose a reviewer](screenshots/waifu-coder/team-review-light.png)

### Spontaneous teammate banter

Choose Chatty in a team with two to four full characters. After a completed edit or a turn handed from one teammate to another, another teammate can chime in. Their card and their feelings toward the speaker shape a line marked **Teammate aside**. The previous speaker gets first chance to react.

The coding turn finishes before the aside is requested. The app waits two idle seconds, then uses the shared model for a single tool-free response, with a ten-second deadline and a 160-token cap. The model receives a short excerpt of the visible coding result. Asides stay in the project transcript outside OpenCode history. At least three user turns must pass between asides. Typing, sending new work, switching speakers, or changing the working style cancels pending banter. Pair and Focus skip spontaneous reactions. If automatic learning is enabled, its request waits until the aside finishes or is skipped.

[Teammate aside](screenshots/waifu-coder/teammate-aside-dark.png)

### Earned relationships and shared memories

1. Move a Board card to Review. Choose **Draft review**, pick a teammate and send the draft. A completed reply records the reviewer on the card.
2. Mark the reviewed card Done to give both characters 5 friendship points. The owner gains 2 respect for the reviewer, and the reviewer gains 1 respect for the owner. A card earns credit once, including after reopening the project. Reassigning it clears the pending reviewer.
3. Turn on **Playful rivalry** in either direction. Two credited reviews grow that side from First challenge to Growing rivalry. Four reach Friendly rivals. Turning the switch off resets that side’s rivalry progress.
4. Use **Remember this line** below a teammate aside to save it as a running joke. Completed reviews save their task title as a milestone. Open **Shared memories** for the pair to see or forget either kind. The project keeps the most recent 24 memories.

Respect and rivalry affect the tone of later handoffs. In Chatty, the pair can recall one recent milestone and one saved joke. The same memory can influence a handoff or a spontaneous aside. The model decides whether a callback fits. Progress and saved memories require zero extra model calls.

[Relationship progression and shared memories](screenshots/waifu-coder/relationship-progress-dark.png) · [Reviewed Board card](screenshots/waifu-coder/relationship-review-light.png)

## Guided setup and commands

Use the question mark in the header to open the tour, command list or project memory. On an empty project, **Take the tour** appears inside chat. The Clock workshop is a scripted rehearsal. Clover and Luna always follow the same script. Their dialogue streams onto the screen, and simulated tool rows change from pending to complete. No model calls, file edits, commands, test runs or learning take place in practice. The example code, task, diff, test results and memory entry exist only in the simulation.

Follow the highlighted controls to check context, assign the task, switch to Build, send the prepared request, approve the sample edit, undo and redo, request Luna’s review and save a practice lesson. Back replays a step. Exit returns to the workspace. The next visit resumes from the saved step. Restart returns to the beginning, and Finish resets progress. The checkpoint is shared across projects in the same desktop profile.

[Practice edit](screenshots/waifu-coder/practice-edit-dark.png) · [Scripted review](screenshots/waifu-coder/practice-review-light.png)

| Command | Action |
| --- | --- |
| `/help`, `/tour` | Browse the supported commands or replay the tour. |
| `/board`, `/chat`, `/model` | Open the board, team chat or shared model settings. |
| `/plan`, `/build` | Change work mode. Yolo remains an explicit UI choice. |
| `/focus`, `/pair`, `/chatty` | Set the working style. |
| `/compact`, `/undo`, `/redo`, `/stop` | Fold older turns, revert, restore or stop the active turn. |
| `/memory`, `/remember text`, `/learn` | Manage lessons, review a new note or edit the last reply into a lesson. |

These are local workspace commands. Regular chat and OpenCode terminal commands are separate. Start with `//` to send a literal slash.

## Project learning

**Learn automatically** is off by default. Enable it in Project memory for the current folder. After three idle seconds following a completed text turn, the shared model gets one tool-free request containing up to 900 characters from the latest task and 2,400 from the visible answer. This can cost tokens on remote providers. New work cancels pending reflection. A burst of queued work uses only the last exchange.

The team automatically saves a valid extracted lesson with a topic. Inspect entries marked Auto, edit them or remove them. Automatic notes can be incorrect. Avoid secrets. Basic credential filtering is incomplete. Disabling learning stops new extractions. Existing lessons remain available until removed. Removal cannot retract earlier model requests.

The next task recalls at most three matching or general lessons from a maximum of 24. Matching uses case-insensitive phrases. Automatically generated lessons also match shared keywords in the note. There is no external Hindsight service, vector index or automatic executable skill installation. Existing SKILL.md support remains separate.

[View project memory](screenshots/waifu-coder/guide-enabled-dark.png) · [View the tour](screenshots/waifu-coder/practice-intro-dark.png)

## Verified on Linux

With learning enabled, the local model extracted a duration formatting convention automatically. A fresh OpenCode session for the same project received the saved note, even with new learning switched off. The model correctly formatted 7,201 seconds as `2h 1s`.

With a local 27B model on KoboldCpp, Clover spoke before the read and edit approvals, implemented a duration formatter and passed 14 independent checks. After reopening the project, a Board task went to Luna in the same session. Luna correctly explained the 3,601-second edge case without modifying the file. The task retained its owner and Done status after reloading.

In a later Board review with Close, Playful rivalry and Chatty selected, Luna addressed Clover directly and correctly explained why 7,201 seconds yields `2h 1s`. Her reply was still formal. She noticed that fractional inputs were accepted but predicted `2h 1.5s` for 7201.5. Running the fixture returned `2.0h 1.5s`. This review used conversation history without running code. Clover retained ownership and the source stayed unchanged.

The characters took turns under user control. Luna’s answer was technically correct but sounded generic. Consistent character voice across models is still a work in progress.

[View the saved conversation](screenshots/waifu-coder/dual-coop-dark.png) · [View the board](screenshots/waifu-coder/dual-board-dark.png)

## Still to verify

- Live question dialogs and undo/redo on a disposable project.
- Windows and macOS behavior, including paths and startup.
- More models and character cards, especially during longer tasks.

## Proposed work

- **Review workflows.** Per-task conversation history and full diffs.
- **Model routing.** Keep one shared model by default. For different local models, schedule switches between turns, wait for readiness and recover from a failed load. Budget for reload time and loss of the previous prompt cache. Independent servers would need separate resource budgets.
- **Roster management.** Add roles, removal and reassignment without losing historical attribution.
