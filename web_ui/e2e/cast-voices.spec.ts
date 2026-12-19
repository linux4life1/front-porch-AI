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

test('a stale cast correction cannot overwrite a changed opening or lose unrelated edits', async ({ page, request, allowHttp, acceptConfirms, createVoiceCharacter }, info) => {
  acceptConfirms(true);
  const name = 'Two editors ' + info.project.name + Date.now();
  const id = await createVoiceCharacter({
    name, cardType: 'scenario', firstMessage: '“Go.”',
    voiceCast: { version: 1, mode: 'fixed', roles: [{ id: 'a', name: 'Owen', aliases: '', voice: 'am_adam' }], opening: {} },
  });
  const cards = await (await request.get('/api/characters')).json() as Card[];
  const companion = cards.find((c) => c.name === 'Porch Tester')!;
  expect((await request.post('/api/groups', { data: { name, memberIds: [id, companion.id] } })).ok()).toBe(true);
  const { groups } = await (await request.get('/api/groups')).json() as { groups: (Card & { members: Card[] })[] };
  const group = groups.find((g) => g.name === name)!;
  const member = group.members.find((m) => m.name === name)!;
  const groupPath = '/api/groups/' + group.id;
  const button = (label: string) => page.getByRole('button', { name: label, exact: true });
  const cast = page.getByRole('dialog', { name: 'Cast voices' });
  const picker = cast.getByRole('combobox', { name: 'Assign speaker' });
  try {
    for (const path of ['/api/characters/' + id, groupPath + '/members/' + member.id]) {
      const route = path.startsWith(groupPath) ? path.slice(4) + '/edit' : '/edit/' + id;
      await openRoute(page, route);
      const edit = async () => {
        await button('Cast voices').click();
        await picker.selectOption({ label: 'Owen' });
        await button('Apply voices').click();
      };
      const detail = async () => (await request.get(path + '/detail')).json();
      const save = async () => {
        const result = page.waitForResponse((r) => r.request().method() === 'POST' && r.url().endsWith(path));
        await button('Save').click();
        return (await result).status();
      };
      await edit();
      // A second author saves through the same host while the draft stays open.
      expect((await request.post(path, { data: { firstMessage: 'Bell. “Go.”' } })).ok()).toBe(true);
      allowHttp((url, status) => status === 409 && url.endsWith(path));
      expect(await save()).toBe(409);
      await expect(page.getByRole('alert')).toContainText('opening changed');
      await button('Cast voices').click();
      await expect(picker.locator('option:checked')).toHaveText('Owen');
      expect(await detail()).toMatchObject({ firstMessage: 'Bell. “Go.”', voiceCast: { opening: {} } });
      await page.reload();
      await edit();
      expect((await request.post(path, { data: { description: 'New prose' } })).ok()).toBe(true);
      expect(await save()).toBe(200);
      await expect(page).not.toHaveURL(/#\/(?:edit\/|groups\/[^/]+\/members\/)/);
      const saved = await detail();
      expect(saved.description).toBe('New prose');
      expect(Object.values(saved.voiceCast.opening)).toEqual(['a']);

      await openRoute(page, route);
      await page.getByLabel('Card type').selectOption('character');
      expect((await request.post(path, { data: { description: 'Later prose' } })).ok()).toBe(true);
      expect(await save()).toBe(200);
      await expect(page).not.toHaveURL(/#\/(?:edit\/|groups\/[^/]+\/members\/)/);
      expect(await detail()).toMatchObject({ cardType: 'character', description: 'Later prose', voiceCast: saved.voiceCast });
    }
  } finally {
    await page.goto('about:blank');
    expect((await request.post(groupPath + '/delete')).ok()).toBe(true);
  }
});
