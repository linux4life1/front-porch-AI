// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { expect, openRoute, test } from './support/fixtures';

test('change a mixed selection including a hidden group without editing its library originals', async ({ page, request }) => {
  const prefix = `Ferry ${Date.now()}`;
  const ids: string[] = [];
  let groupId = '';
  const detail = async (id: string) => (await request.get(`/api/characters/${id}/detail`)).json();
  try {
    for (const title of ['Guide', 'Pilot', 'Pier']) {
      const created = await request.post('/api/characters/create', {
        data: {
          name: `${prefix} ${title}`, description: title, firstMessage: 'Welcome!',
          ...(title === 'Guide' ? { cardType: 'bot', behaviorInstructions: 'Share a map.' } : {}),
        },
      });
      expect(created.ok()).toBe(true);
      ids.push((await created.json()).id);
    }
    const groupName = `${prefix} Crew`;
    expect((await request.post('/api/groups', { data: { name: groupName, memberIds: ids.slice(0, 2) } })).ok()).toBe(true);
    const { groups } = await (await request.get('/api/groups')).json() as {
      groups: { id: string; name: string; members: { id: string }[] }[];
    };
    const group = groups.find(g => g.name === groupName)!;
    groupId = group.id;

    // Reject the entire malformed request before touching the first card.
    const bad = await request.post('/api/characters/bulk-type', {
      data: { cardType: 'scenario', targets: [{ id: ids[0] }, { id: ids[1], groupId: '' }] },
    });
    expect(bad.status()).toBe(400);
    expect(await detail(ids[0])).toMatchObject({ cardType: 'bot' });

    await openRoute(page, '/');
    const search = page.getByPlaceholder('Search characters…');
    await search.fill(prefix);
    const card = (title: string) => page.locator('.lib-open').filter({ hasText: `${prefix} ${title}` });
    await expect(card('Guide')).toBeVisible();
    await page.getByTitle(/Multi-select characters/).click();
    for (const [index, title] of ['Crew', 'Guide', 'Pier'].entries()) {
      await card(title).click();
      await expect(page.getByText(`${index + 1} selected`, { exact: true })).toBeVisible();
    }
    await page.getByLabel('Filter by card type').selectOption('character');
    await expect(card('Crew')).toHaveCount(0);
    await expect(card('Guide')).toHaveCount(0);
    await expect(card('Pier')).toBeVisible();
    await expect(card('Pilot')).toBeVisible();
    const bar = page.locator('.selection-bar');
    await expect(bar).toContainText('3 selected (2 hidden)');
    const gridBox = await page.locator('.lib-grid').first().boundingBox();
    const barBox = await bar.boundingBox();
    expect(gridBox && barBox && barBox.y > gridBox.y).toBe(true);
    const change = page.getByRole('button', { name: 'Change type', exact: true });
    await change.click();
    const dialog = page.getByRole('dialog', { name: 'Change card type' });
    await expect(dialog).toContainText('2 library cards and 2 private group members');
    await expect(dialog).toContainText('Includes 2 hidden');
    await expect(dialog.getByRole('button', { name: 'Change type' })).toBeDisabled();
    await dialog.getByLabel('New card type').selectOption('Bot');
    await dialog.getByRole('button', { name: 'Cancel' }).click();
    await expect(page.getByText('3 selected')).toBeVisible();
    expect(await detail(ids[2])).toMatchObject({ cardType: 'character' });

    await change.click();
    await dialog.getByLabel('New card type').selectOption('Scenario');
    await expect(dialog).toContainText('Player mode');
    await dialog.getByRole('button', { name: 'Change to Scenario' }).click();
    await expect(dialog).toContainText('4 changed to Scenario');
    await dialog.getByRole('button', { name: 'Done' }).click();
    await expect(change).toHaveCount(0);
    expect(await detail(ids[0])).toMatchObject({ cardType: 'scenario', behaviorInstructions: 'Share a map.' });
    expect(await detail(ids[1])).toMatchObject({ cardType: 'character' });
    expect(await detail(ids[2])).toMatchObject({ cardType: 'scenario', description: 'Pier' });
    for (const member of group.members) {
      const res = await request.get(`/api/groups/${groupId}/members/${member.id}/detail`);
      expect(await res.json()).toMatchObject({ cardType: 'scenario' });
    }
  } finally {
    if (groupId) await request.post(`/api/groups/${groupId}/delete`);
    for (const id of ids) await request.post(`/api/characters/${id}/delete`);
  }
});

test('Select all converts more than one batch and a retry skips matching cards', async ({ page, request }) => {
  const prefix = `Crossing ${Date.now()}`;
  const ids: string[] = [];
  try {
    for (let i = 1; i <= 21; i++) {
      const created = await request.post('/api/characters/create', { data: { name: `${prefix} Stop ${i}`, description: 'Pier' } });
      expect(created.ok()).toBe(true);
      ids.push((await created.json()).id);
    }
    await openRoute(page, '/');
    await expect(page.locator('.lib-open').first()).toBeVisible();
    for (const changed of [21, 0]) {
      await page.getByTitle(/Multi-select characters/).click();
      // Click as soon as possible, including while search is debouncing.
      if (changed) await page.getByPlaceholder('Search characters…').fill(prefix);
      // On the second pass the first conversion's library_changed refresh
      // can disable either toolbar button mid-click. Retry once only if
      // nothing happened. Never retry a partial selection or a write.
      const selectAll = page.getByRole('button', { name: 'Select all', exact: true });
      await selectAll.click();
      if (changed === 0 && await page.getByText('0 selected', { exact: true }).isVisible()) {
        await selectAll.click();
      }
      await expect(page.getByText('21 selected')).toBeVisible();
      const change = page.getByRole('button', { name: 'Change type', exact: true });
      await change.click();
      if (changed === 0 && await page.locator('dialog.bulk-card-type').count() === 0) {
        await change.click();
      }
      const dialog = page.getByRole('dialog', { name: 'Change card type' });
      await expect(dialog.getByText('21 library cards', { exact: true })).toBeVisible();
      await dialog.getByLabel('New card type').selectOption('Bot');
      await dialog.getByRole('button', { name: 'Change to Bot' }).click();
      await expect(dialog).toContainText(`${changed} changed to Bot · ${21 - changed} already Bot · 0 skipped`);
      await dialog.getByRole('button', { name: 'Done' }).click();
      await expect(dialog).toHaveCount(0);
    }
    for (const id of [ids[0], ids[20]]) {
      expect(await (await request.get(`/api/characters/${id}/detail`)).json()).toMatchObject({ cardType: 'bot' });
    }
  } finally {
    if (ids.length) await request.post('/api/characters/bulk-delete', { data: { ids } });
  }
});

test('type sort, scoped filtering and Select all follow the displayed cards after a conversion', async ({ page, request }) => {
  const prefix = `Harbour ${Date.now()}`;
  const ids: string[] = [];
  let folderId = '';
  try {
    for (const [name, cardType] of [['Arch', 'bot'], ['Quay', 'scenario'], ['Dock', 'scenario'], ['Zone', 'character']]) {
      const saved = await request.post('/api/characters/create', { data: { name: `${prefix} ${name}`, description: 'Port', cardType } });
      expect(saved.ok()).toBe(true);
      ids.push((await saved.json()).id);
    }
    const folder = await request.post('/api/folders', { data: { name: prefix } });
    expect(folder.ok()).toBe(true);
    folderId = (await folder.json()).id;
    expect(folderId).toBeTruthy();
    expect((await request.post(`/api/characters/${ids[2]}/move`, { data: { folderId } })).ok()).toBe(true);
    await openRoute(page, '/');
    const filter = page.getByLabel('Filter by card type');
    const sort = page.getByLabel('Sort characters');
    const search = page.getByPlaceholder('Search characters…');
    const names = page.locator('.lib-name').filter({ hasText: prefix });
    await sort.selectOption('cardType');
    await filter.selectOption('scenario');
    await page.getByLabel('Search scope').selectOption('currentFolder');
    await expect(names).toHaveText([`${prefix} Quay`]);
    await page.getByLabel('Search scope').selectOption('folderRecursive');
    await expect(names).toHaveText([`${prefix} Dock`, `${prefix} Quay`]);
    await search.fill(prefix);
    await filter.selectOption('');
    await expect(names).toHaveText(['Zone', 'Dock', 'Quay', 'Arch'].map(n => `${prefix} ${n}`));
    await page.getByTitle(/Multi-select characters/).click();
    await filter.selectOption('scenario');
    await page.getByRole('button', { name: 'Select all', exact: true }).click();
    await expect(page.getByText('2 selected', { exact: true })).toBeVisible();
    await filter.selectOption('character');
    await page.getByRole('button', { name: 'Change type', exact: true }).click();
    const dialog = page.getByRole('dialog', { name: 'Change card type' });
    await expect(dialog).toContainText('Includes 2 hidden');
    await dialog.getByLabel('New card type').selectOption('Character');
    await dialog.getByRole('button', { name: 'Change to Character' }).click();
    await expect(dialog).toContainText('2 changed to Character');
    await dialog.getByRole('button', { name: 'Done' }).click();
    await expect(names).toHaveText(['Dock', 'Quay', 'Zone'].map(n => `${prefix} ${n}`));
    await filter.selectOption('scenario');
    await expect(page.getByText('No cards match this filter.')).toBeVisible();
    await filter.selectOption('bot');
    await expect(names).toHaveText([`${prefix} Arch`]);
    await page.reload();
    await expect(sort).toHaveValue('cardType');
    await expect(filter).toHaveValue('');
  } finally {
    if (folderId) await request.post(`/api/folders/${folderId}/delete`);
    if (ids.length) await request.post('/api/characters/bulk-delete', { data: { ids } });
  }
});

test('a removed card is reported without losing the rest of the selection', async ({ page, request }, info) => {
  if (info.project.name === 'phone-webkit') await page.setViewportSize({ width: 360, height: 640 });
  const prefix = `Tram ${Date.now()}`;
  const ids: string[] = [];
  try {
    for (const role of ['Driver', 'Passenger']) {
      const saved = await request.post('/api/characters/create', { data: { name: `${prefix} ${role}`, description: role } });
      expect(saved.ok()).toBe(true);
      ids.push((await saved.json()).id);
    }
    await openRoute(page, '/');
    await page.getByPlaceholder('Search characters…').fill(prefix);
    await page.getByTitle(/Multi-select characters/).click();
    const selectAll = page.getByRole('button', { name: 'Select all', exact: true });
    const change = page.getByRole('button', { name: 'Change type', exact: true });
    const dialog = page.getByRole('dialog', { name: 'Change card type' });
    await selectAll.click();
    await change.click();
    await expect(dialog).toContainText('2 library cards');
    // A second client deletes an item after the selection was confirmed.
    expect((await request.post(`/api/characters/${ids[1]}/delete`)).ok()).toBe(true);
    const save = async () => {
      await dialog.getByLabel('New card type').selectOption('Scenario');
      await dialog.getByRole('button', { name: 'Change to Scenario' }).click();
    };
    await save();
    await expect(dialog).toContainText('1 changed to Scenario · 0 already Scenario · 1 skipped');
    await expect(dialog).toContainText('could not read or save');
    await dialog.getByRole('button', { name: 'Done' }).click();
    await expect(page.getByText('2 selected', { exact: true })).toBeVisible();
    await page.getByRole('button', { name: 'Select none' }).click();
    await selectAll.click();
    await change.click();
    await expect(dialog).toContainText('1 library card');
    await save();
    await expect(dialog).toContainText('0 changed to Scenario · 1 already Scenario · 0 skipped');
    await dialog.getByRole('button', { name: 'Done' }).click();
    await expect(change).toHaveCount(0);
  } finally {
    if (ids.length) await request.post('/api/characters/bulk-delete', { data: { ids } });
  }
});
