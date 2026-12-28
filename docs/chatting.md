# Chatting

How a conversation actually works. If the AI will not talk at all, start with [FAQ → The AI won't talk](faq.md#the-ai-wont-talk) and [Getting Started](getting-started.md).

---

## The screen

![The chat screen](screenshots/chat.png)

- **Top bar** — avatar, name, short description. Back goes to the library. **Toggle Sidebar** opens the right-hand column. That is all the top bar holds.
- **The conversation** — your bubbles and theirs, on a scene background you can change ([Appearance](user-guide.md#appearance)). If expressions are on, the portrait changes with mood. **◀ ▶ on that portrait** flips **looks** from the Avatar Gallery for *this chat* (a different face, not a different emotion).
- **Right sidebar** — **Main Settings** is at the *top of the sidebar*, not the top bar: Edit Character, Avatar Gallery, UI Settings, Chat Settings, Model Settings, TTS Settings. You need the sidebar open to reach it.

  Cards under that, which you can collapse:

  | Card | What it is |
  |---|---|
  | Author's Note | Temporary “it is raining; they are exhausted.” Strength **1–10** = Subtle / Moderate / Strong. The header switch turns it off and keeps the text. |
  | Character State | Mood, bond/trust, needs, **story clock**, weather, ambitions. Realism switch in its header (1:1), Needs and Afterglow on their own lines, which only appear while the chat's Realism is on. One-Shot is at the top of the sidebar. Passage of Time is Settings → Porch Life only. |
  | Journal & Memory | Diary + RAG. [User Guide](user-guide.md#long-term-memory). |
  | Objectives | Goals. Groups open these from the focused member, not a fifth card. |
  | Story Tools | Chaos / Chance Time, Dynamic Responses (AFK), Places, lorebooks. |

  One-on-one shows all five. Groups drop Objectives as its own card. A **1:1 scene guest** drops Character State and Objectives (“Lite NPC”) — Promote lives on the cast chip only. A **group guest** keeps Character State (GUEST badge, no Needs chrome); Promote is still only on the cast chip.

- **Input bar** — persona avatar, buttons, the box, more buttons. Drag the grip to make the box taller. **Enter** sends. **Shift+Enter** is a new line.

While the AI writes, a red **Stop** appears. Click it to cut the reply short. Text streams in live.

**Attach a photo** sits next to the box (desktop and phone). If the chat model can see images, it looks. If not, **Photo Understanding** (Settings → Voice & Media) can describe the picture offline.

**Thinking models** (Qwen, DeepSeek, …) put private reasoning in a collapsible **Thought** chip. Ignore it if you do not care.

---

## Sending and slash

Type `/` — a helper list appears. `Esc` dismisses it. Type `@` to mention someone present.

| Command | What it does |
|---|---|
| `/create <name>: <concept>` | New guest NPC, brought in (works in a group too) |
| `/join [--full\|--lite] [name]` | Library character in. Lite is a guest (works in a group too). `--full` is a full member (a 1:1 becomes a group; other guests stay Guest) |
| `/promote [name]` | Named (or the roster Promote button): that guest becomes a full member. Bare: a 1:1 becomes a group; guests stay Guest until you Promote them |
| `/speak [name]` | Force a turn now |
| `/exit [name]` | Guest leaves (narrated); in a group, remove that member |
| `/turnorder [random \| names…]` | Round-robin, random, or an order |
| `/scan` | Offer to add a recurring name the story already used |
| `/expression [emotion]` | Set the portrait by hand (omit to clear) |
| `/afk [off] [--messages N] [--time 5m]` | Keep the scene ticking while you step away |
| `/image [me \| char \| raw … \| description]` | Picture the scene |

Aliases exist (`/turn`, `/detect`, `/expression-clear`). The helper list shows the names above.

**AFK without typing:** one-on-one only — Story Tools → **Dynamic Responses**. Gear: every 30–300 seconds, stop after 1–10 scenes, story-time pace (hours / half day / full day). Typing cancels. **Groups: `/afk` only.**

---

## Message tools

Nothing to hover. Controls stay on screen.

| Control | Where | What |
|---|---|---|
| Edit | Every bubble | Rewrite. Esc cancels. Ctrl/⌘+Enter saves. |
| Fork from here | Every bubble | Branch a “what if”; original stays. |
| Delete | Every bubble | Removes the turn **and** rolls back Realism changes that turn caused. |
| Regenerate | Last reply | New version. Old one is kept as a **swipe**. |
| ◀ ▶ swipes | Last reply when it has versions | Flip versions. Tap the **counter** (not only the arrows) for the **variant picker** — every regen is kept, not just the last. |
| Continue | Last reply | Keep going from the last word. **Does not move the story clock.** |
| Impersonate | Magic wand in the **input bar** | Writes *your* next line. Type a few words first to steer. |
| Suggest Actions | Lightbulb (desktop) | Four clickable next-moves. Not on the phone UI. |

---

## Chat management

Folder icon **in the input bar** (not the top bar):

- New Chat
- Manage Chats (every past conversation with this character, plus Start New Chat — also right-click the card on Home)
- Import / Export — native **`.fpchat`** or SillyTavern JSON/JSONL
- Context Budget — what the model was actually sent last turn
- **Turn Into a Story…** — desktop. Names the **project** and which chats to distill; then the Porch Stories wizard takes over.

Home → **Start New Chat** always asks which **persona**. It does not inherit the last chat’s.

### Search saved chats

Use **Search chats** in the character library (desktop or Web & Phone) to search saved messages across conversations. Enter a keyword or exact phrase; matching is case insensitive and does not use a model. Narrow the results with **Conversation owner** to a specific character or group. Results show the conversation, date, speaker, and matching excerpt. Select a result to open that saved conversation at the matching message. Search continues automatically through older saved messages until it finds a page of results or reaches the end. Progress is shown while it searches, and **Cancel** stops further scanning. Use **Search older messages** to load more results when available.

Search uses the selected saved message variants, not other swipes or private reasoning. It stays in Front Porch AI's local chat storage.

---

## Groups and Director

![A group chat](screenshots/group_chat_new.png)

**Create Group Chat** in the sidebar: at least two characters, name, scenario, first message (AI can draft), turn order.

- **Round robin** or **random**, or `/turnorder` later.
- **Next character** in the toolbar fires one turn. Director + auto-advance plays the scene.

Each member keeps lorebooks, relationship, needs, expressions, voice.

**Group Settings** (on the group, not global Settings): General, Realism, Needs, Memory & RAG, Lore/Worlds, **Prompt Engineering**. Most per-member settings live in the member's editor (Edit Character on that member), opened from the member's summary in Group Settings, from Edit group, or from the sidebar. It edits that member in this group only. Each member's Needs starting values, Pace and per-need switches are in Group Settings → Needs. [In groups](realism-engine.md#in-groups).

**A 1:1 and a group are the same chat with a different headcount.** `/join`, `/join --full`, `/promote`, `/exit` change the cast in place. History stays.

If the story keeps naming someone who is not in the cast, a **scene-guest** dialog offers to add them (`/scan` is the typed twin). Guests are Lite NPCs — they keep a **GUEST** badge and skip Needs, diary, and Objectives until you Promote them by name (or the Promote button under their cast avatar). Turning a 1:1 into a group does **not** upgrade them.

**Director Mode** (groups): sidebar toggle. Your input becomes stage direction, not dialogue. **Response Delay** is desktop pacing; phone has the toggle, not the delay slider. Play/pause auto-chat is desktop.

---

## See also

- [Passage of Time / Porch Life](porch-life.md)
- [Image Studio](image-studio.md)
- [Web & Phone](web-phone.md)
- [Characters](characters.md)
- [Keyboard shortcuts](keyboard-shortcuts.md)
