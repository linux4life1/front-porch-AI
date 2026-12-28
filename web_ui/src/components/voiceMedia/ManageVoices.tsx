// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useEffect, useId, useRef, useState } from 'react';
import { api } from '../../api/client';
import { voiceCreationUrl, voiceNameProblem } from './voiceCreationApi';

type Voice = { id: string; name: string; rawName: string; usage: string; locations: string };
const url = voiceCreationUrl + '/library';

export function ManageVoices({ changed }: { changed?: () => void }) {
  const dialog = useRef<HTMLDialogElement>(null);
  const heading = useId();
  const nameInput = useRef<HTMLInputElement>(null);
  const cancel = useRef<HTMLButtonElement>(null);
  const done = useRef<HTMLButtonElement>(null);
  const actions = useRef(new Map<string, HTMLButtonElement>());
  const restore = useRef<string | null>(null);
  const [reserved, setReserved] = useState(0);
  const [voices, setVoices] = useState<Voice[] | null>(null);
  const [editing, setEditing] = useState<{ id: string; action: 'rename' | 'delete'; name: string } | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [sample, setSample] = useState<{ id: string; src: string } | null>(null);
  useEffect(() => () => { if (sample) URL.revokeObjectURL(sample.src); }, [sample]);

  const editingId = editing?.id;
  const action = editing?.action;
  const nameError = editing?.action === 'rename' ? voiceNameProblem(editing.name) : '';
  const nameHint = useId();
  useEffect(() => {
    if (!dialog.current?.open || busy) return;
    if (editingId && action) {
      restore.current = editingId + action;
      (action === 'rename' ? nameInput : cancel).current?.focus();
    } else if (restore.current) {
      const target = actions.current.get(restore.current);
      (target && !target.disabled ? target : done.current)?.focus();
      restore.current = null;
    }
  }, [editingId, action, busy]);

  const remember = (key: string) => (button: HTMLButtonElement | null) => {
    if (button) actions.current.set(key, button);
    else actions.current.delete(key);
  };

  const run = async (play?: string, commit = false) => {
    if (busy) return;
    setBusy(true);
    setSample(null);
    setError('');
    try {
      if (play) {
        const data = await api.postForBlob(url, { action: 'sample', id: play });
        if (dialog.current?.open) setSample({ id: play, src: URL.createObjectURL(data) });
      } else {
        const result = await api.post<{ voices: Voice[]; reservedSlots?: number }>(url, commit ? editing : { action: 'list' });
        setVoices(result.voices);
        setReserved(result.reservedSlots ?? 0);
        setEditing(null);
        if (commit) changed?.();
      }
    } catch (e) {
      setError(e instanceof Error ? e.message : 'Could not update the voice library. Retry.');
    } finally {
      setBusy(false);
    }
  };
  return <>
    <button type="button" className="settings-btn voice-creator-action" onClick={() => {
      dialog.current?.showModal();
      void run();
    }}>Manage voices</button>
    <dialog ref={dialog} aria-labelledby={heading} className="voice-creator-dialog voice-manager"
      onCancel={(event) => event.stopPropagation()} onClose={(event) => {
      // React bubbles dialog events to the settings or creator dialog behind us.
      event.stopPropagation();
      restore.current = null;
      changed?.();
      setSample(null);
      setEditing(null);
    }}>
      <header className="voice-creator-heading"><h2 id={heading}>Manage voices</h2></header>
      <div className="voice-creator-body" aria-busy={busy}>
        {reserved > 0 && <p>Slots reserved for pending saves: {reserved}. Finish or clear a pending save, or wait up to 30 minutes.</p>}
        {voices && <p>{voices.length} of 64 saved on the host computer. To delete a voice in use, choose a replacement in each listed location first.</p>}
        {voices?.map((voice) => <section key={voice.id} className="voice-creator-panel" aria-label={voice.name}>
          <h3>{voice.name}</h3>
          <span>{voice.usage || 'Unused'}</span>
          {voice.locations && <p>{voice.locations}</p>}
          {editing?.id === voice.id ? <>
            {editing.action === 'delete' ? <p>Permanently delete this voice and its sample from the host computer?</p> :
              <><label>Voice name<input ref={nameInput} aria-invalid={!!nameError} aria-describedby={nameHint}
                value={editing.name} onChange={(e) => setEditing({ ...editing, name: e.target.value })} /></label>
                <p id={nameHint} className="muted small" role={nameError ? 'alert' : undefined}>{nameError || 'Use up to 80 characters.'}</p></>}
            <div className="voice-creator-actions">
              <button className="settings-btn" type="button" ref={cancel} disabled={busy} onClick={() => setEditing(null)}>Cancel</button>
              <button className="settings-btn" type="button" disabled={busy || !!nameError}
                onClick={() => void run(undefined, true)}>{editing.action === 'delete' ? 'Delete voice' : 'Save name'}</button>
            </div>
          </> : <div className="voice-creator-actions">
            <button className="settings-btn" type="button" disabled={busy} onClick={() => void run(voice.id)}>Play sample</button>
            <button className="settings-btn" type="button" ref={remember(voice.id + 'rename')} disabled={busy} onClick={() => setEditing({ id: voice.id, name: voice.rawName, action: 'rename' })}>Rename</button>
            <button className="settings-btn" type="button" ref={remember(voice.id + 'delete')} disabled={busy || !!voice.usage} onClick={() => setEditing({ id: voice.id, name: voice.name, action: 'delete' })}>Delete</button>
          </div>}
          {sample?.id === voice.id && <audio controls autoPlay src={sample.src} />}
        </section>)}
      </div>
      <footer className="voice-creator-actions">
        {error && <span role="alert">{error}</span>}
        <button type="button" className="settings-btn" disabled={busy} onClick={() => void run()}>Refresh</button>
        <button type="button" className="settings-btn" ref={done} onClick={() => dialog.current?.close()}>Done</button>
      </footer>
    </dialog>
  </>;
}
