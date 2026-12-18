// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Macro-aware text editor: a textarea with live {{macro}} highlighting (an
// aligned, scroll-synced backdrop overlay) and an expand-to-fullscreen modal for
// long fields. The web mirror of the desktop macro highlighting + "open in full"
// field editor. Presentation-only — all colors come from CSS tokens in
// styles.css, and the backdrop/textarea share an identical box model so the
// highlight stays glued to the caret. Reused by the character edit page text
// fields and the lorebook content boxes.

import { useCallback, useEffect, useId, useState } from 'react';
import { HighlightedTextArea } from './HighlightedTextArea';

export function MacroField({
  label,
  value,
  onChange,
  rows = 3,
  placeholder,
  ariaLabel,
  describedBy,
  expandLabel,
  showHead = true,
  full: fullProp,
  onFullChange,
}: {
  label?: string;
  value: string;
  onChange: (v: string) => void;
  rows?: number;
  placeholder?: string;
  /** The textarea's accessible name when no visible label sits beside it. */
  ariaLabel?: string;
  describedBy?: string;
  /** False hides the label + expand row; the caller then opens the
   *  fullscreen editor itself through [full] / [onFullChange]. */
  showHead?: boolean;
  expandLabel?: string;
  full?: boolean;
  onFullChange?: (open: boolean) => void;
}) {
  const [fullState, setFullState] = useState(false);
  const fieldLabel = useId();
  const full = fullProp ?? fullState;
  const setFull = useCallback(
    (open: boolean) => {
      if (fullProp === undefined) setFullState(open);
      onFullChange?.(open);
    },
    [fullProp, onFullChange],
  );

  useEffect(() => {
    if (!full) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') setFull(false);
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [full, setFull]);

  return (
    <>
      <div className="macro-field">
        {showHead && (
          <div className="macro-field-head">
            {label ? <span id={fieldLabel}>{label}</span> : <span />}
            <button
              type="button"
              className="icon-btn macro-expand"
              title="Expand to fullscreen"
              aria-label={expandLabel ?? "Expand to fullscreen"}
              aria-describedby={label ? fieldLabel : undefined}
              onClick={() => setFull(true)}
            >
              ⤢
            </button>
          </div>
        )}
        <HighlightedTextArea
          value={value}
          onChange={onChange}
          rows={rows}
          placeholder={placeholder}
          ariaLabel={ariaLabel}
          describedBy={describedBy}
        />
      </div>

      {full && (
        <div className="drawer-backdrop center" onClick={() => setFull(false)}>
          <div className="modal macro-modal" onClick={(e) => e.stopPropagation()}>
            <div className="macro-modal-head">
              <span>{label ?? 'Edit text'}</span>
              <button type="button" className="ghost" onClick={() => setFull(false)}>
                Done
              </button>
            </div>
            <HighlightedTextArea
              value={value}
              onChange={onChange}
              rows={18}
              placeholder={placeholder}
              autoFocus
            />
          </div>
        </div>
      )}
    </>
  );
}
