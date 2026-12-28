// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Full-page draft editor shared by the in-scope expandable fields. It owns a
// local snapshot: Cancel (or Escape) discards it, Apply hands it back once.
// The editor renders in a portal, makes the app root inert and traps Tab.

import { useEffect, useId, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { HighlightedTextArea } from './HighlightedTextArea';

export function DraftTextEditor({
  title,
  initialValue,
  placeholder,
  highlighted = false,
  helpText,
  describedBy,
  maxLength,
  onApply,
  onCancel,
}: {
  title: string;
  initialValue: string;
  placeholder?: string;
  highlighted?: boolean;
  helpText?: string;
  describedBy?: string;
  maxLength?: number;
  onApply: (value: string) => void;
  onCancel: () => void;
}) {
  const [draft, setDraft] = useState(initialValue);
  const dialogRef = useRef<HTMLDivElement>(null);
  const textareaRef = useRef<HTMLTextAreaElement>(null);
  const onCancelRef = useRef(onCancel);
  const titleId = useId();
  const helpId = useId();

  useEffect(() => {
    onCancelRef.current = onCancel;
  }, [onCancel]);

  useEffect(() => {
    const previousFocus = document.activeElement instanceof HTMLElement ? document.activeElement : null;
    const root = document.getElementById('root');
    const previousOverflow = document.body.style.overflow;
    root?.setAttribute('inert', '');
    document.body.style.overflow = 'hidden';
    textareaRef.current?.focus();

    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        e.preventDefault();
        e.stopPropagation();
        onCancelRef.current();
        return;
      }
      if (e.key !== 'Tab') return;
      const dialog = dialogRef.current;
      if (!dialog) return;
      const focusable = Array.from(
        dialog.querySelectorAll<HTMLElement>(
          'button:not([disabled]), textarea:not([disabled]), input:not([disabled]), [href], [tabindex]:not([tabindex="-1"])',
        ),
      );
      if (focusable.length === 0) return;
      const first = focusable[0];
      const last = focusable[focusable.length - 1];
      const active = document.activeElement;
      if (!dialog.contains(active)) {
        e.preventDefault();
        (e.shiftKey ? last : first).focus();
      } else if (e.shiftKey && active === first) {
        e.preventDefault();
        last.focus();
      } else if (!e.shiftKey && active === last) {
        e.preventDefault();
        first.focus();
      }
    };

    window.addEventListener('keydown', onKey, true);
    return () => {
      window.removeEventListener('keydown', onKey, true);
      root?.removeAttribute('inert');
      document.body.style.overflow = previousOverflow;
      if (previousFocus?.isConnected) previousFocus.focus();
    };
  }, []);

  const text = (
    <div className="expanded-field-body">
      <div className="expanded-field-column">
        {helpText && (
          <p id={helpId} className="expanded-field-help">
            {helpText}
          </p>
        )}
        {highlighted ? (
          <div className="expanded-field-area">
            <HighlightedTextArea
              value={draft}
              onChange={setDraft}
              rows={18}
              placeholder={placeholder}
              ariaLabel={title}
              describedBy={helpText ? helpId : describedBy}
              textareaRef={textareaRef}
              maxLength={maxLength}
            />
          </div>
        ) : (
          <textarea
            ref={textareaRef}
            className="expanded-field-textarea"
            value={draft}
            placeholder={placeholder}
            aria-label={title}
            aria-describedby={helpText ? helpId : describedBy}
            maxLength={maxLength}
            spellCheck={false}
            onChange={(e) => setDraft(e.target.value)}
          />
        )}
      </div>
    </div>
  );

  return createPortal(
    <div className="expanded-field-backdrop">
      <div className="expanded-field-page" ref={dialogRef} role="dialog" aria-modal="true" aria-labelledby={titleId}>
        <header className="expanded-field-head">
          <h2 id={titleId}>{title}</h2>
          <div className="expanded-field-actions">
            <button type="button" className="ghost" onClick={() => onCancelRef.current()}>
              Cancel
            </button>
            <button type="button" className="primary" onClick={() => onApply(draft)}>
              Apply
            </button>
          </div>
        </header>
        {text}
      </div>
    </div>,
    document.body,
  );
}
