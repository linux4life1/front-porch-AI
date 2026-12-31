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

export interface CheckInput {
  text: string;
  history: string[];
  names: string[];
  genre?: string;
  script?: boolean;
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

export function replyCheckInput(messages: Message[], index: number): CheckInput {
  const reply = messages[index];
  const history: string[] = [];
  for (let i = index - 1; i >= 0 && history.length < 8; i--) {
    const m = messages[i];
    if (m.checkProse && m.characterId === reply.characterId && (reply.characterId != null || reply.sender === m.sender)) {
      history.push(m.text);
    }
  }
  return { text: reply.text, history, names: [reply.sender] };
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
  const history = JSON.stringify([input.history, input.names]);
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

export function ChatSlopReview({ input, reply, onApplied, plainProse, find }: {
  input: CheckInput; reply?: Message; onApplied?: () => void; plainProse?: boolean; find?: FindSurface | null;
}) {
  const { findings, failure } = useChatFindings(input);
  const [selected, select] = useState<Finding>();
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
          reply={reply} input={input} onApplied={onApplied} finding={current} />}
      </div></div></div>
    </div>}
  </>;
}

interface Preview { id: string; replacement: string }

function ReplyFindings({ input, reply, onApplied, finding }: {
  input: CheckInput; reply: Message; onApplied?: () => void; finding: Finding;
}) {
  const [selected, setSelected] = useState<number>();
  const [preview, setPreview] = useState<Preview>();
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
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
  const request = async (f: Finding, apply?: string) => {
    if (inFlight.current) return;
    inFlight.current = true;
    setBusy(true);
    setSelected(f.start);
    setError('');
    if (!apply) setPreview(undefined);
    const target = { ref: reply.speechRef, text: input.text };
    try {
      if (apply) {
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
        {active && busy ? <div role="status">{proposal ? 'Saving…' : 'Finding new words…'}</div> : (
          <div>
            {proposal && <button type="button" onClick={() => void request(f, proposal.id)}>Use replacement</button>}
            <button type="button" disabled={busy} onClick={() => void request(f)}>{proposal ? 'Try again' : 'Reroll phrase'}</button>
            {proposal && <button type="button" onClick={() => setPreview(undefined)}>Keep original</button>}
          </div>
        )}
      </div>
    );
  };
  return actions(finding);
}
