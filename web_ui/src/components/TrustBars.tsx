// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import type { Realism } from './chatTypes';
import { StatBar } from './StatBar';

function trustFill(score: number) {
  return score < 0 ? 'var(--negative-accent, var(--danger))' : 'var(--porch-amber)';
}

export function TrustBars({ trust, longTermTrust, classicTrustEnabled }: Pick<Realism, 'trust' | 'longTermTrust' | 'classicTrustEnabled'>) {
  const classic = classicTrustEnabled ?? longTermTrust === undefined;
  const rung = classic ? undefined : trust.rung;
  const value = rung ? `${rung.points}/${rung.target}` : trust.level;
  return (
    <>
      <StatBar
        label={classic ? 'Trust' : 'Short-Term Trust'}
        value={`${trust.tier} · ${value}`}
        percent={trust.percent}
        details={trust.details}
        fill={classic ? (trust.level < 0 ? 'var(--danger)' : 'var(--accent-amber)') : trustFill(trust.level)}
      />
      {!classic && longTermTrust && (
        <StatBar
          label="Long-Term Trust"
          value={`${longTermTrust.label} · ${longTermTrust.score}`}
          percent={longTermTrust.percent}
          details={longTermTrust.details}
          fill={trustFill(longTermTrust.score)}
        />
      )}
    </>
  );
}
