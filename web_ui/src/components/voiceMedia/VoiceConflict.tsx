// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useEffect, useId, useRef } from 'react';

export function VoiceConflict({ saved, choice, resolve, field = 'voice', saveAction = 'Save' }: {
  saved: string; choice: string; field?: string; saveAction?: string; resolve: (reapply: boolean | null) => void;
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
        <p>Saved {field}: {saved || '(empty)'}</p>
        <p>Your choice: {choice || '(empty)'}</p>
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
