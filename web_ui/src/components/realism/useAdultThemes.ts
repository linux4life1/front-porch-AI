import { useEffect, useState } from 'react';
import { api } from '../../api/client';

export function useAdultFlags(): { adult: boolean; afterglow: boolean; planner: boolean } {
  const [flags, setFlags] = useState({ adult: false, afterglow: false, planner: false });
  useEffect(() => {
    let alive = true;
    Promise.resolve()
      .then(() =>
        api.get<{
          realism?: { adultThemesEnabled?: boolean; nsfwCooldownDefault?: boolean; plannerEnabled?: boolean };
        }>(
          '/api/settings',
        ),
      )
      .then((s) => {
        if (!alive) return;
        const adult = s.realism?.adultThemesEnabled === true;
        setFlags({
          adult,
          afterglow: adult && s.realism?.nsfwCooldownDefault === true,
          planner: s.realism?.plannerEnabled === true,
        });
      })
      .catch(() => {
        /* stay hidden — see above */
      });
    return () => {
      alive = false;
    };
  }, []);
  return flags;
}
