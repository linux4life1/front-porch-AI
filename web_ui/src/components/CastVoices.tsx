// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useEffect, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { api } from '../api/client';
import { CreateVoiceButton } from './voiceMedia/CreateVoice';
import { useCharacterVoices } from './voiceMedia/useCharacterVoices';
import { voiceDraftId, voiceCreationUrl, type PendingVoice } from './voiceMedia/voiceCreationApi';
import type { ZonosAccent } from './ZonosAccentFields';
import { playCast } from './zonosSpeech';
import '../styles/cast-voices.css';

type Role = { id: string; name: string; aliases: string; voice: string };
type Picks = Record<string, string>;
export type VoiceCast = { version: 1; mode: string; roles: Role[]; opening: Picks };
type Model = {
  cast: VoiceCast; preset?: VoiceCast; baseline?: string; picks?: Picks;
  dialogue: { key: string; text: string; name?: string; role: string; automatic?: string }[];
  suggestions: string[]; visible?: string;
};
type Props = {
  suggestion?: string; speechRef?: string; text: string; value?: VoiceCast;
  card?: { name: string; scenario: string; description: string; personality: string };
  accent?: ZonosAccent | null; narrator?: string; onChange?: (cast: VoiceCast) => void;
};
const endpoint = '/api/voice/cast';
const initial: VoiceCast = { version: 1, mode: 'fixed', roles: [], opening: {} };
const modes = { fixed: 'Assigned voices only', suggest: 'Suggest new speakers', auto: 'Auto-assign existing voices', narrator: 'Narrator only' };
const problem = (reason: unknown) => reason instanceof Error ? reason.message : 'Could not update cast voices.';

export function CastButton(props: Props) {
  const [opened, setOpened] = useState(false);
  const count = props.value?.roles.length;
  return <>
    <button type="button" className={props.speechRef ? 'icon-btn' : 'settings-btn cast-launch'} title={props.suggestion ? 'Cast voices · Add ' + props.suggestion : 'Cast voices'} aria-label="Cast voices"
      onClick={() => setOpened(true)}>{props.speechRef ? <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" aria-hidden="true">
        <circle cx="8" cy="8" r="3" /><path d="M2 20v-2q0-4 6-4t6 4v2M15 6q4 3 0 6M18 3q7 6 0 12" />
      </svg> : 'Cast voices' + (count ? ' (' + count + ')' : '')}
      {props.suggestion && <span className="cast-suggestion" aria-hidden="true">+</span>}</button>
    {opened && createPortal(<CastDialog {...props} close={() => setOpened(false)} />, document.body)}
  </>;
}

function CastDialog({ value, speechRef, text, narrator, accent, card, onChange, close }: Props & { close: () => void }) {
  const dialog = useRef<HTMLDialogElement>(null);
  const { voiceStatus, retryVoices, voiceNotice } = useCharacterVoices('cast');
  const [start, setStart] = useState<Model>();
  const [draft, setDraft] = useState<VoiceCast | undefined>(speechRef ? undefined : value ?? initial);
  const [picks, setPicks] = useState<Picks>({});
  const [expanded, setExpanded] = useState('');
  const [plan, setPlan] = useState<Model>();
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const saving = useRef(false);
  const player = useRef<ReturnType<typeof playCast> | null>(null);
  const [playing, setPlaying] = useState(false);
  const chat = !!speechRef;
  const cast = draft ?? initial;
  const selection = chat ? picks : cast.opening;
  const voices = voiceStatus?.characterVoices ?? [];
  const { name, scenario: setting, description, personality } = card ?? {};
  const data = { speechRef, text, narrator, cast, picks, baseline: start?.baseline, name, setting, description, personality };
  useEffect(() => {
    const element = dialog.current!;
    element.showModal();
    return () => { player.current?.stop(); element.close(); };
  }, []);
  useEffect(() => {
    if (!speechRef) return;
    let active = true;
    void api.post<Model>(endpoint, { speechRef }).then((model) => {
      if (!active) return;
      setStart(model); setDraft(model.cast); setPicks(model.picks ?? {}); setPlan(model);
    }, (e) => { if (active) setError(problem(e)); });
    return () => { active = false; };
  }, [speechRef]);
  useEffect(() => {
    if (!draft || draft.roles.some((r) => !r.name.trim())) return;
    let active = true;
    const timer = setTimeout(() => {
      void api.post<Model>(endpoint, { speechRef, text, narrator, cast: draft, picks, name, setting, description, personality }).then(
        (next) => { if (active) setPlan(next); },
        (e) => { if (active) setError(problem(e)); },
      );
    }, 180);
    return () => { active = false; clearTimeout(timer); };
  }, [draft, speechRef, text, narrator, picks, name, setting, description, personality]);

  function change(fields: Partial<VoiceCast>) {
    setError(''); setDraft((last) => last && { ...last, ...fields });
  }
  function update(role: Role, fields: Partial<Role>) {
    change({ roles: cast.roles.map((r) => r.id === role.id ? { ...r, ...fields } : r) });
  }
  function choose(next: Picks) {
    if (chat) setPicks(next);
    else change({ opening: next });
  }
  function add(name = '') {
    const id = voiceDraftId();
    change({ roles: [...cast.roles, { id, name, aliases: '', voice: '' }] });
    setExpanded(id);
  }
  async function run(action: () => Promise<void>) {
    if (saving.current) return false;
    saving.current = true;
    setBusy(true); setError('');
    try { await action(); return true; }
    catch (e) { setError(problem(e)); return false; }
    finally { setBusy(false); saving.current = false; }
  }
  function save(reset = false) {
    void run(async () => {
      if (chat) await api.post(endpoint, reset ? { speechRef, baseline: start?.baseline, action: 'save', reset } : { ...data, action: 'save' });
      else {
        const preview = await api.post<Model>(endpoint, data);
        const keys = new Set(preview.dialogue.map((line) => line.key));
        const opening = Object.fromEntries(Object.entries(cast.opening).filter(([key]) => keys.has(key)));
        onChange?.(cast.mode === 'narrator' ? cast : { ...cast, opening });
      }
      close();
    });
  }
  async function preview() {
    if (player.current) { player.current.stop(); return; }
    setPlaying(true); setError('');
    try {
      const audio = player.current = playCast({ ...data, zonosAccent: accent }, setError);
      await audio.finished;
    } catch (e) { setError(problem(e)); }
    finally { player.current = null; setPlaying(false); }
  }
  async function design(role: Role, take: PendingVoice | null) {
    if (!take) return false;
    if (!window.confirm('Save voice to library? This uses one of 64 shared voice slots. The voice stays in the library even if you cancel the cast edit.')) {
      await api.post(voiceCreationUrl + '/discard', { ...take, target: 'cast' }).catch(() => undefined);
      return false;
    }
    return run(async () => {
      const result = await api.post<{ voice: string }>(voiceCreationUrl + '/cast', { ...take, target: 'cast' });
      update(role, { voice: result.voice });
      retryVoices();
    });
  }
  function invite(role: Role) {
    if (!window.confirm('Invite ' + role.name + '? The matching library character will join as a guest and take a turn. Use Promote on their avatar for full membership.')) return;
    void run(async () => {
      await api.post(endpoint, { speechRef, baseline: start?.baseline, role: role.id, action: 'invite' });
      close();
    });
  }

  return <dialog ref={dialog} className="cast-voices" aria-label="Cast voices" onClick={(e) => e.stopPropagation()}
    onKeyDown={(e) => e.stopPropagation()} onCancel={(e) => { e.preventDefault(); if (!busy) close(); }}>
    <h2>Cast voices</h2>
    <section>
      <p>{chat ? 'Changes apply to this chat. Assigning a voice leaves the story unchanged.' : 'New chats start with these voices. The narrator reads unassigned lines.'}</p>
      {voiceNotice}
      {draft && <fieldset disabled={busy}>
        <label>Playback<select value={cast.mode} onChange={(e) => change({ mode: e.target.value })}>
          {Object.entries(modes).map(([key, title]) => <option value={key} key={key}>{title}</option>)}
        </select></label>
        {cast.mode === 'auto' && <small>New speakers use available stock voices. Choose personal recordings manually.</small>}
        {cast.roles.map((r) => {
          const current = voices.find((v) => v.id === r.voice);
          const open = r.id === expanded;
          const title = r.name.trim() || 'New speaker';
          const label = current?.name ?? (r.voice ? 'Unavailable · choose a replacement' : 'Narrator');
          return <div className="cast-row" key={r.id}>
            <button type="button" className="cast-heading" aria-expanded={open} onClick={() => setExpanded(open ? '' : r.id)}>
              <span>{title}<small>{label}</small></span><span aria-hidden="true">{open ? '⌃' : '⌄'}</span>
            </button>
            {open && <div className="cast-fields">
              <label>Speaker<input autoFocus={!r.name} maxLength={64} value={r.name} onChange={(e) => update(r, { name: e.target.value })} /></label>
              <label>Aliases (comma-separated)<input maxLength={256} value={r.aliases} onChange={(e) => update(r, { aliases: e.target.value })} /></label>
              {plan?.suggestions.slice(0, 8).map((name) => <button type="button" className="settings-btn" key={name}
                onClick={() => update(r, { aliases: [r.aliases, name].filter(Boolean).join(', ') })}>Use {name} as an alias</button>)}
              <label>Voice<select value={r.voice} onChange={(e) => update(r, { voice: e.target.value })}>
                <option value="">Narrator</option>
                {r.voice && !current && <option value={r.voice}>{label}</option>}
                {voices.map((v) => <option key={v.id} value={v.id}>{v.name}</option>)}
              </select></label>
              <CreateVoiceButton target="cast" accent={null} pending={null} characterName={title} voiceStatus={voiceStatus}
                saveAction="Save voice" refresh={retryVoices} onChange={(take) => design(r, take)} />
              <div className="cast-actions">
                {start?.cast.roles.some((s) => s.id === r.id && s.name === r.name && s.aliases === r.aliases) &&
                  <button className="settings-btn" type="button" onClick={() => invite(r)}>Invite guest</button>}
                <button type="button" className="settings-btn" onClick={() => {
                  change({ roles: cast.roles.filter((s) => s.id !== r.id) });
                  choose(Object.fromEntries(Object.entries(selection).filter(([, id]) => id !== r.id)));
                }}>Remove speaker</button>
              </div>
            </div>}
          </div>;
        })}
        {cast.roles.length < 32 && <div className="cast-actions">
          <button type="button" className="settings-btn" onClick={() => add()}>＋ Add speaker</button>
          {plan?.suggestions.slice(0, 8).map((name) => <button className="settings-btn" key={name} type="button" onClick={() => add(name)}>Add {name}</button>)}
        </div>}
        <h3>{chat ? 'This reply' : 'Opening message'}</h3>
        <p className="cast-text">{(plan?.visible ?? text) || 'Write the opening in Dialogue to preview it here.'}</p>
        {!voiceStatus?.ttsEnabled && <small>Enable text-to-speech in Voice &amp; Media to listen.</small>}
        <button type="button" className="settings-btn" disabled={!voiceStatus?.ttsEnabled || !text} onClick={preview}>
          {playing ? 'Stop' : chat ? 'Preview reply' : 'Preview opening'}
        </button>
        {plan?.dialogue.map((line) => <div key={line.key} className="cast-line">
          <p>{line.text}</p>
          <label>Assign speaker<select value={selection[line.key] ?? '?'} onChange={(e) => {
            const next = { ...selection };
            if (e.target.value === '?') delete next[line.key]; else next[line.key] = e.target.value;
            choose(next);
          }}>
            <option value="?">Automatic · {line.automatic || 'Narrator'}</option>
            <option value="">Narrator</option>
            {cast.roles.map((r) => <option key={r.id} value={r.id}>{r.name || 'New speaker'}</option>)}
          </select></label>
        </div>)}
        {chat && <button className="settings-btn" type="button" onClick={() => save(true)}>Reset cast and this reply</button>}
      </fieldset>}
    </section>
    {error && <div role="alert">{error}</div>}
    <footer>
      <button type="button" className="settings-btn" disabled={busy} onClick={close}>Cancel</button>
      <button type="button" className="settings-btn primary" disabled={busy || !draft} onClick={() => save()}>{chat ? 'Save for chat' : 'Apply voices'}</button>
    </footer>
  </dialog>;
}
