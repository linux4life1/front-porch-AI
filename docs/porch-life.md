# Porch Life

The living-character **defaults** live in **Settings → Porch Life**. Not General. Clock In is on the character card. AFK and RAG live in the chat sidebar.

**Realism Engine is not the master key.** Journal, the story clock, Chaos, Pockets, and Objectives each have their own switch. Turn on what you want. New chats pick up those defaults. An open chat can still override most of them on the sidebar line they control, or in Group Settings for a group.

**Realism Engine, Needs and Afterglow allow, they don't switch on.** With one of these rows off, no chat runs it, and each chat's own switch greys out with a note that points to Porch Life (Afterglow's hides) but keeps its choice. With it on, each chat's own switch decides, and the character's card (or the group) only sets how new chats start. Turning one of them on asks whether to turn it on in the chats that have it off; that switch starts off. Details: [Realism Engine → Turning It On](realism-engine.md#turning-it-on). **Passage of Time** is the exception: Settings → Porch Life is the only live clock switch. On means every open chat's clock runs. Off pauses them immediately.

**18+ themes** is Settings → **General**. Off hides After Dark and intimate card fields. It does not erase what you already set.

**AI Enhance** is not on this tab. Home → right-click a character.

The numbers, moods, and needs deep-dive is the [Realism Engine guide](realism-engine.md). This page is the switches and the clock.

---

## The rows

| Row | Needs | What it does |
|---|---|---|
| **Realism Engine** | — | Allows mood, bond, trust, lingering feeling in every chat. On unless you turn it off. Off: no chat runs it; each chat keeps its own switch. |
| **Start every new chat with Realism** | Realism Engine | New one-on-one chats start with Realism on even when the card doesn't ask. Off by default. Groups don't use it: the new-group wizard starts a group with Realism on, a group made from a one-on-one chat copies that chat's choice, and Edit group can set it off for new chats. |
| **Needs** | Engine, to turn a need into a mood | Allows hunger, bladder, energy, social, fun, hygiene, comfort. Each chat has its own Needs switch. |
| **Passage of Time** | A model (see clock below) | Story clock. Own switch. |
| **Story Weather** | Passage of Time | Sky from the *story* date. °F is display-only under this. |
| **Temperatures in °F** | Weather | Display. Characters still get weather in words. |
| **The Journal** | — | Memory cards + “where we are,” per chat. |
| **Dreams** | Journal **and** Time | 🌙 after a story night. |
| **Promises** | Engine | Kept / broken / hanging. |
| **Pockets & Wardrobe** | — | Clothes and carried things. Extra model call when inventory changes. |
| **Hand things between characters** | Pockets | Group pass. |
| **Standing Mood** | Engine | A bad day that is not about you. |
| **Inner Life** | Engine | With Realism on, let a character carry up to two feelings beneath the main mood. Uses the existing mood reading. Off by default. |
| **Show inner feelings** | Display | Reveal those feelings in Character State. Turning this off keeps the simulation running. |
| **Growth Rings** | Engine | They change over a long story. Optional review dialog before apply. |
| **Objectives** | — | Goals. |
| **Ambitions** | — | Long-held wants (card chips + engine). |
| **Notice new characters** | — | Offer to add someone the story named. `/scan` still works if this is off. |
| **Planner** | Time + Objectives + Journal | They plan; you add or delete the line. |
| **Chaos Mode** | — | Chance Time events. |
| **Welcome-back recap** | — | Banner after a long real-world gap. Coarse (“a few days”). |
| **Character notices your absence** | Recap | One in-character mention. Off by default. Never guesses what you were doing. |
| **Afterglow** | 18+ themes, Engine | Allows desire that settles after a scene. Each chat has its own Afterglow switch. Old name: NSFW Cooldown. |
| **Acts on desires** | 18+ | Card intimate prefs are said and acted on, not only scored. |

---

## Passage of Time

The story has **its own clock**. It is not your wall clock. It is **not allowed** to follow today’s real date when you reopen the chat.

### Turn it on

Settings → Porch Life → **Passage of Time** is the only live clock switch. On means the clock runs in every open chat. Off pauses them immediately.

| Realism Engine | Clock |
|---|---|
| **On or off** | Passage of Time on is enough. The Porch Life row is the only control. |

### Auto (after each reply)

1. You send. They reply.
2. **After** the reply, the app asks: how many minutes did that beat take?
3. The clock moves. The next speaker is told the new time.

- Cap: **180 minutes (3 hours)** per turn. Bigger jumps are **skips**.
- A normal send always moves at least **1–2 minutes**. Same moment needs an explicit continuous instant.
- Failed / garbage eval: **+2 minutes**, same as a bare 0. The chip names those minutes.
- Still stuck after **12 turns**: snap to the next period.
- **Continue does not tick.**
- **Regenerate / swipe** rewind to `story_clock_before`, then judge again (no double advance).
- **Group:** one clock for the scene, guests included.

Sidebar: **Morning · 9:00 AM** and **Wed, Mar 3 · Day 3**.

| Period | Lands around |
|---|---|
| Dawn | 6:00 |
| Morning | 9:00 |
| Late morning | 11:30 |
| Afternoon | 2:30 |
| Evening | 6:30 |
| Night | 10:30 |

Past midnight = next **story** day.

Opening date/time is on the **character card** (new chats only). Existing chats keep the clock they already have.

### Skip time

Auto will never jump a week. Skip instead.

1. **Type it** — `(OOC: several hours later)`, `[OOC] skip ahead`, `OOC: time skip`, “a few hours”, “hours later”, “the next morning”, “the next day”, “a week later”, “next week”, “a month later”, “slept through the night”, “sleep until morning”, “woke up”.

   “Let's go to bed” is a **scene**, not a skip. A **finished** night is. Night skip lands **morning** (energy can recover a bit; hunger/bladder stay). Time-skip chip on the next reply.

2. **‹ ›** next to the date — one period.

3. **Tap the date** → **Story Calendar** — set day and time. Marked days have memories.

AFK story-time pace (hours / half day / full day) is the Dynamic Responses gear, not the calendar.

### Clock not moving?

1. Passage of Time on in Settings → Porch Life.
2. Passage of Time on is enough, engine on or off.
3. You hit Continue.
4. No model running — auto time *is* an AI question.
5. You wanted a 6-hour jump — skip.

Short version: [FAQ](faq.md#how-does-time-work).

---

## Birthdays

Year, month, and day on the **character** (Porch Life chips) and on your **persona** (the Persona page, Speak as…, and the phone Settings persona editor). February 29 is not allowed.

Age and “how many days” follow the **story calendar**, not your wall clock. The Journal keeps **one** card per person (`I'll be 28` becomes `I'll be 29` next year — it does not duplicate). That card heats up in the two weeks before; it is a background thought, not a shopping list. Quiet days far from a birthday do not rewrite the card, and neither does Continue — heat only moves once the story date is inside those two weeks, on the day, or the two days after. A cake or present in Pockets is a gift if you actually hand it over.

Objectives: inside those two weeks they may get a frozen outing from their likes. Up to four side quests, so both birthdays can plant without kicking yours. Planner Today is not used — both birthdays live in the Journal, so they can fall on the same day. Off = they can still know the date from the diary when Journal is on.

## Clock In

Occupation, weekdays, hours — on the character **Details** tab.

Skip a turn during a shift → “at work” banner. That banner uses the **story** clock. Night skip lets them rest. **With you** is scored after they speak — they can be at work and still talking.

Change hours, skip to after the shift, or turn occupation off. Not a bug.

---

## Pockets & Wardrobe

Own switch. Does **not** need the engine.

Wear, carry, set aside. Hand them something; take it back; in a group, **Hand things between characters** lets them pass it.

Card chips (worn / carrying) **seed** a new chat. The switch still has to be on in the chat. Journal → **Belongings** is the ledger. Per-item editor: name, notes, worn vs carried.

If they “forget” an object, check the switch and Belongings before blaming the model.

---

## Reprocess Needs

Needs history can get out of date if you turned Needs on mid-chat or an eval went bad. **Reprocess Needs Deltas** rebuilds that history from the existing conversation. It does not start a new chat.

---

## Growth review

If **Review growth before it applies** is on, proposed Growth Rings wait on a checkbox dialog. Nothing writes until you approve.

---

## See also

- [FAQ living characters](faq.md#where-did-the-switches-go)
- [Realism Engine](realism-engine.md)
- [Chatting](chatting.md)
