// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useCallback, useEffect, useState } from 'react';
import { api } from '../../api/client';
import { ChatSocket } from '../../api/ws';

export function usePassageOfTime(): boolean {
  const [on, setOn] = useState(true);
  const read = useCallback((alive: () => boolean) => {
    api
      .get<{ realism?: { passageOfTimeDefault?: boolean } }>('/api/settings')
      .then((s) => {
        if (alive()) setOn(s.realism?.passageOfTimeDefault !== false);
      })
      .catch((e) => {
        console.warn('Could not read Passage of Time for the Needs note', e);
      });
  }, []);
  useEffect(() => {
    let alive = true;
    const isAlive = () => alive;
    read(isAlive);
    const socket = new ChatSocket((e) => {
      if (e.event === 'settings_changed' || e.event === 'connected') read(isAlive);
    });
    socket.connect();
    return () => {
      alive = false;
      socket.close();
    };
  }, [read]);
  return on;
}
