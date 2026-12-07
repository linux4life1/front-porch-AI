// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later


import { memo, useEffect, useState, type ReactNode } from 'react';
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

function MessageContentImpl({
  text,
  find,
  msgIndex,
  plainProse = false,
}: {
  text: string;
  find?: FindSurface | null;
  msgIndex?: number;
  plainProse?: boolean;
}) {
  const hits = find && msgIndex != null ? find.byMessage.get(msgIndex) : undefined;
  const active = find?.active;
  const activeStart =
    active && active.messageIndex === msgIndex && active.region === 'body' ? active.start : null;
  const mark = hits?.body.length
    ? (plain: string, key: string, offset: number): ReactNode =>
        markRanges(plain, offset, hits.body, activeStart, key)
    : undefined;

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
