// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useEffect, useId, useRef } from 'react';

function display(value: string | string[]) {
  if (Array.isArray(value)) return value.length
    ? <ul>{value.map((tag, i) => <li key={i}>{tag}</li>)}</ul>
    : '(no tags)';
  return value || '(empty)';
}

export function VoiceConflict({ saved, choice, resolve, field = 'voice', saveAction = 'Save' }: {
  saved: string | string[]; choice: string | string[]; field?: string; saveAction?: string; resolve: (reapply: boolean | null) => void;
}) {
  const dialog = useRef<HTMLDialogElement>(null);
  const title = useId();
  useEffect(() => {
    const el = dialog.current!;
    el.showModal();
    return () => el.close();
  }, []);
  return (
    <dialog className="voice-creator-dialog voice-review-conflict" ref={dialog} aria-labelledby={title}
      onCancel={(e) => { e.preventDefault(); resolve(null); }}>
      <h3 className="voice-creator-heading" id={title}>Saved {field} changed</h3>
      <div className="voice-creator-body">
        {field === 'voice' ? <>Saved voice: {saved}. Your choice: {choice}. Choose a voice, then {saveAction} again.</> : <>
          <div style={{ whiteSpace: 'pre-wrap' }}>Saved {field}: {display(saved)}</div>
          <div style={{ whiteSpace: 'pre-wrap' }}>Your choice: {display(choice)}</div>
          Choose which to keep, then {saveAction} again.
        </>}
      </div>
      <footer>
        <button type="button" className="settings-btn" onClick={() => resolve(null)}>Cancel</button>
        <button type="button" className="settings-btn" onClick={() => resolve(false)}>Use saved {field}</button>
        <button type="button" className="settings-btn" onClick={() => resolve(true)}>Reapply my choice</button>
      </footer>
    </dialog>
  );
}
