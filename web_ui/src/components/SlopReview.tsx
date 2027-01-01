// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useEffect, useLayoutEffect, useRef, useState, type ReactNode } from 'react';
import { api, ApiError } from '../api/client';
import type { StoryProject } from '../storyTypes';
import { splitParagraphs } from '../pages/story/paragraphs';
import type { Message } from './chatTypes';
import './SlopReview.css';
import { MessageContent } from './MessageContent';
import type { FindSurface } from './chatSearch';

export interface Finding {
  start: number;
  end: number;
  label: string;
  advice: string;
  note: string;
}

export interface SlopException {
  speakerKey: string;
  speaker: string;
  phrase: string;
}

export interface CheckInput {
  text: string;
  history: string[];
  names: string[];
  genre?: string;
  script?: boolean;
  accepted?: string[];
}

/** Previous finished beats, newest first. Never include this beat or its successors. */
export function storyCheckInput(p: StoryProject, act: number, scene: number, beat: number, text: string): CheckInput {
  const history: string[] = [];
  for (let a = act; a >= 0 && history.length < 8; a--) {
    const last = a === act ? scene : (p.scenes[String(a)]?.length ?? 0) - 1;
    for (let s = last; s >= 0 && history.length < 8; s--) {
      const count = a === act && s === scene ? beat : p.beats[`${a}-${s}`]?.length ?? 0;
      for (let b = count - 1; b >= 0 && history.length < 8; b--) {
        const previous = p.prose[`${a}-${s}-${b}`]?.final;
        if (previous) history.push(previous);
      }
    }
  }
  return {
    text, history, names: p.cast.map(c => c.name),
    genre: [p.style.genre, ...(p.selected_genres ?? [])].join(' '),
    script: p.story_format === 'audioDrama',
  };
}

export function replyCheckInput(messages: Message[], index: number, exceptions: SlopException[] = []): CheckInput {
  const reply = messages[index];
  const history: string[] = [];
  for (let i = index - 1; i >= 0 && history.length < 8; i--) {
    const m = messages[i];
    if (m.checkProse && m.characterId === reply.characterId && (reply.characterId != null || reply.sender === m.sender)) {
      history.push(m.text);
    }
  }
  const speakerKey = reply.slopSpeakerKey !== undefined ? reply.slopSpeakerKey : reply.characterId == null ? null : `id:${reply.characterId}`;
  const accepted = exceptions.filter(e => e.speakerKey === speakerKey).map(e => e.phrase);
  return { text: reply.text, history, names: [reply.sender], ...(accepted.length ? { accepted } : {}) };
}

function useFindings(input: CheckInput) {
  // Offsets only make sense for the exact text and history sent to the host.
  const key = JSON.stringify(input);
  const [result, setResult] = useState<{ key: string; findings?: Finding[] }>();
  useEffect(() => {
    let active = true;
    api.post<{ findings: Finding[] }>('/api/stories/slop-check', JSON.parse(key))
      .then(({ findings }) => { if (active) setResult({ key, findings }); })
      .catch(() => { if (active) setResult({ key }); });
    return () => { active = false; };
  }, [key]);
  return result?.key === key ? result : undefined;
}

export function MarkedProse({ text, findings }: { text: string; findings: Finding[] }) {
  let cursor = 0;
  return (
    <div className="s-prose">
      {splitParagraphs(text).map((para, i) => {
        const start = text.indexOf(para, cursor);
        const end = start + para.length;
        cursor = end;
        let pos = start;
        const runs: ReactNode[] = [];
        for (const f of findings) {
          if (f.start < pos || f.end > end) continue;
          runs.push(text.slice(pos, f.start), <span key={f.start} className="slop-mark" title={f.label}>{text.slice(f.start, f.end)}</span>);
          pos = f.end;
        }
        return <p key={i} className="s-pre">{runs}{text.slice(pos, end)}</p>;
      })}
    </div>
  );
}

export function SlopReview({ input, speaker, onEdit, onRewrite, running, actions, onReady }: {
  onReady?: () => void;
  actions?: (finding: Finding) => ReactNode;
  input: CheckInput;
  speaker?: string;
  onEdit?: () => void;
  onRewrite?: (note: string) => void;
  running?: boolean;
}) {
  const result = useFindings(input);
  useLayoutEffect(() => { if (result) onReady?.(); }, [result, onReady]);
  const findings = result?.findings;
  const story = speaker === undefined;
  return (
    <div className="slop-review">
      {story ? <MarkedProse text={input.text} findings={findings ?? []} /> : <div>Latest reply · {speaker}</div>}
      {!findings?.length ? (
        <span className="slop-hint" role="status">
          {!result ? 'Checking…' : !findings ? 'Slop Check unavailable.' : 'No familiar patterns found.'}
        </span>
      ) : (
        <>
          <div className="slop-list">
            {findings.map(f => (
              <div key={f.start}>
                <strong>{f.label}</strong>  “{input.text.slice(f.start, f.end)}”
                <div className="slop-hint">{f.advice}</div>
                {actions?.(f)}
              </div>
            ))}
          </div>
          {story && (
            <div className="s-row">
              <button type="button" className="s-btn-ghost" disabled={running} onClick={onEdit}>Edit text by hand</button>
              <button type="button" className="s-btn-ghost" disabled={running}
                onClick={() => onRewrite?.(findings.slice(0, 3).map(f => f.note).join('\n'))}>Suggest edits…</button>
            </div>
          )}
        </>
      )}
    </div>
  );
}

// Keep one host scan in flight. Faster token updates coalesce, while a
// growing reply can keep its marks as long as the checked prefix is intact.
function useChatFindings(input: CheckInput) {
  const history = JSON.stringify([input.history, input.names, input.accepted]);
  const [result, setResult] = useState<{ text: string; history: string; findings?: Finding[] }>();
  const latest = useRef(input);
  const schedule = useRef<() => void>(() => {});
  useEffect(() => {
    let active = true;
    let timer: number | undefined;
    let busy = false;
    let checked: string | undefined;
    const scan = async () => {
      timer = undefined;
      const request = latest.current;
      busy = true;
      checked = request.text;
      try {
        const { findings } = await api.post<{ findings: Finding[] }>('/api/stories/slop-check', request);
        if (active) setResult({ text: request.text, history, findings });
      } catch {
        if (active) setResult({ text: request.text, history });
      } finally {
        busy = false;
        if (active) schedule.current();
      }
    };
    schedule.current = () => {
      if (!busy && timer === undefined && checked !== latest.current.text) {
        timer = window.setTimeout(() => void scan(), checked === undefined ? 0 : 160);
      }
    };
    return () => { active = false; window.clearTimeout(timer); };
  }, [history]);
  useEffect(() => {
    latest.current = input;
    schedule.current();
  }, [input]);
  const valid = result && history === result.history && input.text.startsWith(result.text);
  return { failure: valid && !result.findings, findings: valid ? result.findings ?? [] : [] };
}

export function ChatSlopReview({ input, reply, onApplied, plainProse, find, sessionId, exceptions = [] }: {
  input: CheckInput; reply?: Message; onApplied?: () => void; plainProse?: boolean; find?: FindSurface | null;
  sessionId?: string | null; exceptions?: SlopException[];
}) {
  const { findings, failure } = useChatFindings(input);
  const [selected, select] = useState<Finding>();
  const [removing, setRemoving] = useState(false);
  const [removeError, setRemoveError] = useState('');
  const remove = async (exception: SlopException) => {
    if (!sessionId || removing) return;
    setRemoving(true);
    setRemoveError('');
    try {
      await api.post('/api/chat/slop-exceptions', { sessionId, action: 'remove', speakerKey: exception.speakerKey, phrase: exception.phrase });
      onApplied?.();
    } catch (e) {
      setRemoveError(e instanceof ApiError ? e.message : 'Could not remove this exception.');
    } finally {
      setRemoving(false);
    }
  };
  const current = findings.find(f => f.start === selected?.start && f.end === selected.end);
  return <>
    <MessageContent text={input.text} plainProse={plainProse} msgIndex={reply?.index} find={find}
      findings={findings} onFinding={f => select(current === f ? undefined : f)} />
    {failure && <div role="status" className="slop-hint">Slop Check unavailable.</div>}
    {current && <div className="slop-chat">
      <button type="button" aria-label="Close review" title="Close review" onClick={() => select(undefined)}>×</button>
      {reply && <div>Latest reply · {reply.sender}</div>}
      <div className="slop-review"><div className="slop-list"><div>
        <strong>{current.label}</strong> “{input.text.slice(current.start, current.end)}”
        <div className="slop-hint">{current.advice}</div>
        {reply && <ReplyFindings key={JSON.stringify([reply.speechRef, current.start, input.text])}
          reply={reply} input={input} onApplied={() => { select(undefined); onApplied?.(); }} finding={current} sessionId={sessionId} />}
      </div></div></div>
    </div>}
    {reply && sessionId && exceptions.length > 0 && <details className="slop-chat slop-exceptions">
      <summary>Intentional phrases ({exceptions.length})</summary>
      <div className="slop-hint">Only in this chat</div>
      {removeError && <div role="alert">{removeError}</div>}
      <div className="slop-list">
        {exceptions.map(exception => <div key={JSON.stringify([exception.speakerKey, exception.phrase])} className="slop-reroll">
          <strong>{exception.phrase}</strong><div className="slop-hint">{exception.speaker}</div>
          <button type="button" disabled={removing} onClick={() => void remove(exception)}>Remove exception</button>
        </div>)}
      </div>
    </details>}
  </>;
}

interface Preview { id: string; replacement: string }

function ReplyFindings({ input, reply, onApplied, finding, sessionId }: {
  input: CheckInput; reply: Message; onApplied?: () => void; finding: Finding; sessionId?: string | null;
}) {
  const [selected, setSelected] = useState<number>();
  const [preview, setPreview] = useState<Preview>();
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const [saving, setSaving] = useState(false);
  const inFlight = useRef(false);
  const selectedActions = useRef<HTMLDivElement>(null);
  useLayoutEffect(() => {
    const el = selectedActions.current;
    if (!el || busy) return;
    const scroller = el.closest('.chat-messages');
    if (!scroller) return;
    const viewport = scroller.getBoundingClientRect();
    const box = el.getBoundingClientRect();
    // Reveal the new choices only if this finding is still in view.
    if (box.top < viewport.bottom && box.bottom > viewport.bottom) {
      el.scrollIntoView({ block: 'nearest' });
    }
  }, [busy, preview, error]);
  const request = async (f: Finding, apply?: string, intentional = false) => {
    if (inFlight.current) return;
    inFlight.current = true;
    setBusy(true);
    setSaving(!!apply || intentional);
    setSelected(f.start);
    setError('');
    if (!apply) setPreview(undefined);
    const target = { ref: reply.speechRef, text: input.text };
    try {
      if (intentional) {
        await api.post('/api/chat/slop-exceptions', { ...target, sessionId, action: 'mark', start: f.start, end: f.end });
        onApplied?.();
      } else if (apply) {
        await api.post('/api/chat/slop-reroll', { ...target, apply });
        setPreview(undefined);
        onApplied?.();
      } else {
        setPreview(await api.post<Preview>('/api/chat/slop-reroll', { ...target, start: f.start, end: f.end }));
      }
    } catch (e) {
      setError(e instanceof ApiError ? e.message : 'Could not complete this edit. Check the current reply.');
      setPreview(undefined);
    } finally {
      inFlight.current = false;
      setBusy(false);
    }
  };
  const actions = (f: Finding) => {
    if (!reply.speechRef) return null;
    const active = selected === f.start;
    const proposal = active && preview;
    return (
      <div className="slop-reroll" ref={active ? selectedActions : undefined}>
        {active && error && <div role="alert">{error}</div>}
        {proposal && <strong aria-live="polite">“{proposal.replacement}”</strong>}
        {active && busy ? <div role="status">{saving ? 'Saving…' : 'Finding new words…'}</div> : (
          <div>
            {proposal && <button type="button" onClick={() => void request(f, proposal.id)}>Use replacement</button>}
            <button type="button" disabled={busy} onClick={() => void request(f)}>{proposal ? 'Try again' : 'Reroll phrase'}</button>
            {sessionId && reply.slopSpeakerKey !== null && <button type="button" disabled={busy} onClick={() => void request(f, undefined, true)}>Mark as intentional</button>}
            {proposal && <button type="button" onClick={() => setPreview(undefined)}>Keep original</button>}
          </div>
        )}
      </div>
    );
  };
  return actions(finding);
}
