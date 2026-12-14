// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { renderToStaticMarkup } from 'react-dom/server';
import { describe, expect, it } from 'vitest';
import { TrustBars } from './TrustBars';

const shortTerm = { level: -18, tier: 'Cautious', percent: 0.2 };

describe('TrustBars', () => {
  it('renders both scopes and ladder progress in order', () => {
    const view = renderToStaticMarkup(
      <TrustBars trust={shortTerm} longTermTrust={{ score: 450, level: 3, label: 'Trusted', percent: 0.25 }} />,
    );
    expect(view).toContain('Short-Term Trust');
    expect(view).toContain('Long-Term Trust');
    expect(view.indexOf('Short-Term Trust')).toBeLessThan(view.indexOf('Long-Term Trust'));
    expect(view).toContain('Trusted · 450');
    expect(view).toContain('width:25%');
  });

  it('counts only points in the current short-term rung', () => {
    const longTermTrust = { score: 450, level: 3, label: 'Trusted', percent: 0.25 };
    const before = { level: 109, tier: 'Deeply Trusting', percent: 29 / 30, rung: { points: 29, target: 30 } };
    const after = { level: 110, tier: 'Implicit Trust', percent: 0, rung: { points: 0, target: 35 } };
    expect(renderToStaticMarkup(<TrustBars trust={before} longTermTrust={longTermTrust} />)).toContain('Deeply Trusting · 29/30');
    const view = renderToStaticMarkup(<TrustBars trust={after} longTermTrust={longTermTrust} />);
    expect(view).toContain('Implicit Trust · 0/35');
    expect(view).toContain('width:0%');
  });

  it('uses the classic label and only one bar with the preference on', () => {
    const view = renderToStaticMarkup(
      <TrustBars trust={shortTerm} classicTrustEnabled longTermTrust={{ score: 450, level: 3, label: 'Trusted', percent: 0.25 }} />,
    );
    expect(view).toContain('>Trust<');
    expect(view).toContain('width:20%');
    expect(view).not.toContain('Short-Term Trust');
    expect(view).not.toContain('Long-Term Trust');
  });

  it('keeps the original bar when an older server omits the split fields', () => {
    const view = renderToStaticMarkup(<TrustBars trust={shortTerm} />);
    expect(view).toContain('>Trust<');
    expect(view).toContain('Cautious · -18');
    expect(view).not.toContain('Long-Term Trust');
  });
});
