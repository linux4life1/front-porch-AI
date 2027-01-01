# Release Notes

Front Porch AI ships often: a stable release every few weeks, patch releases in between, and a nightly Rawhide build most days.

**The current stable release is v1.8.0, "The Waifu Commits".**

This page is the long-form history — the headlines of every release, newest first. The [GitHub Releases page](https://github.com/linux4life1/front-porch-ai/releases) is always the complete and most up-to-date record, and it is also where the nightly builds live.

**Nightly builds** (Rawhide) keep their data in a completely separate `FrontPorchAI-Beta` folder (leftover name) with their own settings, so they never touch a stable installation.

---

## Table of Contents

- [v1.8.0 — The Waifu Commits](#v180--the-waifu-commits)
- [v1.7.2 — For Better or Bogey](#v172--for-better-or-bogey)
- [v1.7.1 — Porch of the Rings](#v171--porch-of-the-rings)
- [v1.7.0 — A Porch to Remember](#v170--a-porch-to-remember)
- [v1.6.1 — Cloudy with a Chance of Porch](#v161--cloudy-with-a-chance-of-porch)
- [v1.6.0 — Fifty Shades of Porch](#v160--fifty-shades-of-porch)
- [v1.5.0 — Revenge of the Kobold](#v150--revenge-of-the-kobold)
- [v1.4.1 — KB5069420: Cumulative Porch Update](#v141--kb5069420-cumulative-porch-update)
- [v1.4.0 — Toolbox](#v140--toolbox)
- [v1.3.2 — Make a Wish](#v132--make-a-wish)
- [v1.3.1 — Clock In](#v131--clock-in)
- [v1.3 — Check Your Pockets](#v13--check-your-pockets)
- [v1.2 — Occupy Mars](#v12--occupy-mars)
- [v1.1 Series](#v11-series)
- [v1.0 — Stay Awhile and Listen](#v10--stay-awhile-and-listen)
- [Things Named Below That No Longer Exist](#things-named-below-that-no-longer-exist)
- [v0.9.9 Series](#v099-series)
- [v0.9.8 Stable](#v098-stable)
- [v0.9.8-Beta Series](#v098-beta-series)
- [v0.9.7 Series](#v097-series)
- [v0.9.6 Series](#v096-series)
- [v0.9.0 – v0.9.5](#v090--v095)
- [v0.8 Series](#v08-series)
- [Earlier Versions (v0.7 and below)](#earlier-versions-v07-and-below)
- [How to View Full Changelog](#how-to-view-full-changelog)

---

## v1.8.0 — The Waifu Commits

**Released:** v1.8.0 — current stable

Your characters can now work together on real projects, earn trust over time, and speak in voices of their own.

- 🛠️ **Waifu Coder, rebuilt.** The new Aero desktop workspace brings a project board, team chat, a change preview and real context usage together around Front Porch’s managed OpenCode session. Choose a project, pick Plan, Build or Yolo, and work within the folder access you set.

- 👥 **A coding team of your own.** Invite library characters, choose roles and coding models, assign work on the Board and hand tasks to a teammate for review. They take turns in one project session, with work and reviews kept on their task cards.

- 🔍 **See the work, not just the answer.** Open a task’s conversation or changes by turn, inspect a full patch, and use compact, undo and redo in the workspace. Build approvals can remember recognized jobs for a project or allow a file for the session; revoke those grants from Approvals.

- 💬 **Work together, grow together.** Choose Focus, Pair or Chatty for your teammates. Friendship, respect, friendly rivalry and shared jokes can grow as completed reviews earn credit. Optional project memory recalls lessons from earlier work.

- 🎓 **Learn the workspace by doing.** Take the Clock workshop tour from Waifu Coder. Practice assigning a task, approving an edit, checking changes and inviting a reviewer with a simulated coding session. No live model is required for the tour. Waifu Coder is desktop-only.

- 🤝 **Trust has a short and a long memory.** Short-Term Trust reflects the current exchange and eases toward neutral; Long-Term Trust grows through sustained trust, with progressively harder rungs. A betrayal can cost a rung, and patterns matter. Classic Trust restores the old single bar if preferred.

- 🗣️ **Design a voice.** Create a character voice with Qwen or MOSS, preview the result in dialogue, then save it. Manage saved voices from the editor on desktop and web. Local ZONOS3 Mini adds voice and optional accent controls to character and group setups.

- 🎭 **A Scenario has a cast of voices.** Assign recurring speakers their own voices and aliases. Preview the opening and correct who reads a line in chat without rewriting the prose; uncertain lines stay with the narrator.

- 🎙️ **Speech with expression.** In Voice & Media, Automatic follows dialogue and nearby narration; Directed uses delivery cues. Set the intensity and hear a local example with ZONOS3 Mini. Off is the default.

- 🃏 **Character, Scenario or Bot.** Bot cards make direct chat and OpenCode coworkers possible. Switch a card’s type and keep its specialized text for a later switch back. Filter or sort the library by type and change selected cards or private group members together; existing chats keep their type.

- 🚪 **Who was really there.** An optional Group presence context switch keeps scenes a member missed out of their requests while they were away. The transcript remains readable and an intentional retelling can bring a missed fact back into the conversation.

- 👀 **The sidebar follows the speaker.** In groups and chats with guests, portraits and details follow the active member. Select someone to inspect their state; the next turn releases the selection. Director Mode keeps the directed speaker’s mood and recovery moving while bond and trust stay held.

- 📝 **More room to write.** Expand long character, group and world fields into a full-page editor on desktop or web. Apply returns your edits to the form; Save still saves them.

- 📄 **Take your chats with you.** Copy a full chat message or export as plain text or HTML with configuration details, including recorded model metadata for individual swipes.

- 🧹 **Everyday improvements.** A phone no longer zooms into text fields; history and editor actions stay with their own chat; updater and engine checks are clearer; model pickers hide managed voice packs and the time controls stay put.

---

## v1.7.2 — For Better or Bogey

**Released:** v1.7.2

For better or bogey: your characters' abilities climb as the story earns them and their flaws show up when the scene invites them — and every change asks before it lands.

- ✨ **Boons & Bogies** — a character can carry boons (abilities that get better: a ninja's stealth) and bogies (flaws that show up now and then: the same ninja is clumsy). Boons climb Novice → Skilled → Master as the story actually uses them; bogies fire when the moment invites them — every reply is read against the character's flaws and the one that fits is staged and carried into the reply (loud footsteps when sneaking into a fortress, not on turn N) — never every turn, never twice in a row, and worn down when the story shows the character coping. A card can pre-seed a kit of up to six in the creator or editor, the AI character creator suggests one from the life being written, and the story adds new ones as it goes; at most three flaws per character. The card editor's block is out of beta, and the feature ships off: Porch Life → Memory → Growth Rings → Boons & Bogies, with a per-character default on the card and a sidebar switch for mid-chat. Off freezes existing traits; it never deletes. Desktop and web.

- 🎉 **Milestones ask before a character changes** — a new boon, a new bogey, a trait reaching Master and a flaw being overcome each raise a card once the reply has finished streaming: a gold burst for boons, purple smoke for bogies, confetti when a flaw is overcome. Accept or Reject decides it, at most one popup every 8 of your messages; the rest wait unread in a new Moments list, answerable inline and replayable with their celebration. A Master you reject stays one step below and is never nagged, and a flaw you keep can be overcome later. Reduce motion gets the card at once with a static badge. Desktop and web.

- 🛡️ **A boon holds its bogey back** — link a flaw to one of the character's boons and it fires less often as that boon grows: about every 8 replies at Novice, 10 at Skilled and 12 at Master, instead of about every 7. While the link is Master, each time the character handles the flaw it wears down twice as fast, and when it reaches zero the app itself offers the Overcome milestone, citing the coping messages. The story may link a new flaw to a boon as it adds one; the line under each flaw's card says what holds it back, and Link or Change picks another boon or none. Desktop and web.

- 🎲 **Flaws that behave** — a flaw that fired rests for a reply or two instead of repeating; a heavy scene holds the roll on the very message that turns heavy; Chance Time wins the turn when both want it; and regen and swipe re-inject the identical nudge, so your regen reason is the only slider on how it lands. A flaw the story never touched no longer fades on its own — wearing one down takes a cope that cites a message — and the "Bogey rolls" switch really stops them. Switching Boons & Bogies off for one character freezes only that character's boons and bogies; their other growth keeps going.

- 🪦 **Nothing leaves a character unasked** — wear, the retire menu, a model retire and the 12-ring cap no longer move a boon or bogey to Past without a question: it stays until you accept its fade card. A rewritten scene still removes the ring and leaves a Moments notice. Marking a flaw quiet keeps its Undo, and a growth pass can no longer crown a bogey Master from the fire count alone.

- 🧾 **A vanished ring leaves a receipt** — when a growth ring disappears (Delete, a rewrite after regen or swipe, Reset, cast removal, a deleted chat or cleanup), a hidden receipts table keeps a copy naming what removed it; a delete the app itself did not issue is recorded as unattributed, so a ring lost to another program sharing the library is visible afterwards. The timeline looks exactly as it did, and the `#74` chips on rings jump to the message that earned them — on a phone the sidebar steps aside so you can see where it landed.

- 🔥 **Heat, a release meter beside Lust** — a new Heat bar under Lust shows how close a character is to release. It only builds during intimate contact, faster the more they want it, so the scene can build instead of finishing at once; Lust now means only how much they want it. Prefer the old way? Porch Life → After Dark → Classic Lust bar brings back the single bar.

- 🃏 **Scenario cards: player-led chats** — world and narrator cards gain a Scenario prompt and a prose transcript: the facilitator describes the world and its incidental characters while you choose your own actions and dialogue, in solo and group chats, desktop and web. Send, Continue and regenerate screen the draft before it appears in chat; Continue joins the narrator's unfinished sentence, and retries once with a world focus when a draft takes your turn.

- 📝 **The Author's Note switch** — the sidebar's Author's Note card has an on/off switch: off keeps what you wrote, greys the box out and sends none of it to the character on any reply, Continue or impersonate; turn it back on and the same note is used again. Each chat remembers its own switch, and in a group every member's own note has one too — a member note that is off is kept, and new chats start without it.

- ➕ **Traits added mid-story show up at once** — a boon or bogey you add to a character in the editor appears straight away in the sidebar's Boons & Bogies line of every chat with that character, at the tier and pin you set; chats where the feature is off for them are left alone. A chat that was already running catches up on kit entries it never took the next time it loads.

- 🖼️ **Every picture lands on Image Studio's Recent** — portraits from the AI character creator (every draft, including ones you pass on), /image in chat, guest and Story Studio portraits now go on the Recent shelf too, from desktop and web alike. A row of source chips (All, Studio, Edits, Character creator, Chat, Guests, Story Studio) filters the shelf with a count on each, and the picture on show says where it came from along its bottom edge — on screen only, never in the saved file.

- 🧹 **Smaller fixes** — web portraits crop from the top like the desktop, so a tall portrait shows the face instead of the middle; "My messages on the right" mirrors your own row; the sidebar keeps its rows still and hides the drag grip when the layout is locked; Windows counts real cores instead of trusting a retired tool; lite group members can be sent away and brought back; Moments say "Accepted", never the wire word, and list newest first; and a Growth pass now pops the milestone it queued.

---

## v1.7.1 — Porch of the Rings

**Released:** v1.7.1

One editor to edit them all: a group and every member in it now open the character editor you know, and each character in a group keeps their own switches, memory and name.

- 👥 **Edit group is a page, and a member is a character** — Group Settings is gone: "Edit group…" opens a page with the same Details, Dialogue, Lorebook and Worlds tabs as a character, with new group fields (Personality, Post-History Instructions, Tags, story start, Realism Verification) and your stats together. Editing a member opens the character editor on the group's own copy, with what the group sets greyed out and the member's group prompt, author's note and starting feelings at the end. Add, remove and bring back members without opening the chat, Duplicate Group really copies a group, a member can start away, and example dialogue lives on each member's card. Member Reset, Reset ALL and the memory importance sliders are gone; your groups keep every setting they had.

- 🫂 **A group chat's sidebar reads like a 1:1** — tap a character and Character State shows their bond bars, fixation, Needs, ambitions, Pockets and time, exactly as a 1:1 does, with Objectives and the AFK switch too. A read-only Group Dynamics section shows how they feel about each of the others, and Away and Back sit on their face in the cast strip.

- 🎚️ **Realism, Needs and Afterglow per character** — in a group, the Realism switch, the Needs line and the Afterglow line belong to the character you tapped: turn one off for one member and the others keep going. Chats you already have behave as before.

- 🧠 **Group memory belongs to each character** — each character's long-term memory is built only from the scenes they were there for, plus their own Data Bank and sources; a scene they were Away for is never filed into it. They can still read the recent chat as it appears on screen, so this shapes what they recall from further back, not what they can read in the chat right now. The Memory section shows for the character you tapped and runs only while Memory is on in general and for the group. Chats you already have keep the memories they made.

- 🔖 **Characters keep their title** — a card can have a Title beside its name, a full name or what the card is about, shown under the name in the library and found by search, while chats still use the name. Backyard AI imports keep the name as the name and the title as the title (the title used to replace the name), a character from The Stoop keeps the post's name as its title, and a card's creator credits now survive an edit after a restart.

- 🪞 **The web app catches up** — the web character editor, home toolbar, menus and navigation show the same sections, buttons and wording in the same order as the desktop. Personas on the web open their form in place, a slow save says so and keeps your text, the Speak as… list scrolls on a phone, and a long name in a phone editor no longer breaks mid-word.

---

## v1.7.0 — A Porch to Remember

**Released:** v1.7.0

The porch remembers now — your half-typed line, your sound, your cast, your settings — and the groups grew up doing it.

- ✍️ **A half-typed message survives** — close the chat, switch characters or restart the app and the line you never sent is still in the box when you come back. A brand-new chat with that character inherits it, a sent line never haunts the reopen, and deleting the chat deletes the draft with it. Desktop and phone.

- 👥 **Groups, grown up** — a new group starts every member from their character card — the card's bonds, trust, mood and Needs, not a neutral placeholder — and the seven-step wizard walks all seven steps on the phone too. Openings are written where the group meets, every group has its own world with a chosen starting place, a group chat can be the source of a Porch Story, and character cards carry one world at the place you pick.

- 🛠️ **Members you can actually fix** — Edit Character edits a group member in full, desktop and phone; the member card shows what's running for that member; the editor shows the group's switches and sets where each member starts, away included. Edits save to the member, voices and `@Name` find members by id so a namesake can't steal the line, and no member stays the main character after answering.

- 🔐 **Porch Life, one gate** — the Realism Engine has one gate on every chat, and Needs and Afterglow have their chat switches back behind it. Turning Afterglow on asks what to do with your existing chats; turning it off hides Lust and recovery and keeps them. Each group member carries their own Afterglow switch and Recovery block, desktop and phone.

- 😊 **Mood, on the face** — a character's mood, bond, trust and Needs paint what they own: a ring around the portrait that burns, breathes or jitters by mood tone, a bond glow behind it, and needs bars that throb in their own hue when one is in trouble. The latest reply wears its stamped mood at the full level, and a new Appearance row chooses how far it goes. The phone paints the same.

- 🌇 **The sky follows the story clock** — the Ambient Stage blends its washes by the minute instead of snapping at day boundaries, walks a sun across the day and a moon wearing its phase across the night, brings out stars after sunset and glows the horizon at dawn and dusk. Thick weather only dims them. It costs no frames when nobody's talking.

- 🔊 **Real field recordings** — scene sounds move from synthesized placeholders to ten looping location recordings with thunder that ducks under speech, and starter worlds arrive with sensible ambience. Your own sounds get a first-class home: a custom-sound library that auditions, assigns and reuses your files across every world without re-uploading.

- 🎡 **The Chance Time wheel spins for real** — the chaos event runs on the stage engine: a pointer that clicks over every peg, bulbs and sparks at wheel speed, a landing shake and a reveal in the event's own key — never festive on a bad one. The phone finally gets the wheel.

- 🎛️ **Generation presets that follow the model** — save your generation settings as presets and link one to each chat model: switching models applies its preset or that model's recommended samplers, from its own metadata or the provider defaults, with an undo. No more carrying the last model's settings into the next.

- 🖼️ **The Studio keeps what you make** — every Create and Edit result stays on a Recent shelf with its prompt, style, tab and model — 50 by default, or 200, keep all, or off — and starred pictures are never trimmed. Desktop and phone read the same shelf, and inserting into a chat copies first so trimming can't break a chat.

- 💾 **A backup that's really complete** — snapshots now hold the library, your settings and your own files — portraits, pictures, galleries, worlds, voices, stories — each stored once and shared between snapshots. A restore brings back custom prompts and everything else, all-or-nothing, desktop and phone; API keys come along only if you say so. Settings save atomically, so a crash can't wipe them.

- 📥 **Backyard AI imports, deeper** — `.byaf` chats arrive whole: every regenerated reply becomes a swipe that opens on the one you last looked at, the opener becomes the first bubble, and the importer asks which persona you were talking as so the lines carry the right name.

- 🗂️ **A sidebar that rearranges — and stays put** — drag any tab or accordion leaf into the order you want, the wheel still scrolls while a tab is in hand, orders sync to the phone, and a Lock layout pill means nothing moves by accident.

- 🧹 **Smaller fixes** — Journal and Our Story list newest first; bubbles show the persona that actually sent the line; the phone's `/join` picker lists characters in folders too; a minted place never re-mints a place that already exists; Windows gets an ordinary title bar in Light mode and follows the light/dark switch; Manual Reprocess moved out of the thumb zone; and full backups stopped double-writing files.

---

## v1.6.1 — Cloudy with a Chance of Porch

**Released:** v1.6.1

Worlds got places, the sky got weather, and the clock learned to read.

- 🗺️ **Places inside worlds** — a world holds its towns, buildings and rooms; open a world to star its starting place, add, edit, move or delete places, with rooms under their building. Places share the world's lore and weather unless given their own, and travel inside `.fpworld` files and Stoop cards. Desktop and phone.
- 🚶 **The scene moves with the story** — the Places breadcrumb moves the scene, a Scene suggestion offers to go somewhere the story names, and one tap turns a named arrival into a real place.
- 🌍 **Seven starter worlds, with pictures** — ready-made worlds with places inside and painted covers, from the frozen Whitereach to the lantern-lit market in Harborside.
- 📖 **World from Wiki, rebuilt, and World from Character** — pick a depth and a story moment, watch a progress panel, and review every card before minting (up to sixty, factions carrying their members); or build a world from a character and its chats as Facts only, Faithful or Creative.
- ⛈️ **The Ambient Stage** — the chat takes on the story's weather (tint, rain, snow, clouds, fog, lightning), paints a place's picture behind the bubbles, plays the weather when you travel, and adds weather loops and thunder that duck under speech. Settings → Appearance.
- ⏩ **Time skips read like you meant them** — a short model read works out how far "we slept eight hours" moves the clock; `/skip 8h`, `/skip 2d` or `/skip morning` jumps exactly; an unclear skip asks "Did time pass?"; a night the reply carries everyone through wakes them rested, in groups too.
- 📥 **A new model downloader** — roleplay-tuned search with filters, model cards, every file in a repo (split and subfolder quants and vision add-ons), a real context-fit check, the best fit picked for your card, an optional HuggingFace token, and faster, safer downloads that keep Windows smooth.
- 💬 **Prompts that stay put** — a saved-prompt picker for both prompt slots with read-only built-ins, one Group system prompt for every group, Director rules that survive custom prompts, and 1:1-to-group conversion that keeps your persona.
- 🧹 **Smaller fixes** — full-size generated portraits in the creator, Gemma 4 flash attention on Vulkan (with a warning), no Linux launch abort when GStreamer's playbin is missing, Afterglow as the one Lust gate, One-Shot Eval above the tool pill, a card's Needs switch reaching existing chats, and no older phone chat update overwriting a newer one.

---

## v1.6.0 — Fifty Shades of Porch

**Released:** v1.6.0

Paint it your colour, call the shots, and let the story keep its own time.

- 🎨 **Make the porch yours** — an Appearance tab with eight app themes, light and dark, a custom accent, fonts and corner styles; the phone and browser app follow the desktop theme, light mode included.
- 🎬 **Director Mode, rebuilt** — `/director` steps you out of the group; cue, whisper, scene goal, narrator, beats, a run budget and a turn judge, plus Pause/Resume and manual Away/Back. Same on the phone.
- 🔎 **Find in chat** — Ctrl+F (⌘F) searches the whole chat, on desktop and phone.
- ⏩ **Time skips that make sense** — a narrator card bridges big skips, narrated skips move the clock, long skips land at the named time of day, and Needs and Journal heat follow the days that passed.
- 🎯 **Goals keep up with the story** — objectives sync with what happened, endings are felt and remembered, and a goal you set is never set aside.
- 😤 **Mood with bite** — a cause, a hold, an easing and a pull on behaviour; the Mood and Lust chips explain themselves.
- 🌙 **Afterglow (18+)** — a recovery profile on the card, a tenderness window, a warmth that fades on a curve, both sides read by the judge, deeper bonding when it was wanted, and an opt-in grey mood afterwards.
- 🪄 **A better Character Creator** — a Profile step for the full card, editable interview questions, templates saved as files, and a switch to skip the interview.
- 🖼️ **Images in bulk** — a Batch tab for generating and reviewing many pictures, a Remote API option with Grok Imagine, expression intensity, and per-backend model and LoRA picks.
- 🧠 **KoboldCpp, smarter** — chat templates in presets with a mismatch warning, the last model remembered per backend, Realism checks on another PC, and more of the graphics card left for the model.
- 💬 **See behind a reply** — inspect the prompt behind any reply, see the other words a reply weighed, a prompt source per chat, global prompt additions, "Your chats together" stats, and character ↔ persona conversion.
- 🛟 **No more lost edits** — editors ask before you leave with unsaved changes, on desktop and phone.
- 🎲 **Chaos with more range**, 🧑‍💻 **a Waifu Coder that finishes its turns**, and 📱 **the phone's Settings in the desktop's sections**.

---

## v1.5.0 — Revenge of the Kobold

**Released:** v1.5.0

The engine room got rebuilt while you were chatting. Kobold insists you update.

- 🧠 **KoboldCpp, rebuilt so it just works** — it fits your model to your graphics card by itself, a plain Local model card shows what's loaded and whether it fits, presets have a real editor with a load estimate from the model file, model switches reload in place, and an Unload when idle setting frees the card. The phone has the same card and preset picker.
- ⚡ **Replies start fast and stay fast** — a chat's place in KoboldCpp's memory survives the checks between replies, and a speed test finds the fastest settings for your computer and keeps them as a preset.
- 🛟 **When KoboldCpp can't, you're told why** — out of graphics memory, an unreadable model, a preset that can't run: a plain sentence, the largest context that fits, and your working model stays up. KoboldCpp older than 1.112 is refused; at start the app offers to update an old one (or remove it) and mentions a newer release once every three days.
- 🍽️ **Needs keep time with the story** — hunger, bladder and energy wear at a steady rate per story hour, a skip never empties a bar, sleep is something the story shows, the bars turn amber at 40 and red at 25, and the Refractory countdown runs on the story clock.
- 📚 **Porch Stories Studio** — a second story engine that interviews the cast, checks every planning step, writes beat by beat with a continuity check, and uses a chat's Journal and Growth Rings when the story comes from a chat. Stories and Waifu Coder take the whole window.
- 🎭 **An Expressions workspace in Image Studio, with prompt rules** — packs get their own tab and keep their results; rules put your words before and after every prompt or find and replace inside it, as defaults or per pack. The Image Studio desk puts Create and Edit on one surface, with a pile of ComfyUI fixes.
- 🗂️ **A library you can grab** — box select, Shift and Ctrl picks, drag a whole selection into a folder, Select all, folders that follow the sort, search scope, a tag window that scrolls, and `.porch` / `.porchpack` export and import. Desktop for now.
- 🔢 **Chat reads better** — every message has a number from #1, your messages sit on the left like the character's (a switch puts them back on the right), reading old messages no longer snaps you down, and a pile of chat fixes.
- 🪄 **The AI Character Creator has a Greetings step** on desktop and phone, and typing in it no longer lags on Windows.
- 📱 **The phone catches up** — message editing works again and keeps its Thinking, failed taps say why, a broken screen offers a way out, the in-chat model button switches provider, and CJK keyboards no longer send mid-word.
- 🤖 **xAI is a chat backend**, with an unofficial SuperGrok sign-in or an API key.
- 🪟 **Desktop fixes** — no more white window at start on Windows, text no longer smears while a local model works the graphics card, and a file window that fails says so.
- 🍎 **macOS 13.3 Ventura is the new floor** on the Mac; the memory-search runtime the app ships needs it.

---

## v1.4.1 — KB5069420: Cumulative Porch Update

**Released:** v1.4.1

Round two. Restart not required.

- ⏰ **Needs follow the story clock** — bars move with the time the scene says passed, not with every message.
- 🔎 **Tell the character exactly what to look up** — `/search -- the name` or `/wiki -- the name`, or force a Web or Wiki lookup from the regenerate box.
- 📚 **Export a lorebook your way**, and 🌍 **bring a character's lore into your Worlds**.
- 🚩 **Stoop: report a real person.**
- Windows pickers that no longer hang, Image Studio LoRA and ComfyUI fixes, and a pile of chat fixes.

---

## v1.4.0 — Toolbox

**Released:** v1.4.0

- 🛠️ **Waifu Coder runs OpenCode** the way the app already runs Kobold — a private binary you start, stop, and update. Same seat.
- 🔎 **They can look things up while talking** — web search rides the reply. Wiki is this character’s book. Recipe cards live in the library tools drawer for chat and Waifu.
- ⚙️ **A second local model** can sit beside chat for feelings and journal, and swap off the GPU.
- 👥 **Guests can sit without taking the house** — they take turns until you Promote that one person. A shared chat remembers who was a guest.
- 🖼️ **Image Studio uses their templates** — Comfy Create runs the graph Comfy ships (Z-Image, Qwen-Image, Flux) or one you upload. Remote Studio can be Nano or OpenRouter without moving chat’s backend.

Also in this cut: the porch mic (`/speak`, costume swap, `@Name` to call someone back), Porch Life as defaults rather than a rewrite of the open chat, pockets per person, leftover quests that go stale instead of pretending you won, drag-import of PNG and `.byaf` cards, and copy-a-reply like any other text. Opening a chat lands on the latest line, with follow-streaming as a switch. Afterglow limp lasts the first reply, then tired and comfortable follow Needs. Error banners are not saved as story. A quiet sit does not invent hunger. A lore-only place stays lore. Generic characters use they/them unless the card says otherwise.

---

## v1.3.2 — Make a Wish

**Released:** 2026-09-03 (v1.3.2)

- 🎂 **Make a wish** — birthdays now appear on character and persona cards and on The Stoop. Discussion authors also wear clear gold or blue verified checks.
- 🌍 **Worlds can skip the weather** — lorebook-only worlds can turn climate off entirely. Quiet places no longer get sunshine and rain they never asked for.
- ⚡ **Tool calls land faster** — structured evaluations recover from empty responses, retry more intelligently, and share one tools list across the prefix-sharing judges.

Fixes and improvements in the same cut: replacing a portrait keeps Journal memories, Growth Rings, quests, and RAG intact; buried swipes no longer delete later entries; forks from one-to-one chats into groups carry live pockets; regeneration keeps Realism chips and Needs deltas; scoped Needs reprocessing touches only the selected needs; and AFK turns set the speaker and clock before post-reply evaluation. Sidebar controls wrap cleanly at more sizes, light-mode readability is better, Stoop asset tokens clear on logout, and broken model downloads are rejected immediately. Dependencies and CI actions were refreshed too.

---

## v1.3.1 — Clock In

**Released:** 2026-08-26 (v1.3.1)

- 🕘 **They clock in** — occupation, which weekdays, hours on the job. Skip a turn and the banner says they're at work. A night skip lets them rest.
- 🕰️ **Time is said first, then they write** — the prompt tells them what time it is; after the reply the clock decides how much passed. Continue does not tick.
- 👤 **With you is a yes or a no** — scored after they speak, not assumed.
- 🛠️ **Built on Flutter 3.47** — current stable Flutter. macOS 12 Monterey is the floor.

Fixes and improvements in the same cut: Chat History rename no longer wipes Porch Life; Continue keeps the speaker; group gifts rewind on both sides; deleting a group or character takes diary, growth, and Data Bank with them; custom seasons on Places; gist-first memory; alternate greetings seed Realism and Needs; phone fork, sampler row, and honest Stoop groups/worlds; Tailscale login asks for the web password; light-mode paper is readable.

---

## v1.3 — Check Your Pockets

**Released:** 2026-08-16 (v1.3.0)

- 🎁 **Pockets & Wardrobe** — they have pockets, clothes, and a set-aside pile. Hand them something, take it back, they can pass it to someone else. Authors can send them into a chat already dressed and carrying things. The Journal keeps a Belongings tab of where things went. Own switch — does not need the Realism Engine.
- ✨ **AI Enhance** — grow a character from a real chat. Walks you through it, and can bring those chats along.
- 🏡 **Porch Life** — one Settings home for every living-character switch, instead of hunting them across the app.
- 🎛️ **À la carte** — Journal, Chaos / Chance Time, the story clock, Pockets, and Objectives each have their own switch. Turn on what you want. Realism Engine is no longer the master key.
- 💛 **Likes & Dislikes** — give them tastes (thunderstorms, being interrupted) and they act on them.
- 🔥 **Intimate preferences get said** — not just scored in the background.
- 🌱 **Ambitions drive their quests** — long-term goals pick the next quest instead of sitting unused on the card.
- 🌧️ **A bad day that isn't about you** — optional, off by default. They can arrive tired, hungry, or weather-beaten from their own life.
- 📦 **Take a chat with you** — export as a Front Porch chat file or SillyTavern JSONL.
- ✍️ **Impersonate on the phone** — the same wand as desktop.

---

## v1.2 — Occupy Mars

**Released:** 2026-08-01 (v1.2.0)

- 🌍 **Worlds you can author, then share.** Places have been in the app since 1.0 — what 1.2 adds is a real climate and a way to move them between installs. Rename a place's weather conditions, give them emoji and flavor, set the temperature bands, and choose the **atmosphere and gravity**. Mars no longer comes with breathable air; volcano heat and Martian cold are real to the engine, and characters feel them, dress for them, and complain about them. Finished a place? Post it to The Stoop just like a character — upload and download both work — and a new chat inherits its character's world automatically. Places travel as `.fpworld` packages, and **opening one needs Front Porch AI 1.2 or newer**; older installs can't import them.

- 🗂️ **Folders finally hold group casts.** Groups can be dragged into folders and moved through the folder hierarchy exactly like individual characters always could, including from the multi-select toolbar.

- 🏡 **Profiles and avatars on The Stoop.** Your name now opens a real profile page: your picture, when you joined, followers and lifetime stats, a bio and up to four links, with your uploads underneath as an art grid. Every other creator gets the same page. Profile pictures require a **confirmed email address**, so drive-by accounts can't post pictures at all — the same confirmation is what unlocks sharing your own cards.

- 💾 **Restoring a backup no longer needs a restart.** The app picks the restored database straight back up instead of leaving parts of itself talking to the old one. If that hand-off ever fails it tells you so and asks you to close and reopen Front Porch AI — the backup is already on disk at that point either way.

Plus the usual bug fixes and speed improvements ported down from the nightly Rawhide builds.

---

## v1.1 Series

**Date range:** 2026-07-28

**v1.1.2 — "Faces That Stick" (2026-07-28)** — Avatar and gallery fixes, plus stability polish. The starred face is now the card face everywhere, placeholders get replaced by real art, a first upload is portrait-only, and gallery deletes refresh the right tile. "Our Story" no longer spins forever when opened mid-chat. Remote-backend users no longer download a local KoboldCpp binary they will never use. Hub downloads carrying a V2 `character_book` show their lore again. Stop truly ends a turn, an out-of-character time skip owns the clock instead of double-advancing it, and needs chips stop inventing full-value changes when a baseline was missing.

**v1.1.1 — Linux hotfix (2026-07-28)** — v1.1.0 shipped without its bundled SQLite engine, so Linux users saw "libsqlite3.so is missing" and were told their database was corrupted. **No data was ever damaged** — the app simply couldn't open it, and updating fixed it. Every Linux package was affected (`.deb`, `.rpm`, AppImage, tarball, AUR); macOS and Windows never were. The release pipeline now refuses to publish a Linux build that can't reach its database engine.

**v1.1.0 — "Weather Report" (2026-07-28)** — the "Living Time" wave, brought down from the nightlies.

### What v1.1 added

- 🌦️ **Real story weather, hour by hour** — every chat gets weather that changes through the day: fog burns off mid-morning, rain rolls in after lunch, storms break in the evening. Characters feel the shift mid-conversation, see fronts coming, and dress for the cold in words rather than numbers. Real temperatures with a daily curve show on the sidebar chip, in °C or °F.
- 💤 **Dreams** — when a story night passes, your character dreams a short, hazy scene woven from their Journal memories, mood, and the weather outside. Dreams land in the diary and can resurface later.
- 📖 **"Our Story"** — a browsable milestones timeline: first bond tier, trust repaired, promises kept and broken, objectives completed, with tap-to-jump receipts. On desktop and web.
- 🤝 **Promises leave scars** — commitments either of you make go into a ledger. Kept ones warm trust, broken ones crater it, open ones color the next reply.
- 🗓️ **A real story calendar** — chats run on a genuine calendar date and clock, with seasons that follow the actual month.
- 🌱 **Ambitions** — long-term goals that surface in the sidebar and pull scenes forward.
- 👋 **They notice when you've been gone** — come back after days away and you get a "Previously on…" recap; optionally the character mentions the absence in their own voice, once.
- 📚 **Turn any chat into a story** — one tap distills a session into a Porch Stories project, with a faithful mode that forbids inventing or reordering events.
- 🎨 **Per-chat visual themes** — ten presets (Galactic, Noir, Sakura, Steampunk…) plus full color customization per chat, on desktop and web alike. Community-contributed by dazpants1.
- 🧙 **An overhauled AI character creator** — a voice-first interview that asks better questions, three-stage lorebook generation with interconnected entries, optional dice and pick macros, and a veto gate on the portrait before the expression pack spends your time.
- ✂️ **Output Sanitizer** — automatic find & replace on model output: exact text or lightweight wildcards with capture groups, per-chat overrides, optional retroactive cleanup of saved history. Community-contributed by S-A-M-F.
- 🎙️ **Bring your own Piper voices** — import a Piper voice exactly as it downloads (the `.onnx` model with its `.onnx.json` config sitting next to it) and it appears alongside the built-in voices everywhere, with no conversion step of your own. Desktop-only by design — there is no web importer. (The v1.2 notes announced this as new; it actually landed here, in 1.1.0.)
- 🧠 **Deeper memory** — memories can hide verbatim recall behind them, retrieval stops parroting your own phrasing back, and duplicates stop crowding the prompt.
- 🩹 **A batch of long-standing bugs went down** — bond scores no longer quietly inflate on re-open, stale per-chat sampler overrides are healed automatically, Chaos Mode survives the session list, the speech-rate slider works for Piper and Kokoro, and same-name imports ask "keep both or replace?" instead of clobbering.
- 📦 **macOS: one clean installer** — the signed, Apple-notarized `.pkg` became the only macOS download; the legacy unsigned `.dmg` was retired.

---

## v1.0 — Stay Awhile and Listen

**Released:** 2026-07-18 (v1.0.0)

Five months and 1,600+ commits after the first push on 2026-02-14. Everything in 1.0 had been proving itself in nightly builds for months and landed in stable at once.

- 🏡 **The Stoop — a community character hub, built right in.** Browse, share, and download character and group cards without leaving the app, or from any browser at [hub.frontporchai.app](https://hub.frontporchai.app). Whole group casts travel with their lorebooks and realism state intact. It is opt-in and 18+, and the rest of the app stays entirely local.
- 📔 **Characters keep a real diary (The Journal).** Promises made, things they learned about you, moments that mattered — each memory stamped with the feeling behind it. Strong memories linger; faint ones can resurface when the conversation drifts back near them, once memory embeddings (RAG) are switched on. You can read it, edit it, and pin what matters. Nothing ever leaks between chats.
- 🌱 **Growth Rings — character growth you can see.** Instead of silent personality rewrites, every real change becomes a visible "ring" with receipts you can tap to jump to the moment it happened. Recurring growth becomes permanent; stale growth fades into a viewable past.
- 🎭 **One chat, a cast that changes.** Turn a solo chat into a group in place with `/join`, wave someone off with `/exit` (undo included), and collapse back to a clean one-to-one. Realism, needs, and memory carry across both ways.
- 🧭 **Lorebooks work the way their authors wrote them.** Import SillyTavern, Chub, NovelAI, AgnAI and RisuAI books through a preview wizard; conditional triggers, timers, chains, variety groups, and stateful macros all actually run.
- 🖼️ **The Image Studio was rebuilt.** Pick a subject and go; generate full expression packs from one portrait with an AI quality check, paint the current scene with `/image` right in chat, use reference images with a denoise slider, and connect ComfyUI with no node graphs.
- 📸 **Send your character a photo and they see it.** Vision models react to your pictures in character, any GGUF can gain sight via its mmproj file, and a fully local Photo Understanding helper covers text-only models. No cloud.
- 📱 **The web and phone app was rebuilt** — a proper installable app in the same warm look: chat, characters, stories, images, and the full Stoop from your phone. Much faster over slow connections, and it recovers by itself after your phone sleeps.
- 🛋️ **The warm-porch redesign** — the whole app speaks one cozy design language, and light mode finally looks right everywhere.
- 🧠 **The Realism Engine got deeper and far more reliable** — readings arrive as structured tool calls on capable models so chips stop stalling, characters hear their state as natural language instead of stat dumps, group chats match one-to-one exactly, and self-chosen goals become real quests with steps.
- ☕ **Your character keeps living while you're away** — turn on Dynamic Responses (or type `/afk`) and they quietly get on with their day, with time and needs following along.
- ⚡ **Faster, and honest about what it's doing** — long local chats reply dramatically sooner, the status bar shows real progress, your sampler settings and stop strings actually reach the model, and thinking models genuinely think on local KoboldCpp.
- 💾 **Smarter local backups replaced Cloud Sync** — rolling half-hourly and daily snapshots of your database, written by the database engine itself, with one-click restore. It is a database backup, not a whole-library one: the character image files on disk are not inside it, so a restore is not a way to undo deleting a character. Old PCs without AVX2 are supported automatically too.
- 🧹 **No more Python helpers.** Text-to-speech, speech-to-text, emotion classification and memory embeddings all moved inside the app, so there is no bundled helper program left to start and you never need to install Python. The local model itself is still its own program: on the default setup Front Porch AI downloads KoboldCpp and runs it as a local server, which you start and stop from inside the app.

---

## Things Named Below That No Longer Exist

Everything from here down is a record of what shipped at the time, not a description of the app today. A few things those entries mention have since been removed, so don't go hunting for them:

- **Cloud Sync is gone.** Automatic local backups replaced it in 1.0 — rolling half-hourly and daily snapshots of the database, with one-click restore. On nightlies the Backups & Restore page opens but its contents are replaced by a notice, so there is no way to browse or roll back a snapshot there. The automatic snapshots themselves keep running.
- **The separate helper programs are gone.** Earlier versions started standalone Python and Rust programs for speech, emotion classification, and memory embeddings. As of 1.0 all of that runs inside the app itself.
- **Summary and Fact Extraction became The Journal**, a real per-chat diary. Journal memories never cross between chats.
- **Character evolution became Growth Rings**, which show you what changed and why instead of silently rewriting the character. Scenario evolution retired along with it.
- **The old six-turn time gate is gone.** The story clock now advances on every turn.
- **The unsigned macOS `.dmg` is retired.** The signed, Apple-notarized `.pkg` is the only macOS download.

---

## v0.9.9 Series

**Date range:** 2026-06-13 – 2026-06-23

**v0.9.9.1.3 (2026-06-23)** — Character creation works on the native KoboldCpp backend; generate character avatars on the local backend too; Image Studio prompt fields no longer type backwards; cleaner large-model loading with more accurate VRAM estimates.
**v0.9.9.1.2 (2026-06-21)** — AI Character Creator fully restored and overhauled (the previous stable shipped it generating fake results that never saved), reliable first message and a portable `{{char}}` macro, bulk import of Backyard AI characters, subfolder phantom-duplicate fix.
**v0.9.9.1.1 (2026-06-20)** — Windows installer fixes: correct install folder, and stable/Beta/Nightly can coexist. Much faster macOS builds.
**v0.9.9.1 (2026-06-20)** — the largest release of the series: the Image Studio, plus a big reliability pass on Realism and Needs (details below).
**v0.9.9.0.1 (2026-06-13)** — Patch for a 0.9.9 Windows installer regression: stable paths are used explicitly, and bad desktop shortcuts left by the 0.9.9 installer are removed automatically. All user data stayed safe throughout.
**v0.9.9 (2026-06-13)** — Windows build fix for an MSVC deprecation.

**Key additions in v0.9.9.1**
- 🎨 **A first-class Image Studio** — one integrated studio instead of popups and separate dialogs, with buttons for Visualize Scene, Character Portrait, Chat Background and Custom, and models, LoRAs, style, steps and CFG all configurable inside. Visualize Scene pulls the most recent messages so images match what is actually happening. (Those separate modes were folded into the rebuilt Image Studio in 1.0.)
- 🧠 **Realism and Needs got dramatically more reliable** — bond, trust and lust changes consistently appear in chips; manual Needs reprocessing is safe and non-destructive; group chats correctly track per-speaker needs, decay and scene rewards; a dedicated Needs tab in group settings with editable per-character baselines.
- ✨ **Editors got live syntax highlighting** (amber dialogue, actions, teal macros) with spellcheck and no typing lag, preserved in fullscreen. SillyTavern-style macros work inside cards, scenarios and lorebooks, and the lorebook editor is unified across the whole app.
- 📤 **Other polish** — export user personas as SillyTavern-compatible JSON, a database cleanup tool for orphaned records, 2×2 character previews on folder cards, and a fix for Windows maximized-window ghosting.

---

## v0.9.8 Stable

**Released:** 2026-05-16 (v0.9.8), with v0.9.8.0.1 and v0.9.8.0.2 the same day and v0.9.8.1 on 2026-05-19

The stable release of everything in the 0.9.8 beta series below:

- Character Expressions (ONNX and LLM powered).
- Significant Realism Engine improvements — bond widened to ±300, arousal to ±100, and far more reliable evaluations.
- A robust Kokoro text-to-speech worker pool with reliable verbatim narration.
- `.kcpps` preset support and centralized context management.
- Custom chat backgrounds, Google Fonts, per-character bubble colors.
- Full hybrid local and remote API support (OpenRouter, Nano-GPT and friends).

**v0.9.8.1 (2026-05-19)** — a focused point release: fixed an avatar-change crash on read-only filesystems, made the (since-removed) Cloud Sync page functional, hardened story generation against odd number formats from LLMs, stripped emoji from text-to-speech, and made Test Voice respect the "only narrate quotes" setting.

---

## v0.9.8-Beta Series

**Initial Beta Release:** 2026-04-25 (v0.9.8-Beta)  
**Latest Tagged Beta:** v0.9.8-Beta12 (2026-05-12)  
**Status:** Superseded by [v0.9.8 Stable](#v098-stable)

This series introduces the largest set of user-facing features since v0.9.0 and includes extensive under-the-hood refinements, especially to the Realism Engine and hardware compatibility.

### Major Features (from README "What's New")

- **🎭 Character Expressions** — Live emotion-driven avatar swapping.  
  Dual-path classification (fast local ONNX distilbert model or full Realism Engine LLM path). In-app one-click download of the ONNX classifier with progress overlay. Supports any SillyTavern-compatible expression pack (26 emotion categories). Sidebar or fullscreen cinematic modes with intelligent fallback.

- **⚡ KoboldCpp Performance & Control** — Flash Attention, Context Shift, mlock, explicit `--usecublas` GPU ID, and Prefill Batch Size now enabled by default where appropriate. New collapsible **Advanced Launch Options** panel in Settings. RTX 50-series (Blackwell) GPU detection fixed. ~20–40% faster generation on supported hardware.

- **🔒 True Beta/Stable Isolation** — Separate data directory, preference namespace, and update-check logic. Optional one-time copy of stable database on first beta launch.

- **.kcpps Preset Support & Context Management** — Load `.kcpps` launch presets from KoboldCpp. When a preset is active, context size and several other generation parameters are controlled by the preset (UI dims and shows explanatory tooltip). Centralized in `StorageService.contextSize`.

- **Other Notable Additions**
  - Custom chat background image uploader with per-chat persistence.
  - Google Fonts picker for chat text styling.
  - Per-character chat bubble color persistence (survives PNG export).
  - Expandable Scenario field and improved persona editor in Character Creator.
  - KoboldCpp log viewer and backend lifecycle improvements.

### Later Changes (post-v0.9.8-Beta12, on the 0.9.8-Beta branch)

These changes landed on the beta branch after the last tagged beta of the series.

**Fixes**
- Prevented runtime crash in `Tooltip` widgets ("Either `message` or `richMessage` must be specified") when no `.kcpps` preset was active (multiple files: settings_page.dart, character_creator_page.dart, chat_settings_dialog.dart, model_settings_dialog.dart).
- Realism Engine: increased eval token limits for thinking models (Qwen3 etc.), hardened JSON output params, fixed interruption handling during regeneration, proper cancellation/abort paths, and spatial awareness fixes when passage of time is disabled.
- Bond slider ranges and stale clamps updated to ±300 to match the character creator; short-term bond tier naming aligned. (Trust has always been on its own narrower ±100 scale, and still is.)
- Arousal delta cap and threshold scaling improved; arousal bar display fixes.
- Various UI: log text copyable, .kcpps preset validation before start, session picker and background edit widget tree fixes.
- RAG/lorebook: constant entries now persist correctly, improved deduplication and wildcard/word-boundary matching.
- macOS: bundle name fixes for Metal shader compilation; proper DMG packaging in CI. (The unsigned `.dmg` was retired in v1.1 — macOS now ships a signed, notarized `.pkg` only.)
- CI/build: multiple YAML indentation and packaging fixes (removed Windows zip from matrix, proper beta/stable release workflows).

**Improvements**
- Consolidated all context size logic and `.kcpps` preset parsing into `StorageService`.
- Realism Engine escape hatch and better one-shot eval handling for remote APIs (system prompt separation for impersonate).
- UI/UX: make Scenario field expandable, UI Settings dialog scrollable, improved hover tooltips on realism chips, numeric input boxes alongside sliders in chat settings.
- Persona/description fields consolidated; Author's Note moved for better visibility.

**Documentation & Maintenance**
- Extensive cleanup of accidental files, gitignore updates (`.opencode`, `.sisyphus`).
- Continued test coverage and analyzer warning reduction.

---

## v0.9.7 Series

**Date Range:** 2026-04-06 – 2026-04-21

A focused series of stability and polish releases, heavily centered on the Realism Engine, character editor, and web UI parity.

**v0.9.7.8 (2026-04-21)** — Release v0.9.7.8 — character description fix + web UI overhaul  
**v0.9.7.7 (2026-04-19)** — Release v0.9.7.7  
**v0.9.7.6 (2026-04-15)** — Global realism toggles, time anomaly reactions, and character description fixes  
**v0.9.7.5 (2026-04-13)** — Character editor redesign, editable Realism Engine, stability fixes  
**v0.9.7.4 (2026-04-13)** — Character generation pipeline stability & NSFW interview  
**v0.9.7.3 (2026-04-10)** — Learned Facts overhaul, Web UI creator parity, phased Realism Engine recovery  
**v0.9.7.2** — Inserted "What's New" notes and related fixes  
**v0.9.7.1 (2026-04-08)** — Realism Engine prompt overhaul, Chaos Mode timing rework, KoboldCpp stability  
**v0.9.7 (2026-04-06)** — Windows build fix (spell_check_plugin)

**Themes across the series**
- **Realism Engine** — Prompt engineering, recovery phases, global toggles, time anomaly handling, passage-of-time respect, baseline preservation on regeneration.
- **Character Tools** — Major editor redesign, description fixes, preservation of realism extensions on create/edit/duplicate.
- **UI & Creator** — Promote AI Character Creator to sidebar, web UI feature parity, numerous stability fixes in generation pipeline.
- **Build & CI** — Analyzer noise reduction (574 → 268 issues), Dependabot updates, test additions for ChatService, Realism state, and integration layers.
- **Story / Novel** — `StoryPipelineService` recreation on backend change.

---

## v0.9.6 Series

**Date Range:** 2026-03-27 – 2026-04-06

**v0.9.6 (2026-03-31)** — Release v0.9.6: Local Image Gen, Easy Mode Character Creator, and UI Updates  
**v0.9.6.6 (2026-04-06)** — Documentation and restructuring updates  
**v0.9.6.5 (2026-04-06)** — Dependabot + docs updates  
**v0.9.6.4 (2026-04-05)** — Windows spellcheck / ODR build bypass  
**v0.9.6.3 – v0.9.6.1** — Patch releases for character generator web server, file handling, and minor fixes.

**Key Additions**
- Local image generation backends (A1111, Forge, SDNext, Draw Things) with live model switching, LoRA support, and per-generation model selection.
- "Easy Mode" improvements and web UI parity for character creator and Porch Stories.
- Numerous fixes around image gen avatars, crop callbacks, and provider ordering.

---

## v0.9.0 – v0.9.5

**v0.9.5 (2026-03-27)** — Porch Stories: AI Novel Generator  
  Five-stage autonomous pipeline (concept → outline → draft → edit → publish) with skeuomorphic reader and audiobook TTS read-along. Distills character chats into coherent story timelines.

**v0.9.4.1 (2026-03-24)** — Crop library API compatibility update.

**v0.9.3.4 – v0.9.3.1 (March 2026)** — macOS file picker / updater / installer fixes; TTS auto-play and configurable endpoints.

**v0.9.3 (2026-03-15)** — Preserve four-part version display in UI.

**v0.9.2 (2026-03-14)** — Character evolution, user persona injection, a separate Rust embedding server for RAG memory, TTS fixes, RAG memory improvements. (That embedding server was retired in 1.0 — embeddings now run inside the app, and character evolution became Growth Rings.)

**v0.9.1 (2026-03-11)** — CI / Node.js 24 compatibility updates.

**v0.9.0 (2026-03-09)** — First stable release under AGPL-3.0 (earlier versions were GPLv3).  
  Merged alpha work including the full **AI Character Creator** (quick concept → complete V2 card, alternate greetings, lorebook auto-gen, editor passes: Anti-Puppet, Consistency, Quality Polish).

**v0.9.0-alpha3 (2026-03-05)** — CivitAI integration for image model search/download.  
**v0.9.0-alpha2 (2026-03-03)** — AI Character Creator, multi-tone greetings, editor passes, KoboldCpp model manager.  
**v0.9.0-alpha1** — CI version sync fixes for `app_version.dart`.

---

## v0.8 Series

**v0.8.3 / v0.8.2 (early March 2026)** — Backports of Linux segfault fixes, .desktop shortcuts, icon, and settings rename from the 0.9 alphas. Character data loss prevention on folder operations.

**v0.8.1 (2026-02-27)** — Fix for custom install directory breaking database.

**v0.8.0 (2026-02-27)** — Stable release: process cleanup, cloud sync reliability, orphan PNG cleanup.

**v0.8.0-beta series (Feb 2026)**  
- XTC sampler, persona cloud sync, Director Mode (multi-character group chat control).  
  (Cloud Sync was removed in 1.0 — automatic local backups replaced it.)  
- Backyard AI (.byaf) importer.  
- Model loading status, right-click context menus, smarter stop sequences, buffer duration settings.  
- ROCm GPU support, Linux process shutdown fixes, Ko-fi integration.

---

## Earlier Versions (v0.7 and below)

Rapid early development focused on core functionality.

- **v0.7.2 / v0.7.2.1 (2026-02-23)** — Custom models folder with safe recursive scanner, cross-platform "Open Folder", fixes for character folder display.
- **v0.7.1 (2026-02-22)** — CI path fixes for PyInstaller.
- **v0.7.0 (2026-02-19)** — Multi-engine TTS debut (Kokoro local 50+ voices, OpenAI, Piper lightweight fallback).
- **v0.6.1 (2026-02-19)** — Version display fixes, AppImage self-update, impersonate revamp, context size controls in chat settings.
- **v0.6.0 / v0.5.x (Feb 2026)** — Expandable fields, alternate greetings, example dialogues in edit dialog; installer and packaging refinements.
- **v0.0.4 series (2026-02-17)** — External API support, swipe navigation, thought chip, Continue button, chat import/export, persona titles.
- **v0.0.3 series (2026-02-16)** — Early sidebar UI fixes, Alt Greetings UI, smooth output buffer documentation.
- **v0.0.1 – v0.0.2 (2026-02-14/15)** — Initial public releases, macOS rework, CI/CD Windows build path fixes.

These early versions established the foundation: V2 character card support, local KoboldCpp integration, basic chat with rich text, persistent sessions, and the beginning of the Realism Engine and RAG memory features.

---

## How to View Full Changelog

```bash
# View commits between two tags (example)
git log v1.1.2..v1.2.0 --oneline

# List all tags (version-sorted)
git tag -l | sort -V

# Show the tag annotation/message for a specific release
git show v1.2.0

# Full diff between any two points
git log --oneline v1.0.0..HEAD
```

You can also browse the [commit history](https://github.com/linux4life1/front-porch-ai/commits/) or [Releases](https://github.com/linux4life1/front-porch-ai/releases) directly on GitHub.

---

*This page covers stable releases through v1.2.0 (August 2026). Nightly Rawhide builds and the full per-release detail are on [GitHub Releases](https://github.com/linux4life1/front-porch-ai/releases).*
