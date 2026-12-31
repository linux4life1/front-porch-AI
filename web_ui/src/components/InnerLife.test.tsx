// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { renderToStaticMarkup } from 'react-dom/server';
import { expect, it, vi } from 'vitest';
import { InnerLifeRow, InnerLifeSettings } from './InnerLife';

it('keeps reveal dependent on the simulation and separate from its switch', () => {
  const controls = (enabled: boolean) => {
    const root = document.createElement('div');
    root.innerHTML = renderToStaticMarkup(
      <InnerLifeSettings enabled={enabled} reveal={false} onEnable={vi.fn()} onReveal={vi.fn()} />,
    );
    return Array.from(root.querySelectorAll('input'));
  };
  const off = controls(false);
  expect(off.map(input => input.getAttribute('aria-label'))).toEqual(['Inner Life', 'Show inner feelings']);
  expect(off.map(input => input.disabled)).toEqual([false, true]);
  const on = controls(true);
  expect(on.map(input => input.checked)).toEqual([true, false]);
  expect(on[1].disabled).toBe(false);
});

it('starts closed and treats stored explanations as text', () => {
  const root = document.createElement('div');
  root.innerHTML = renderToStaticMarkup(<InnerLifeRow lines={['fear · private — <em>distance</em>']} />);
  expect(root.querySelector('details')?.open).toBe(false);
  expect(root.querySelector('em')).toBeNull();
  expect(root.textContent).toContain('distance');
  expect(renderToStaticMarkup(<InnerLifeRow lines={[]} />)).toContain('No other feelings right now.');
});
