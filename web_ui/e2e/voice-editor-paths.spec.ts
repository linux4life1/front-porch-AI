// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import type { Page } from '@playwright/test';
import { expect, test } from './support/fixtures';

test.use({ serviceWorkers: 'block' });
test.skip(!process.env.FPAI_VOICE_TEST_MODELS, 'Uses the isolated pinned Qwen and ZONOS3 packs.');
test.beforeEach(() => test.setTimeout(400_000));

async function stage(page: Page, name: string, target: string, action: string) {
  await page.getByRole('button', { name: 'Create voice', exact: true }).click();
  const dialog = page.getByRole('dialog', { name: 'Create voice' });
  await expect(dialog.getByText('For ' + target, { exact: true })).toBeVisible();
  await expect(dialog.getByText('Applies when you choose ' + action + '.', { exact: true })).toBeVisible();
  await dialog.getByLabel('Voice description').fill('A friendly adult with a warm tone, gentle pauses, calm and precise.');
  await expect(dialog.getByLabel('Change generator')).toHaveValue('qwen');
  await dialog.getByRole('button', { name: 'Generate voice', exact: true }).click();
  const hear = dialog.getByRole('button', { name: 'Hear in dialogue', exact: true });
  await expect(hear).toBeEnabled({ timeout: 280_000 });
  await expect(dialog.getByLabel('Voice name')).toHaveValue(name);
  const use = dialog.getByRole('button', { name: 'Use this voice' });
  await expect(use).toBeDisabled();
  await hear.click();
  await expect(use).toBeEnabled({ timeout: 60_000 });
  await use.click();
  await expect(page.getByText(name + ' · Pending save', { exact: true })).toBeVisible();
  await expect(page.getByText(action + ' adds this voice')).toBeVisible();
}

const cardPath = (id: string) => '/api/characters/' + encodeURIComponent(id);
const readVoice = async (page: Page, path: string): Promise<string> => {
  const result = await page.request.get(path + '/detail');
  expect(result.ok()).toBeTruthy();
  return (await result.json()).ttsVoice;
};

async function removeCard(page: Page, path: string) {
  await page.goto('about:blank');
  expect((await page.request.post(path + '/delete')).ok()).toBeTruthy();
}

// Re-import the actual exported bytes after removing the local recording.
async function reimport(page: Page, data: Buffer, ext: string, voice: string) {
  const imported = await page.request.post('/api/characters/import?filename=visiting.' + ext, { data });
  expect(imported.ok()).toBeTruthy();
  const { id } = await imported.json();
  const path = cardPath(id);
  try {
    expect(await readVoice(page, path)).toBe(voice);
    await page.goto('/#/edit/' + encodeURIComponent(id));
    await expect(page.getByText(/isn’t installed on this computer.*Savannah without the character accent/)).toBeVisible();
    expect(await readVoice(page, path)).toBe(voice);
  } finally {
    await removeCard(page, path);
  }
}

for (const role of ['character', 'scenario']) {
  test(role + ' creation preserves the full name and stages until Create character', async ({ page, trackCreatedVoice }) => {
    const scenario = role === 'scenario';
    const name = scenario ? 'Rain in April (North)' : 'The keeper in green (Evening)';
    await page.goto('/#/create');
    await page.getByLabel('Card type').selectOption(role);
    if (scenario) {
      await page.getByRole('button', { name: 'Create voice', exact: true }).click();
      const dialog = page.getByRole('dialog', { name: 'Create voice' });
      await expect(dialog.getByText('For New character (Scenario facilitator)', { exact: true })).toBeVisible();
      await page.keyboard.press('Escape');
      await expect(dialog).toHaveCount(0);
    }
    await page.getByRole('textbox', { name: /^Name/ }).first().fill(name);
    await stage(page, name, scenario ? name + ' (Scenario facilitator)' : name, 'Create character');
    const matching = async () => (await (await page.request.get('/api/characters')).json() as { name: string }[]).filter((c) => c.name === name);
    expect(await matching()).toHaveLength(0);
    for (let i = 0; i < 5; i++) await page.getByRole('button', { name: 'Next →', exact: true }).click();
    const posted = page.waitForResponse((r) => r.url().endsWith('/api/characters/create') && r.request().method() === 'POST');
    await page.getByRole('button', { name: 'Create character', exact: true }).click();
    const response = await posted;
    expect(response.ok()).toBeTruthy();
    const { id } = await response.json();
    const path = cardPath(id);
    const files = new Map<string, Buffer>();
    let voice: string;
    try {
      voice = await readVoice(page, path);
      expect(voice).toMatch(/^zonos-ref-/);
      trackCreatedVoice(voice);
      const card = await (await page.request.get(path + '/detail')).json();
      expect(card.name).toBe(name);
      if (scenario) expect(card.cardType).toBe('scenario');
      await expect.poll(async () => (await matching()).length).toBe(1);
      await expect(page).toHaveURL(/#\/chat$/);
      await page.goto('/#/edit/' + encodeURIComponent(id));
      await expect(page.getByLabel('Text-to-speech voice')).toHaveValue(voice);
      if (!scenario) {
        for (const ext of ['json', 'png']) {
          const exported = await page.request.get(path + '/export.' + ext);
          expect(exported.ok()).toBeTruthy();
          files.set(ext, await exported.body());
        }
      }
    } finally {
      await removeCard(page, path);
    }
    if (files.size) {
      const removed = await page.request.post('/api/voice/creator/library', { data: { action: 'delete', id: voice } });
      expect(removed.ok()).toBeTruthy();
      for (const [ext, data] of files) await reimport(page, data, ext, voice);
    }
  });
}

test('AI Review waits for Save & Finish before assigning the take', async ({ page, createVoiceCharacter, trackCreatedVoice }) => {
  const name = 'Guardian in Blue (Main)';
  const id = await createVoiceCharacter({ name, description: 'A lighthouse keeper.', ttsVoice: 'savannah' });
  const read = () => readVoice(page, cardPath(id));
  await page.goto('/#/create-ai?greetings=' + encodeURIComponent(id));
  await page.getByRole('button', { name: 'Next: Realism' }).click();
  await page.getByRole('button', { name: 'Next: Review' }).click();
  await stage(page, name, name, 'Save & Finish');
  expect(await read()).toBe('savannah');
  await page.getByRole('button', { name: 'Save & Finish' }).click();
  await expect.poll(read).toMatch(/^zonos-ref-/);
  trackCreatedVoice(await read());
});

test('a private voice stays on the member and leaves the original unchanged', async ({ page, createVoiceCharacter, trackCreatedVoice }) => {
  const name = 'Sage in Amber';
  const id = await createVoiceCharacter({ name, description: 'An archivist.', ttsVoice: 'savannah' });
  const partner = await createVoiceCharacter({ name: 'Second keeper', description: 'An illustrator.' });
  const groupName = 'Evening watch';
  const result = await page.request.post('/api/groups', { data: { name: groupName, memberIds: [id, partner] } });
  expect(result.ok()).toBeTruthy();
  const { id: groupId } = await result.json();
  const path = '/api/groups/' + encodeURIComponent(groupId);
  try {
    const { groups } = await (await page.request.get('/api/groups')).json();
    const group = groups.find((g: { id: string }) => g.id === groupId);
    const member = group.members.find((m: { name: string }) => m.name === name);
    const read = () => readVoice(page, path + '/members/' + encodeURIComponent(member.id));
    const before = await read();
    await page.goto('/#/groups/' + groupId + '/edit');
    await page.getByRole('button', { name: /Edit Sage in Amber.s card/ }).click();
    await stage(page, name, name + ' in ' + groupName, 'Save');
    expect(await read()).toBe(before);
    await page.getByRole('button', { name: 'Save', exact: true }).click();
    await expect.poll(read).toMatch(/^zonos-ref-/);
    trackCreatedVoice(await read());
    expect(await readVoice(page, cardPath(id))).toBe('savannah');
  } finally {
    await page.goto('about:blank');
    expect((await page.request.post(path + '/delete')).ok()).toBeTruthy();
  }
});
