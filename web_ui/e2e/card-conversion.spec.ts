// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { expect, openRoute, test as base } from './support/fixtures';

const test = base.extend<{ card: { id: string; name: string } }>({
  card: async ({ request }, use, info) => {
    const name = `Station Guide ${info.project.name} ${Date.now()}`;
    const created = await request.post('/api/characters/create', {
      data: { name, description: 'Guide', scenario: 'Night market', firstMessage: 'Welcome!' },
    });
    expect(created.ok()).toBe(true);
    const { id } = await created.json();
    await use({ id, name });
    const { groups } = await (await request.get('/api/groups')).json() as { groups: { id: string; name: string }[] };
    const group = groups.find((g) => g.name === name);
    if (group) expect((await request.post(`/api/groups/${group.id}/delete`)).ok()).toBe(true);
    expect((await request.post(`/api/characters/${id}/delete`)).ok()).toBe(true);
  },
});

test('convert an existing Character and recover each type’s instructions', async ({ page, card }) => {
  const { id } = card;
  const type = page.getByLabel('Card type');
  const edit = async (mode: string) => {
    await openRoute(page, `/edit/${id}`);
    await expect(type).toHaveValue(mode);
  };
  const save = async () => {
    await page.getByRole('button', { name: 'Save', exact: true }).click();
    await expect(page).not.toHaveURL(/#\/edit\//);
  };
  await edit('character');
  await type.selectOption('bot');
  await expect(page.getByText(/Description → Role/)).toBeVisible();
  await expect(page.getByLabel('Scope', { exact: true })).toHaveValue('Night market');
  const instructions = page.getByRole('textbox', { name: 'Behavior instructions', exact: true });
  await instructions.fill('Offer one tip.');
  await save();

  await edit('bot');
  await type.selectOption('scenario');
  await expect(page.getByLabel('Scene notes', { exact: true })).toHaveValue('Guide');
  const rules = page.getByRole('textbox', { name: 'Facilitation rules', exact: true });
  await expect(rules).toHaveValue('');
  await rules.fill('Describe the stalls.');
  await expect(page.getByRole('checkbox', { name: /Keep Bot instructions/ })).toBeChecked();
  await save();

  await edit('scenario');
  await type.selectOption('character');
  await save();
  await edit('character');
  await expect(page.getByLabel('Scenario', { exact: true })).toHaveValue('Night market');
  await type.selectOption('scenario');
  await expect(rules).toHaveValue('Describe the stalls.');
  await type.selectOption('bot');
  await expect(instructions).toHaveValue('Offer one tip.');
  const keepRules = page.getByRole('checkbox', { name: /Keep Scenario rules/ });
  const keepBot = page.getByRole('checkbox', { name: /Keep Bot instructions/ });
  await keepRules.uncheck();
  await type.selectOption('character');
  await expect(keepRules).not.toBeChecked();
  await expect(keepBot).toBeChecked();
  await type.selectOption('bot');
  await expect(keepRules).not.toBeChecked();
  await save();
  await edit('bot');
  await type.selectOption('scenario');
  await expect(rules).toHaveValue('');
  await type.selectOption('bot');
  await expect(instructions).toHaveValue('Offer one tip.');
  await type.selectOption('character');
  await keepBot.focus();
  await keepBot.press('Space');
  await type.selectOption('scenario');
  await expect(keepBot).not.toBeChecked();
  await expect(page.getByText('Saving will remove these instructions from the card.')).toBeVisible();
  await save();
  await edit('scenario');
  await type.selectOption('bot');
  await expect(instructions).toHaveValue('');
});

test('a group member keeps its private instructions through a conversion', async ({ page, request, card }) => {
  const { id, name } = card;
  const cards = await (await request.get('/api/characters')).json() as { id: string; name: string }[];
  const companion = cards.find((card) => card.name === 'Porch Tester')!;
  expect((await request.post('/api/groups', { data: { name, memberIds: [id, companion.id] } })).ok()).toBe(true);
  const { groups } = await (await request.get('/api/groups')).json() as {
    groups: { id: string; name: string; members: { id: string; name: string }[] }[];
  };
  const group = groups.find((g) => g.name === name)!;
  const member = group.members.find((m) => m.name === name)!;
  const route = `/groups/${group.id}/members/${member.id}/edit`;
  await openRoute(page, route);
  const behavior = page.getByRole('textbox', { name: 'Behavior instructions', exact: true });
  await page.getByLabel('Card type').selectOption('bot');
  await behavior.fill('Group only.');
  await page.getByLabel('Card type').selectOption('scenario');
  await page.getByRole('button', { name: 'Save', exact: true }).click();
  await expect(page).toHaveURL(new RegExp(`#/groups/${group.id}/edit$`));
  await openRoute(page, route);
  await expect(page.getByLabel('Card type')).toHaveValue('scenario');
  await page.getByLabel('Card type').selectOption('bot');
  await expect(behavior).toHaveValue('Group only.');
  const library = await (await request.get(`/api/characters/${id}/detail`)).json();
  expect(library).toMatchObject({ cardType: 'character', behaviorInstructions: '' });
});
