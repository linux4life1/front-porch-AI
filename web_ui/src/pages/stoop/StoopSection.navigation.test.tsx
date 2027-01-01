// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import type { ReactNode } from 'react';
import { renderToStaticMarkup } from 'react-dom/server';
import { MemoryRouter, Route, Routes } from 'react-router-dom';
import { expect, it, vi } from 'vitest';
import { StoopSection } from './StoopSection';

vi.mock('../../stoop/StoopContext', () => ({
  StoopProvider: ({ children }: { children: ReactNode }) => children,
  useStoop: () => ({ user: { displayName: 'Skylar' }, unread: 0 }),
}));

function renderBrowse(path: string) {
  const page = document.createElement('div');
  page.innerHTML = renderToStaticMarkup(
    <MemoryRouter initialEntries={[path]}>
      <Routes>
        <Route path="/stoop/*" element={<StoopSection />} />
      </Routes>
    </MemoryRouter>,
  );
  return page;
}

it('selects only All on an unfiltered Browse page', () => {
  const page = renderBrowse('/stoop/browse');
  const pressed = page.querySelectorAll('.stoop-types [aria-pressed=true]');
  expect(pressed).toHaveLength(1);
  expect(pressed[0].textContent).toBe('All');
  expect(page.querySelector('.stoop-filters strong')?.textContent).toBe('Browse all');
});

it('highlights Browse and keeps the Stoop navigation rooted on a filtered page', () => {
  const page = renderBrowse('/stoop/browse?type=world');
  const active = page.querySelectorAll('.stoop-tab.active');
  expect(page.querySelector('.stoop-types [aria-pressed=true]')?.textContent).toBe('Worlds');
  expect(page.querySelectorAll('.stoop-types button')).toHaveLength(4);
  expect(active).toHaveLength(1);
  expect(active[0].textContent).toBe('Browse');
  expect(page.querySelector('.stoop-bell')?.getAttribute('href')).toBe('/stoop/inbox');
  expect(page.querySelector('.stoop-tab')?.getAttribute('href')).toBe('/stoop');
  expect(page.querySelector('.stoop-tab-name')?.closest('a')?.getAttribute('href')).toBe('/stoop/account');
});
