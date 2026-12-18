// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useEffect, useId, useRef, useState } from 'react';
import { api } from '../../api/client';
import { voiceCreationUrl } from './voiceCreationApi';

type Voice = { id: string; name: string; usage: string };
const url = voiceCreationUrl + '/library';

export function ManageVoices({ changed }: { changed?: () => void }) {
  const dialog = useRef<HTMLDialogElement>(null);
  const heading = useId();
  const [voices, setVoices] = useState<Voice[] | null>(null);
  const [editing, setEditing] = useState<{ id: string; action: 'rename' | 'delete'; name: string } | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [sample, setSample] = useState<{ id: string; src: string } | null>(null);
  useEffect(() => () => { if (sample) URL.revokeObjectURL(sample.src); }, [sample]);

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
        const result = await api.post<{ voices: Voice[] }>(url, commit ? editing : { action: 'list' });
        setVoices(result.voices);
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
    <dialog ref={dialog} aria-labelledby={heading} className="voice-creator-dialog voice-manager" onClose={() => {
      setSample(null);
      setEditing(null);
    }}>
      <header className="voice-creator-heading"><h2 id={heading}>Manage voices</h2></header>
      <div className="voice-creator-body" aria-busy={busy}>
        {voices && <p>{voices.length} of 64 saved on this computer. To delete a voice in use, choose a replacement in each listed location first.</p>}
        {voices?.map((voice) => <section key={voice.id} className="voice-creator-panel" aria-label={voice.name}>
          <h3>{voice.name}</h3>
          <span>{voice.usage || 'Unused'}</span>
          {editing?.id === voice.id ? <>
            {editing.action === 'delete' ? <p>Permanently delete this voice and its sample from this computer?</p> :
              <label>Voice name<input value={editing.name} onChange={(e) => setEditing({ ...editing, name: e.target.value })} /></label>}
            <div className="voice-creator-actions">
              <button className="settings-btn" type="button" disabled={busy} onClick={() => setEditing(null)}>Cancel</button>
              <button className="settings-btn" type="button" disabled={busy || !editing.name.trim()}
                onClick={() => void run(undefined, true)}>{editing.action === 'delete' ? 'Delete voice' : 'Save name'}</button>
            </div>
          </> : <div className="voice-creator-actions">
            <button className="settings-btn" type="button" disabled={busy} onClick={() => void run(voice.id)}>Play sample</button>
            <button className="settings-btn" type="button" disabled={busy} onClick={() => setEditing({ ...voice, action: 'rename' })}>Rename</button>
            <button className="settings-btn" type="button" disabled={busy || !!voice.usage} onClick={() => setEditing({ ...voice, action: 'delete' })}>Delete</button>
          </div>}
          {sample?.id === voice.id && <audio controls autoPlay src={sample.src} />}
        </section>)}
      </div>
      <footer className="voice-creator-actions">
        {error && <span role="alert">{error}</span>}
        <button type="button" className="settings-btn" disabled={busy} onClick={() => void run()}>Refresh</button>
        <button type="button" className="settings-btn" onClick={() => dialog.current?.close()}>Done</button>
      </footer>
    </dialog>
  </>;
}

export function VoiceReadiness({ voice, pending, refresh }: { voice?: string; pending: boolean; refresh?: () => void }) {
  const [info, setInfo] = useState<{ owner: boolean; warning?: string; chat?: string } | null>(null);
  const [error, setError] = useState('');
  const [revision, setRevision] = useState(0);
  const settings = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    let live = true;
    void Promise.all([
      api.post<{ owner: boolean; warning?: string }>(voiceCreationUrl + '/check', { id: pending ? '' : voice }),
      api.get<{ creatorChatStatus?: string }>('/api/voice/status'),
    ]).then(([check, status]) => {
      if (live) { setInfo({ ...check, chat: status.creatorChatStatus }); setError(''); }
    }).catch(() => { if (live) setError('Could not check the voice library.'); });
    return () => { live = false; };
  }, [voice, pending, revision]);
  const reload = () => { setRevision((value) => value + 1); refresh?.(); };
  const created = pending || voice?.startsWith('zonos-ref-');
  return <>
    {info?.owner && <ManageVoices changed={reload} />}
    {info && !info.owner && <p>Only the host owner can create and manage voices.</p>}
    {created && <div role="status">
      {info?.warning && !pending && <p>{info.warning}</p>}
      {info?.chat && <p>{info.chat}</p>}
      {info?.owner && info.chat !== 'Ready for chat.' && <button type="button" className="settings-btn"
        onClick={() => settings.current?.showModal()}>Voice &amp; Media settings</button>}
      <dialog ref={settings} className="voice-creator-dialog" aria-label="Voice & Media settings">
        <header className="voice-creator-heading"><h2>Voice &amp; Media</h2></header>
        <p className="voice-creator-body">Enable speech and use ZONOS3 for all characters on this host? Your card stays unsaved.</p>
        <footer className="voice-creator-actions">
          <button type="button" className="settings-btn" onClick={() => settings.current?.close()}>Cancel</button>
          <button type="button" className="settings-btn" onClick={async () => {
            try {
              await api.post('/api/voice/settings', { ttsEnabled: true, useZonos: true });
              reload();
            } catch { setError('Could not enable ZONOS3. Check Voice & Media.'); }
            settings.current?.close();
          }}>Enable ZONOS3</button>
        </footer>
      </dialog>
    </div>}
    {error && <p role="alert">{error} <button type="button" className="settings-btn" onClick={reload}>Retry</button></p>}
  </>;
}
