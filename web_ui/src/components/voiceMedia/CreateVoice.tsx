// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useEffect, useId, useRef, useState } from 'react';
import { api } from '../../api/client';
import type { ZonosAccent } from '../ZonosAccentFields';
import { ZonosModelDownload } from './TtsCard';
import { discardVoiceDraft, sampleScript, useVoiceCreationStatus, voiceCreationUrl, voiceDesigners, voiceDraftId } from './voiceCreationApi';
import type { PendingVoice, VoiceDesigner } from './voiceCreationApi';

type Take = { id: string; provider: VoiceDesigner };

export function CreateVoiceButton({
  target, accent, pending, onChange,
}: { target: string; accent: ZonosAccent | null; pending: PendingVoice | null; onChange: (value: PendingVoice | null) => void }) {
  const [open, setOpen] = useState(false);
  const button = useRef<HTMLButtonElement>(null);
  return (
    <>
      <button className="settings-btn voice-creator-action" type="button" ref={button} onClick={() => setOpen(true)}>Create voice</button>
      {pending && (
        <div className="voice-creator-pending">
          <span role="status">{pending.name} · Pending save</span>
          <button type="button" className="settings-btn" onClick={() => onChange(null)}>Clear</button>
        </div>
      )}
      {open && <CreateVoiceDialog target={target} accent={accent} close={(value) => {
        if (value) onChange(value);
        setOpen(false);
        button.current?.focus();
      }} />}
    </>
  );
}

function CreateVoiceDialog({ target, accent, close }: {
  target: string; accent: ZonosAccent | null; close: (value?: PendingVoice) => void;
}) {
  const titleId = useId();
  const dialog = useRef<HTMLDialogElement>(null);
  const audio = useRef<HTMLAudioElement>(null);
  const objectUrl = useRef<string | null>(null);
  const [id] = useState(voiceDraftId);
  const lifetime = useRef({ epoch: 0 });
  const accepted = useRef(false);
  const [provider, setProvider] = useState<VoiceDesigner | null>(null);
  const [takes, setTakes] = useState<Take[]>([]);
  const [selected, setSelected] = useState('');
  const [description, setDescription] = useState('');
  const [name, setName] = useState('');
  const [playing, setPlaying] = useState(false);
  const [auditioned, setAuditioned] = useState<string[]>([]);
  const [status, setStatus] = useState('');
  const [error, setError] = useState('');
  const [operation, setOperation] = useState<string | null>(null);
  const { models, download, error: downloadError } = useVoiceCreationStatus();
  const active = provider ?? (Object.keys(voiceDesigners) as VoiceDesigner[]).find((key) => models?.providers[key]?.phase === 'ready');
  const activeModel = active ? models?.providers[active] : undefined;
  const rendererReady = models?.renderer.phase === 'ready' || models?.renderer.phase === 'repair';

  useEffect(() => {
    dialog.current?.showModal();
    const player = audio.current;
    const request = lifetime.current;
    return () => {
      request.epoch++;
      player?.pause();
      if (objectUrl.current) URL.revokeObjectURL(objectUrl.current);
      if (!accepted.current) void discardVoiceDraft({ target, draft: id });
    };
  }, [id, target]);

  const stop = () => {
    const player = audio.current;
    if (player) {
      player.pause();
      player.removeAttribute('src');
      player.load();
    }
    if (objectUrl.current) URL.revokeObjectURL(objectUrl.current);
    objectUrl.current = null;
    setPlaying(false);
  };

  const run = async (take: string, label: string, action: (current: () => boolean) => Promise<void>) => {
    if (operation) return;
    const revision = ++lifetime.current.epoch;
    const current = () => lifetime.current.epoch === revision;
    setOperation(take);
    setStatus(label);
    setError('');
    try {
      await action(current);
    } catch (e) {
      if (current()) setError(e instanceof Error ? e.message : 'Could not finish this voice request. Try again.');
    } finally {
      if (current()) setOperation(null);
    }
  };

  const generate = async () => {
    if (!active) return;
    stop();
    const take = voiceDraftId();
    await run(take, 'Generating voice…', async (current) => {
      await api.post(`${voiceCreationUrl}/generate`, { target, draft: id, take, description, provider: active }, { timeoutMs: 70_000 });
      if (!current()) return;
      setTakes((previous) => [...previous.slice(-1), { id: take, provider: active }]);
      setSelected(take);
      setStatus('Take ready.');
    });
  };

  const play = async (dialogue: boolean) => {
    if (!selected) return;
    stop();
    await run(selected, dialogue ? 'Preparing dialogue…' : 'Preparing sample…', async (current) => {
      const blob = await api.postForBlob(`${voiceCreationUrl}/${dialogue ? 'dialogue' : 'sample'}`, {
        target, draft: id, take: selected, ...(dialogue ? { zonosAccent: accent } : {}),
      });
      const player = audio.current;
      if (!current() || !player) return;
      const url = URL.createObjectURL(blob);
      objectUrl.current = url;
      player.src = url;
      await player.play();
      if (!current()) return;
      if (dialogue) setAuditioned((ids) => [...ids, selected]);
      setPlaying(true);
      setStatus(dialogue ? 'Playing dialogue.' : 'Playing sample.');
    });
  };

  const cancel = async () => {
    const take = operation;
    if (!take) return;
    const revision = ++lifetime.current.epoch;
    setStatus('Stopping…');
    setError('');
    stop();
    try {
      await api.post(`${voiceCreationUrl}/cancel`, { target, draft: id, take });
      if (lifetime.current.epoch === revision) setStatus('Voice creation stopped.');
    } catch (e) {
      if (lifetime.current.epoch === revision) setError(e instanceof Error ? e.message : 'Could not stop this request.');
    } finally {
      if (lifetime.current.epoch === revision) setOperation(null);
    }
  };

  const finish = (value?: PendingVoice) => {
    dialog.current?.close();
    close(value);
  };
  const canUse = !operation && name.trim().length > 0 && auditioned.includes(selected);
  return (
    <dialog ref={dialog} className="voice-creator-dialog" aria-labelledby={titleId} onCancel={(event) => {
      event.preventDefault();
      finish();
    }}>
      <header className="voice-creator-heading">
        <h2 id={titleId}>Create voice</h2>
        <button className="settings-btn" type="button" aria-label="Close" onClick={() => finish()}>×</button>
      </header>
      <div className="voice-creator-body">
        <audio ref={audio} onEnded={() => setPlaying(false)} onError={() => setPlaying(false)} />
        {models?.supported == null ? (
          <p role="status">Checking voice creation on this host…</p>
        ) : !models.supported ? (
          <p>Voice creation is unavailable on this host.</p>
        ) : (
          <>
            <div className="voice-creator-panels">
            <section className="voice-creator-panel" aria-label="Describe the voice">
            <h3>Describe the voice</h3>
            <label>Voice generator
              <select value={active ?? ''} disabled={!!operation} onChange={(event) => setProvider(event.target.value as VoiceDesigner)}>
                <option value="" disabled>Select a voice generator</option>
                {Object.entries(voiceDesigners).map(([key, label]) => <option key={key} value={key}>{label}</option>)}
              </select>
            </label>
            {active && activeModel && <ZonosModelDownload model={activeModel} label={voiceDesigners[active]} onDownload={() => void download(active)} />}
            <label>Voice description
              <textarea value={description} rows={3} onChange={(event) => setDescription(event.target.value)}
                placeholder="A soft alto with clear diction and a measured pace" />
            </label>
            <details><summary>Sample script · English</summary><p>{sampleScript}</p></details>
            <div className="voice-creator-actions">
              <button type="button" className="settings-btn" disabled={!!operation || activeModel?.phase !== 'ready' ||
                !description.trim() || new TextEncoder().encode(description.trim()).length > 1024} onClick={() => void generate()}>
                {takes.length === 0 ? 'Generate voice' : 'Generate another'}
              </button>
              {operation && <button type="button" className="settings-btn" disabled={status === 'Stopping…'} onClick={() => void cancel()}>Stop</button>}
            </div>
            </section>
            <section className="voice-creator-panel" aria-label="Audition takes">
            <h3>Audition takes</h3>
            {models.renderer.phase === 'ready'
              ? <div>ZONOS3 model ready</div>
              : <ZonosModelDownload model={models.renderer} onDownload={() => void download('zonos3')} />}
            {takes.length > 0 ? (
              <>
                <fieldset>
                  <legend>Takes</legend>
                  {takes.map((take, index) => (
                    <label key={take.id} className="voice-creator-take">
                      <input type="radio" name={id} value={take.id} checked={take.id === selected} disabled={!!operation}
                        onChange={() => { stop(); setSelected(take.id); }} />
                      Take {index + 1} · {voiceDesigners[take.provider]}
                    </label>
                  ))}
                </fieldset>
                <div className="voice-creator-actions">
                  <button type="button" className="settings-btn" disabled={!!operation} onClick={() => void play(false)}>Play sample</button>
                  <button type="button" className="settings-btn" disabled={!!operation || !rendererReady} onClick={() => void play(true)}>Hear in dialogue</button>
                  {playing && !operation && <button type="button" className="settings-btn" onClick={stop}>Stop</button>}
                </div>
                <div>Dialogue uses this card’s ZONOS3 accent setting.</div>
                <label>Voice name<input value={name} maxLength={80} onChange={(event) => setName(event.target.value)} /></label>
              </>
            ) : <p>Generate a take to hear it here.</p>}
            </section>
            </div>
            <div role="status">{status}</div>
            {(error || downloadError) && <p className="error" role="alert">{error || downloadError}</p>}
          </>
        )}
      </div>
      <footer className="voice-creator-actions">
        {models?.supported && <span className="voice-creator-save-note">Applies when you save the character.</span>}
        <button type="button" className="settings-btn" onClick={() => finish()}>Cancel</button>
        <button type="button" className="settings-btn" disabled={!canUse} onClick={() => {
          accepted.current = true;
          finish({ target, draft: id, take: selected, name: name.trim() });
        }}>Use this voice</button>
      </footer>
    </dialog>
  );
}

export function VoiceDesignerDownloads() {
  const { models, download, error } = useVoiceCreationStatus();
  if (!models?.supported) return null;
  return (
    <section aria-label="Voice generators">
      <h3>Voice generators</h3>
      {(Object.keys(voiceDesigners) as VoiceDesigner[]).map((provider) => {
        const model = models.providers[provider];
        return model && <ZonosModelDownload key={provider} label={voiceDesigners[provider]} model={model} onDownload={() => void download(provider)} />;
      })}
      {error && <p className="error" role="alert">{error}</p>}
    </section>
  );
}
