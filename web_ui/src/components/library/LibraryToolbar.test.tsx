// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { act } from 'react';
import { createRoot, type Root } from 'react-dom/client';
import { afterEach, beforeEach, describe, expect, it } from 'vitest';
import { SelectionBar } from './LibraryToolbar';

let container: HTMLDivElement;
let root: Root;

beforeEach(() => {
  container = document.createElement('div');
  document.body.append(container);
  root = createRoot(container);
});

afterEach(() => {
  act(() => root.unmount());
  container.remove();
});

const noop = () => {};

describe('SelectionBar parity', () => {
  it('shows hidden count only when selections are hidden', () => {
    act(() =>
      root.render(
        <SelectionBar
          count={3}
          hiddenCount={0}
          organizing={false}
          selectionPending={false}
          onSelectAll={noop}
          onSelectNone={noop}
          onMove={noop}
          onChangeType={noop}
          onDelete={noop}
          onCancel={noop}
        />,
      ),
    );
    expect(container.querySelector('.sel-summary')?.textContent).toBe('3 selected');

    act(() =>
      root.render(
        <SelectionBar
          count={3}
          hiddenCount={2}
          organizing={false}
          selectionPending={false}
          onSelectAll={noop}
          onSelectNone={noop}
          onMove={noop}
          onChangeType={noop}
          onDelete={noop}
          onCancel={noop}
        />,
      ),
    );
    expect(container.querySelector('.sel-summary')?.textContent).toBe('3 selected (2 hidden)');
  });

  it('preserves data-organizing on .sel-count for Organize-mode accent styling', () => {
    act(() =>
      root.render(
        <SelectionBar
          count={3}
          hiddenCount={0}
          organizing={false}
          selectionPending={false}
          onSelectAll={noop}
          onSelectNone={noop}
          onMove={noop}
          onChangeType={noop}
          onDelete={noop}
          onCancel={noop}
        />,
      ),
    );
    expect(container.querySelector('.sel-count[data-organizing]')).toBeNull();

    act(() =>
      root.render(
        <SelectionBar
          count={3}
          hiddenCount={2}
          organizing={true}
          selectionPending={false}
          onSelectAll={noop}
          onSelectNone={noop}
          onMove={noop}
          onChangeType={noop}
          onDelete={noop}
          onCancel={noop}
        />,
      ),
    );
    expect(container.querySelector('.sel-count[data-organizing]')?.textContent).toBe('3 selected');
  });
});
