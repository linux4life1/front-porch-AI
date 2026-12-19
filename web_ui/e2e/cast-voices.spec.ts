// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later


import { expect, openRoute, test } from './support/fixtures';

interface Card { id: string; name: string }
const opening = 'The station clock strikes. “Last train,” calls Cap. “Wait!”';

test('Scenario opening voices, private member edit and persistent chat correction', async ({ page, request }, info) => {
  page.setDefaultTimeout(9000);
  const name = 'Midnight Platform ' + info.project.name + Date.now();
  const groupName = 'Depot ' + name;
  const button = (label: string) => page.getByRole('button', { name: label, exact: true });
  const dialog = page.getByRole('dialog', { name: 'Cast voices' });
  const assignments = dialog.getByRole('combobox', { name: 'Assign speaker' });
  const state = async () => (await request.get('/api/chat/state')).json();
  const plan = async () => {
    const message = (await state()).messages[0];
    expect(message.text).toBe(opening);
    expect(message.speechRef).toBeTruthy();
    const response = await request.post('/api/voice/cast', { data: { action: 'play', speechRef: message.speechRef, text: opening } });
    expect(response.ok()).toBeTruthy();
    const { parts } = await response.json();
    expect(parts.map((p: { text: string }) => p.text).join('')).toBe(opening);
    return parts.map((p: { text: string; voiceKey?: string }) => [p.text, p.voiceKey || null]);
  };
  const groups = async () => (await (await request.get('/api/groups')).json()).groups as (Card & { members: Card[] })[];
  const cards = async () => (await request.get('/api/characters')).json() as Promise<Card[]>;
  try {
    if (info.project.name === 'phone-webkit') await page.setViewportSize({ width: 360, height: 740 });
    await openRoute(page, '/create');
    await page.getByLabel('Name').first().fill(name);
    await page.getByLabel('Card type').selectOption('scenario');
    await button('Next →').click();
    await page.getByLabel('Setting', { exact: true }).fill('A station at the end of the line.');
    await button('Next →').click();
    await page.getByLabel('Opening message', { exact: true }).fill(opening);
    await button('Cast voices').click();
    await expect(dialog.getByText('Preview opening')).toBeDisabled();
    for (const [speaker, alias, voice] of [['Captain', 'Cap', 'af_bella'], ['Owen', '', 'am_adam']]) {
      await dialog.getByText('Add speaker').click();
      await dialog.getByLabel('Speaker', { exact: true }).fill(speaker);
      await dialog.getByLabel('Aliases (comma-separated)').fill(alias);
      await dialog.getByRole('combobox', { name: 'Voice', exact: true }).selectOption(voice);
    }
    await assignments.last().selectOption({ label: 'Owen' });
    await button('Apply voices').click();
    for (let step = 0; step < 3; step++) await button('Next →').click();
    await button('Create character').click();
    await page.waitForURL(/#\/chat$/);
    await expect(page.locator('.chat-messages')).toContainText(opening);
    const expected = [['The station clock strikes. ', 'af_heart'], ['“Last train,”', 'af_bella'], [' calls Cap. ', 'af_heart'], ['“Wait!”', 'am_adam']];
    expect(await plan()).toEqual(expected);
    const solo = await state();
    await button('Cast voices').click();
    await expect(assignments.last().locator('option:checked')).toHaveText('Owen');
    await assignments.first().selectOption({ label: 'Owen' });
    await button('Save for chat').click();
    await expect(dialog).toBeHidden();
    await page.reload();
    await expect(page.locator('.chat-messages')).toContainText(opening);
    expected[1][1] = 'am_adam';
    expect(await plan()).toEqual(expected);
    await button('Cast voices').click();
    await expect(assignments.first().locator('option:checked')).toHaveText('Owen');
    await assignments.last().selectOption('?');
    await button('Save for chat').click();
    await expect(dialog).toBeHidden();
    expect(await plan()).toEqual([expected[0], expected[1], [' calls Cap. “Wait!”', 'af_heart']]);
    await button('Cast voices').click();
    await button('Reset cast and this reply').click();
    await expect(dialog).toBeHidden();
    expected[1][1] = 'af_bella';
    expect(await plan()).toEqual(expected);
    const companion = (await cards()).find((c) => c.name === 'Porch Tester')!;
    expect((await request.post('/api/groups', { data: { name: groupName, memberIds: [solo.character.id, companion.id] } })).ok()).toBe(true);
    const group = (await groups()).find((g) => g.name === groupName)!;
    await openRoute(page, '/groups/' + group.id + '/edit');
    await button('Edit ' + name + "'s card").click();
    await button('Cast voices').click();
    await dialog.getByRole('button', { name: /^Captain/ }).click();
    await dialog.getByLabel('Speaker', { exact: true }).fill('Conductor');
    await button('Apply voices').click();
    await button('Save').click();
    await button('Edit ' + name + "'s card").click();
    await button('Cast voices').click();
    await expect(dialog.getByRole('button', { name: /^Conductor/ })).toBeVisible();
    await dialog.getByRole('button', { name: 'Cancel' }).click();
    await openRoute(page, '/edit/' + solo.character.id);
    await button('Cast voices').click();
    await expect(dialog.getByRole('button', { name: /^Captain/ })).toBeVisible();
    await expect(assignments.last().locator('option:checked')).toHaveText('Owen');
    await dialog.getByRole('button', { name: 'Cancel' }).click();
  } finally {
    const group = (await groups()).find((g) => g.name === groupName);
    if (group) expect((await request.post('/api/groups/' + group.id + '/delete')).ok()).toBe(true);
    const card = (await cards()).find((c) => c.name === name);
    if (card) expect((await request.post('/api/characters/' + card.id + '/delete')).ok()).toBe(true);
  }
});
