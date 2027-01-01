// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later


import { memo, useEffect, useState, type ReactNode } from 'react';
import { contrastRatio } from '../chatColors';
import type { Finding } from './SlopReview';
import { renderRpInline } from './rpText';
import { markRanges, type FindSurface } from './chatSearch';

const IMAGE_RE = /!\[([^\]]*)\]\((https?:\/\/[^)\s]+)\)/g;

const CONSENT_KEY = 'fpai_external_image_consent';

function readConsent(): boolean {
  try {
    return sessionStorage.getItem(CONSENT_KEY) === '1';
  } catch {
    return false;
  }
}

let sessionConsent = readConsent();
const consentListeners = new Set<() => void>();

function grantExternalImageConsent() {
  sessionConsent = true;
  try {
    sessionStorage.setItem(CONSENT_KEY, '1');
  } catch {
    /* memory flag still covers this tab */
  }
  consentListeners.forEach((l) => l());
}

function useExternalImageConsent() {
  const [allowed, setAllowed] = useState(sessionConsent);
  useEffect(() => {
    const onGrant = () => setAllowed(true);
    consentListeners.add(onGrant);
    return () => {
      consentListeners.delete(onGrant);
    };
  }, []);
  return { allowed, allow: grantExternalImageConsent };
}

/** Placeholder until session consent; never sets img src beforehand. */
function ExternalChatImage({ url, alt }: { url: string; alt: string }) {
  const { allowed, allow } = useExternalImageConsent();
  if (allowed) {
    return <img className="chat-image" src={url} alt={alt} loading="lazy" />;
  }
  const label = alt && alt !== 'image' ? ` (${alt})` : '';
  return (
    <div className="chat-image-consent">
      <span>External image{label}</span>
      <button type="button" onClick={allow}>
        Load external image?
      </button>
    </div>
  );
}

// Character themes override the global bubble. Read the resolved tokens
// here, on the marked run, so the fallback also works in group chats.
function fitMark(node: HTMLSpanElement | null) {
  if (!node) return;
  const css = getComputedStyle(node);
  const token = (name: string) => css.getPropertyValue('--' + name).trim();
  const bubble = token('chat-ai-bubble');
  const accent = token('studio-amber');
  const ink = token('studio-amber-ink');
  const bg = token('studio-bg');
  const text = token('studio-ink');
  const fallback = contrastRatio(bg, bubble) > contrastRatio(text, bubble) ? [bg, text] : [text, bg];
  const [fill, color] = contrastRatio(accent, bubble) >= 3 && contrastRatio(accent, ink) >= 4.5 ? [accent, ink] : fallback;
  node.style.backgroundColor = fill;
  node.style.color = color;
}

function MessageContentImpl({
  text,
  find,
  msgIndex,
  plainProse = false,
  findings, onFinding,
}: {
  text: string;
  find?: FindSurface | null;
  msgIndex?: number;
  plainProse?: boolean;
  findings?: Finding[];
  onFinding?: (finding: Finding) => void;
}) {
  const hits = find && msgIndex != null ? find.byMessage.get(msgIndex) : undefined;
  const active = find?.active;
  const activeStart =
    active && active.messageIndex === msgIndex && active.region === 'body' ? active.start : null;
  const search = hits?.body.length
    ? (plain: string, key: string, offset: number): ReactNode =>
        markRanges(plain, offset, hits.body, activeStart, key)
    : undefined;

  const mark = findings?.length ? (plain: string, key: string, offset: number) => {
    const runs: ReactNode[] = [];
    let pos = 0;
    const slice = (end: number) => {
      const value = plain.slice(pos, end);
      const node = search ? search(value, key + '-' + pos, offset + pos) : value;
      pos = end;
      return node;
    };
    for (const f of findings) {
      if (f.end <= offset || f.start >= offset + plain.length) continue;
      if (f.start > offset + pos) runs.push(slice(f.start - offset));
      runs.push(<span key={key + '-' + f.start} ref={fitMark} role="button" tabIndex={0} className="slop-mark" title={f.label}
        onKeyDown={e => {
          if (e.key === 'Enter' || e.key === ' ') {
            e.preventDefault();
            onFinding?.(f);
          }
        }}
        onClick={() => onFinding?.(f)}>{slice(Math.min(plain.length, f.end - offset))}</span>);
    }
    runs.push(slice(plain.length));
    return runs;
  } : search;
  if (plainProse) return <>{mark ? mark(text, 'prose', 0) : text}</>;
  const parts: ReactNode[] = [];
  let last = 0;
  let seg = 0;
  const addText = (end: number) => {
    if (end <= last) return;
    const value = text.slice(last, end);
    const key = `t${seg++}`;
    if (plainProse) parts.push(mark ? mark(value, key, last) : value);
    else parts.push(...renderRpInline(value, key, true, mark, last));
  };
  let match: RegExpExecArray | null;
  IMAGE_RE.lastIndex = 0;
  while ((match = IMAGE_RE.exec(text)) !== null) {
    addText(match.index);
    const alt = match[1] || 'image';
    const url = match[2];
    parts.push(
      <ExternalChatImage key={`img-${match.index}-${url}`} url={url} alt={alt} />,
    );
    last = match.index + match[0].length;
  }
  addText(text.length);

  return (
    <>
      {parts.map((p, i) => (typeof p === 'string' ? <span key={`s${i}`}>{p}</span> : p))}
    </>
  );
}

export const MessageContent = memo(MessageContentImpl);
