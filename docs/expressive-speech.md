# Expressive speech

Open **Settings → Voice & Media → Text-to-Speech**. Turn on speech and choose a mode. **Automatic** is a good place to start for existing chats. With ZONOS3 installed, **Hear example** plays a short line in your default voice. Use the speaker on a message to hear the character's own voice.

- **Off** is the default. The usual narration filters apply. Existing cues may be read aloud.
- **Automatic** uses the words, nearby narration and any explicit cues already present. For example, in *“Stay close,” she whispered.* the quoted words get quieter. When the local emotion classifier is already installed in the native model folder or a legacy snapshot, Automatic can also use it on dialogue. Otherwise it uses simple English hints. This feature never downloads the classifier.
- **Directed** asks the chat model to add occasional delivery cues when the prompt allows additions. The model can skip them. Cues appear in chat and remain part of the saved message. You can also add them yourself when editing a line. No past messages are rewritten.

**Intensity** adjusts the strength of the delivery. Start in the middle and reduce it if the voice changes too much. At 0% the speech stays neutral and recognized cues are skipped. Turning expression off restores the original text handling.

## Try these lines

| Message | What to listen for |
| --- | --- |
| `*whispers* "Don't move." "All clear!"` | The first quote is whispered. |
| `"[happy] You came! [neutral] We should go."` | The voice returns to normal partway through. |
| `"Please <<slow: take your time>> here."` | A slower phrase with a return to the previous delivery. |
| `"I said ^^today^^. [[pause 500]] Ready?"` | Emphasis, then a short pause on ZONOS3. |

Use brackets for tone and pacing, such as `[happy]`, `[angry]` or `[slow]`. Lowercase actions like `*whispers*`, `*shouts*` and `*laughs*` also work at the start of a line, sentence or quote. You can wrap one complete quote in a cue, as in `<<whisper: "Stay close.">>`. The next quote gets its own delivery.

To talk about a cue, escape it as `\[slow\]` or `\[[happy]]`. In Automatic and Directed, cues inside Markdown code have no effect on delivery. For example, `` `moods[happy](value)` `` keeps both the brackets and the argument. In a live call, close inline code promptly. After 8,192 UTF-16 code units without a closing delimiter, playback treats the opening backticks as ordinary text.

Italic adjectives such as `*slow*` remain part of the sentence unless you hide asterisk text. A direction lasts to the end of its quote, a new direction such as `[neutral]`, or the end of the reply.

Call audio uses the text available so far. A later sentence cannot change words already played. If you hide narration between asterisks, close each aside and leave a space before the next word. In live calls, a missing closing asterisk delays that passage. After 8,192 UTF-16 code units without a closing mark, playback treats the unfinished aside as ordinary text. Split very long asides into shorter ones. With **Only quotes** enabled, put spoken words inside double quotes. Use explicit cues for short, ambiguous or non-English lines. Delivery is approximate and can differ across voices.

For predictable timing, leave a space between a hidden action and a parenthesis. For example, write `*She pauses* (quietly) "Stay close."`. In a call, a phrase such as `qty*(cost)` inside an action can delay playback while the app looks for the closing asterisk. Common delivery words like `(quietly)` before dialogue and italic function names like `*f*(x)` have their usual prose meaning. Use `×` for multiplication if the text could be read either way.

Inline Markdown links normally read their label and skip the destination and title. A quotation immediately inside the parentheses, as in `[[whispers]]("Stay close.")`, counts as dialogue. To give a link a title, put its destination first, as in `[Guide](guide.html "Reference")`. Close links promptly in live calls. A live call can release an unfinished label after 8,192 UTF-16 code units and an unfinished destination or title after 16,384. The text then plays as ordinary speech. A malformed or unusually long link can be read aloud or sent to a connected speech provider.

## Which engines can use cues?

- **ZONOS3 Mini** uses local delivery and emotion controls with the selected character voice and accent. It can insert up to four pauses of at most two seconds per passage. It skips sound cues such as `[laughs]`. The updated runtime and verified steering data are required for changes of tone. If unavailable, delivery falls back to ordinary speech.
- **ElevenLabs v3** receives audio tags such as `[whispers]`, `[laughs]` and `[sighs]`. Pause lengths are approximate.
- **OpenAI** accepts separate delivery instructions when the configured model is `gpt-4o-mini-tts`. A change of tone may start another billed request. The existing provider connection keeps its configured model. [OpenAI plans to retire its Speech API models on January 6, 2027](https://developers.openai.com/api/reference/resources/audio/subresources/speech/methods/create/). Other compatible services may differ.
- **Other engines** read the words and skip recognized controls in the two active modes. Ordinary bracketed prose is preserved. Only a limited cue vocabulary is recognized.

Using a connected provider sends speech text and supported cues or instructions to that provider. A local saved voice stays on the host. Changing the delivery mode never switches providers.
