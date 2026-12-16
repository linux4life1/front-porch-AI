// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useEffect, useId, useRef } from 'react';

export function VoiceConflict({ saved, choice, resolve, saveAction = 'Save' }: {
  saved: string; choice: string; saveAction?: string; resolve: (reapply: boolean | null) => void;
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
      <h3 className="voice-creator-heading" id={title}>Saved voice changed</h3>
      <div className="voice-creator-body">
        Saved voice: {saved}. Your choice: {choice}. Choose a voice, then {saveAction} again.
      </div>
      <footer>
        <button type="button" className="settings-btn" onClick={() => resolve(null)}>Cancel</button>
        <button type="button" className="settings-btn" onClick={() => resolve(false)}>Use saved voice</button>
        <button type="button" className="settings-btn" onClick={() => resolve(true)}>Reapply my choice</button>
      </footer>
    </dialog>
  );
}
