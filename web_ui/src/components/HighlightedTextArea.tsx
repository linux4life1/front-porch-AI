// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Macro-aware textarea: a transparent textarea over a scroll-synced backdrop
// that colours {{macro}} tokens. Shared by the legacy live MacroField editor
// and the draft Apply/Cancel expandable field.

import { Fragment, useRef } from 'react';
import type { ReactNode, RefObject, UIEvent } from 'react';

const MACRO_RE = /\{\{[^{}]*\}\}/g;

/** Render text with {{macro}} spans wrapped in an accent <mark>. A trailing
 *  newline is appended so the backdrop reserves the same blank final line a
 *  textarea does, keeping the last visible line aligned. */
function highlight(text: string): ReactNode[] {
  const out: ReactNode[] = [];
  let last = 0;
  let i = 0;
  MACRO_RE.lastIndex = 0;
  for (let m = MACRO_RE.exec(text); m !== null; m = MACRO_RE.exec(text)) {
    if (m.index > last) out.push(<Fragment key={i++}>{text.slice(last, m.index)}</Fragment>);
    out.push(
      <mark className="macro-token" key={i++}>
        {m[0]}
      </mark>,
    );
    last = m.index + m[0].length;
  }
  out.push(<Fragment key={i++}>{`${text.slice(last)}\n`}</Fragment>);
  return out;
}

export function HighlightedTextArea({
  value,
  onChange,
  rows,
  placeholder,
  autoFocus,
  ariaLabel,
  describedBy,
  textareaRef,
  disabled,
  readOnly,
  maxLength,
}: {
  value: string;
  onChange: (v: string) => void;
  rows: number;
  placeholder?: string;
  autoFocus?: boolean;
  ariaLabel?: string;
  describedBy?: string;
  textareaRef?: RefObject<HTMLTextAreaElement>;
  disabled?: boolean;
  readOnly?: boolean;
  maxLength?: number;
}) {
  const backdropRef = useRef<HTMLDivElement>(null);
  const syncScroll = (e: UIEvent<HTMLTextAreaElement>) => {
    const b = backdropRef.current;
    if (b) {
      b.scrollTop = e.currentTarget.scrollTop;
      b.scrollLeft = e.currentTarget.scrollLeft;
    }
  };
  return (
    <div className="macro-area">
      <div className="macro-backdrop" ref={backdropRef} aria-hidden="true">
        {highlight(value)}
      </div>
      <textarea
        ref={textareaRef}
        className="macro-input"
        value={value}
        rows={rows}
        placeholder={placeholder}
        autoFocus={autoFocus}
        aria-label={ariaLabel}
        aria-describedby={describedBy}
        disabled={disabled}
        readOnly={readOnly}
        maxLength={maxLength}
        spellCheck={false}
        onScroll={syncScroll}
        onChange={(e) => onChange(e.target.value)}
      />
    </div>
  );
}
