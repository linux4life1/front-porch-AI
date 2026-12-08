// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { act } from 'react';
import { createRoot, type Root } from 'react-dom/client';
import { afterEach, beforeEach, expect, test } from 'vitest';
import type { StoopCard } from '../../stoop/stoopTypes';
import { StoopBadges } from './StoopCardTile';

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

function cardWithMode(block: unknown): StoopCard {
  const card: Record<string, unknown> = {
    id: 'c1',
    name: 'TestBot',
    summary: '',
    type: 'SOLO',
    nsfw: false,
    score: 0,
    downloadCount: 0,
    modPick: false,
    creator: null,
    primaryAssetId: null,
    tokenCount: null,
  };
  if (block !== undefined) {
    card.card = { extensions: { front_porch_card_mode: block } };
  }
  return card as unknown as StoopCard;
}

function render(card: StoopCard) {
  act(() => root.render(<StoopBadges card={card} />));
}

test('Assistant and Scenario mode blocks badge the card', () => {
  render(cardWithMode({ version: 1, kind: 'bot', behavior_instructions: 'x' }));
  expect(container.querySelector('.stoop-badge.assistant')?.textContent).toBe('Assistant');

  render(cardWithMode({ version: 1, kind: 'scenario', facilitation_rules: 'x' }));
  expect(container.querySelector('.stoop-badge.scenario')?.textContent).toBe('Scenario');
});

test('the server cardMode field badges a list row without an envelope', () => {
  const row = { ...cardWithMode(undefined), cardMode: 'bot' } as unknown as StoopCard;
  render(row);
  expect(container.querySelector('.stoop-badge.assistant')?.textContent).toBe('Assistant');

  const scenarioRow = { ...cardWithMode(undefined), cardMode: 'scenario' } as unknown as StoopCard;
  render(scenarioRow);
  expect(container.querySelector('.stoop-badge.scenario')?.textContent).toBe('Scenario');

  const unknownRow = { ...cardWithMode(undefined), cardMode: 'gremlin' } as unknown as StoopCard;
  render(unknownRow);
  expect(container.textContent).not.toContain('Assistant');
});

test('ordinary and malformed blocks badge nothing', () => {
  render(cardWithMode(undefined));
  expect(container.querySelector('.stoop-badge.assistant')).toBeNull();
  expect(container.querySelector('.stoop-badge.scenario')).toBeNull();

  render(cardWithMode({ version: 2, kind: 'bot' }));
  expect(container.textContent).not.toContain('Assistant');
  render(cardWithMode({ version: 1, kind: 'gremlin' }));
  expect(container.textContent).not.toContain('Scenario');
});