// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { renderToStaticMarkup } from 'react-dom/server';
import { expect, it, vi } from 'vitest';
import { InnerLifeRow, InnerLifeSettings, MoodBar } from './InnerLife';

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
  root.innerHTML = renderToStaticMarkup(<InnerLifeRow enabled onChange={vi.fn()} lines={[]} feelings={[
    { name: 'Fear', strength: 'Moderate', level: 2, open: false, explanation: '<em>distance</em>' },
  ]} />);
  expect(root.querySelector('input[aria-label="Inner Life for this character"]')).not.toBeNull();
  expect(root.querySelector('details')?.open).toBe(false);
  expect(root.querySelector('summary')?.firstElementChild?.classList.contains('card-chev')).toBe(true);
  expect(root.querySelector('strong')?.textContent).toBe('Fear');
  expect(root.querySelectorAll('.inner-life-meter .filled')).toHaveLength(2);
  expect(root.textContent).toContain('Private');
  expect(root.querySelector('em')).toBeNull();
  expect(root.textContent).toContain('distance');
  expect(renderToStaticMarkup(<InnerLifeRow lines={['older client text']} />)).toContain('older client text');
  expect(renderToStaticMarkup(<InnerLifeRow lines={[]} />)).toContain('No other feelings right now.');
});

it('keeps the primary mood and switch when a secondary feeling is paused', () => {
  const root = document.createElement('div');
  root.innerHTML = renderToStaticMarkup(<>
    <MoodBar label="stunned" level={3} />
    <InnerLifeRow enabled={false} lines={['private']} />
  </>);
  expect(root.querySelector('input')?.checked).toBe(false);
  expect(root.querySelector('details')).toBeNull();
  expect(root.textContent).not.toContain('private');
  expect(root.textContent).toContain('Mood: Stunned');
  expect(root.textContent).toContain('Strong');
  expect(root.querySelectorAll('.inner-life-meter .filled')).toHaveLength(3);
});
