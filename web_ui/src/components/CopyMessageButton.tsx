// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One-click copy of a chat message. Hidden when the bubble has no text.
// The caller passes the same raw string Edit would open (think tags included).
// Stays enabled while a reply is generating — copy does not touch chat state.

import { useEffect, useState } from 'react';
import { copyText } from '../utils/copyText';
import { IconCheck, IconCopy } from './chatLineIcons';

export function messageHasCopyableText(text: string): boolean {
  return text.trim() !== '';
}

export function CopyMessageButton({
  text,
  icons = 'emoji',
}: {
  text: string;
  /** Phone row uses the same emoji language as the other message tools;
   *  the wide bubble row uses the line-icon set. */
  icons?: 'emoji' | 'line';
}) {
  const [copied, setCopied] = useState(false);

  useEffect(() => {
    if (!copied) return;
    const timer = setTimeout(() => setCopied(false), 1400);
    return () => clearTimeout(timer);
  }, [copied]);

  if (!messageHasCopyableText(text)) return null;

  return (
    <button
      type="button"
      className="icon-btn"
      title={copied ? 'Copied' : 'Copy message'}
      aria-label={copied ? 'Copied' : 'Copy message'}
      onClick={() => {
        void copyText(text).then((ok) => {
          if (ok) setCopied(true);
        });
      }}
    >
      {icons === 'line' ? (copied ? <IconCheck /> : <IconCopy />) : copied ? '✓' : '📋'}
    </button>
  );
}
