// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Shared expandable prose field with explicit Apply/Cancel semantics. Used by
// the approved character, group and World description fields. The inline
// value stays owned by the host form; the full-page editor edits a snapshot
// and hands it back once on Apply. Save remains the host form's job.

import { useCallback, useState } from 'react';
import { DraftTextEditor } from './DraftTextEditor';
import { HighlightedTextArea } from './HighlightedTextArea';

export function ExpandableTextField({
  label,
  value,
  onChange,
  rows = 3,
  placeholder,
  ariaLabel,
  describedBy,
  helpText,
  highlighted = false,
  disabled = false,
  readOnly = false,
  maxLength,
}: {
  label: string;
  value: string;
  onChange: (next: string) => void;
  rows?: number;
  placeholder?: string;
  ariaLabel?: string;
  describedBy?: string;
  /** Help shown inside the full-page editor, e.g. card-type guidance. */
  helpText?: string;
  /** True for fields that already supported {{macro}} highlighting. */
  highlighted?: boolean;
  disabled?: boolean;
  readOnly?: boolean;
  maxLength?: number;
}) {
  const [open, setOpen] = useState(false);
  const closeEditor = useCallback(() => setOpen(false), []);
  const applyEditor = useCallback(
    (next: string) => {
      setOpen(false);
      if (next !== value) onChange(next);
    },
    [onChange, value],
  );
  const locked = disabled || readOnly;
  const accessibleName = ariaLabel ?? label;

  return (
    <>
      <div className="macro-field field-expand-field">
        <div className="macro-field-head field-expand-head">
          <span>{label}</span>
          {!locked && (
            <button
              type="button"
              className="icon-btn macro-expand field-expand-btn"
              title={`Expand ${label}`}
              aria-label={`Expand ${label}`}
              aria-haspopup="dialog"
              onClick={() => setOpen(true)}
            >
              <span aria-hidden="true">⤢</span>
            </button>
          )}
        </div>
        {highlighted ? (
          <HighlightedTextArea
            value={value}
            onChange={onChange}
            rows={rows}
            placeholder={placeholder}
            ariaLabel={accessibleName}
            describedBy={describedBy}
            disabled={disabled}
            readOnly={readOnly}
            maxLength={maxLength}
          />
        ) : (
          <textarea
            className="field-expand-input"
            value={value}
            rows={rows}
            placeholder={placeholder}
            aria-label={accessibleName}
            aria-describedby={describedBy}
            disabled={disabled}
            readOnly={readOnly}
            maxLength={maxLength}
            onChange={(e) => onChange(e.target.value)}
          />
        )}
      </div>
      {open && !locked && (
        <DraftTextEditor
          title={label}
          initialValue={value}
          placeholder={placeholder}
          highlighted={highlighted}
          helpText={helpText}
          describedBy={describedBy}
          maxLength={maxLength}
          onApply={applyEditor}
          onCancel={closeEditor}
        />
      )}
    </>
  );
}
