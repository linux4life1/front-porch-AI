// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { expect, openRoute, test as base } from './support/fixtures';
import { sendLine } from './support/composer';

const test = base.extend<{ botName: string }>({
  botName: async ({ request }, use, info) => {
    const name = `Rehearsal Coach ${info.project.name} ${Date.now()}`;
    await use(name);

    // The browser suite shares a library across specs, even after a failure.
    const groups = await (await request.get('/api/groups')).json() as { groups: { id: string; name: string }[] };
    const group = groups.groups.find((candidate) => candidate.name === `${name} Group`);
    if (group) expect((await request.post(`/api/groups/${group.id}/delete`)).ok()).toBe(true);
    const cards = await (await request.get('/api/characters')).json() as { id: string; name: string }[];
    const bot = cards.find((card) => card.name === name);
    if (bot) expect((await request.post(`/api/characters/${bot.id}/delete`)).ok()).toBe(true);
  },
});

// The service worker can let WebKit's save bypass Playwright's 503 route.
test.use({ serviceWorkers: 'block' });

test('author and edit a Bot, then reopen its direct-prose chat', async ({ page, allowHttp, botName }, info) => {
  const opening = `Try a short introduction with ${botName}. You can start with "My name is…".`;
  const next = page.getByRole('button', { name: 'Next →' });

  await openRoute(page, '/create');
  await page.getByLabel('Name').first().fill(botName);
  await page.getByLabel('Card type').selectOption('bot');
  await next.click();
  await page.getByLabel('Role', { exact: true }).fill('A practical study coach.');
  await page.getByLabel('Scope', { exact: true }).fill('Practice job interview introductions.');
  await page.getByLabel('Behavior instructions', { exact: true }).fill('Offer one step at a time.');
  await next.click();
  for (let step = 0; step < 3; step++) await next.click();
  await expect(page.locator('.review')).toContainText('Bot');
  const reviewRules = page.locator('.review').getByRole('textbox', { name: 'Behavior instructions', exact: true });
  await reviewRules.fill('Offer one written step at a time.');
  await expect(reviewRules).toBeFocused();
  const review = page.locator('.review');
  const addGreeting = review.getByRole('button', { name: '+ Add', exact: true });
  const alternate = review.getByLabel('Alternate greeting 1');
  await addGreeting.press('Enter');
  await alternate.fill('A draft greeting to remove.');
  await review.getByTitle('Remove', { exact: true }).press('Enter');
  await expect(alternate).toHaveCount(0);
  await expect(review.getByText('Opening preview', { exact: true })).toHaveCount(0);
  await addGreeting.press('Enter');
  await alternate.fill('Try a short introduction with {{char}}. You can start with "My name is…".');
  const previewPath = '/api/characters/opening-preview';
  allowHttp((url, status) => status === 503 && new URL(url).pathname === previewPath);
  await page.route(`**${previewPath}`, (route) => route.fulfill({ status: 503 }), { times: 1 });
  await page.getByText('Opening preview', { exact: true }).click();
  await expect(page.getByRole('alert')).toContainText('Could not load the opening preview.');
  await page.getByRole('button', { name: 'Retry preview' }).press('Enter');
  await expect(page.locator('.review .bubble')).toContainText(opening);
  await expect(reviewRules).toHaveValue('Offer one written step at a time.');
  if (process.env.FPAI_BOT_CAPTURE_DIR) {
    await page.screenshot({ path: `${process.env.FPAI_BOT_CAPTURE_DIR}/${info.project.name}-bot-review.png` });
  }
  await page.getByRole('button', { name: 'Create character', exact: true }).focus();
  await page.keyboard.press('Enter');
  await page.waitForURL(/#\/chat$/);
  await expect(page.locator('.chat-messages')).toContainText(opening);

  const readChat = async () => (await page.request.get('/api/chat/state')).json() as Promise<{
    character: { id: string };
    messages: { text: string; isUser: boolean; botProse?: boolean }[];
  }>;
  const state = await readChat();
  expect(state.messages[0]).toMatchObject({ text: opening, botProse: true });
  if (process.env.FPAI_REPLY) {
    await sendLine(page, 'I’m on a quiet train. What can I do in silence?');
    await expect.poll(async () => (await readChat()).messages.at(-1)).toMatchObject({
      text: process.env.FPAI_REPLY,
      isUser: false,
      botProse: true,
    });
  }

  await openRoute(page, `/edit/${state.character.id}`);
  await expect(page.getByLabel('Card type')).toHaveValue('bot');
  await expect(page.getByLabel('Behavior instructions')).toHaveValue('Offer one written step at a time.');
  if (process.env.FPAI_BOT_CAPTURE_DIR) {
    const behavior = page.getByLabel('Behavior instructions');
    await behavior.scrollIntoViewIfNeeded();
    await page.screenshot({ path: `${process.env.FPAI_BOT_CAPTURE_DIR}/${info.project.name}-bot-edit.png` });
  }
  const scope = page.getByLabel('Scope', { exact: true });
  await scope.fill('Practice silent rehearsal on a train.');
  const save = page.getByRole('button', { name: 'Save', exact: true });
  const savePath = `/api/characters/${state.character.id}`;
  allowHttp((url, status) => status === 503 && new URL(url).pathname === savePath);
  await page.route(`**${savePath}`, (route) => route.fulfill({
    status: 503,
    json: { error: 'Temporary save failure.' },
  }), { times: 1 });
  await save.focus();
  await page.keyboard.press('Enter');
  await expect(page.getByRole('alert')).toContainText('Temporary save failure.');
  await expect(scope).toHaveValue('Practice silent rehearsal on a train.');
  let releaseSave!: () => void;
  const saveGate = new Promise<void>((resolve) => { releaseSave = resolve; });
  await page.route(`**${savePath}`, async (route) => {
    await saveGate;
    await route.continue();
  }, { times: 1 });
  try {
    await save.focus();
    await page.keyboard.press('Enter');
    await expect(page.getByRole('button', { name: 'Saving…', exact: true })).toBeDisabled();
  } finally {
    releaseSave();
  }
  await expect(page).not.toHaveURL(/#\/edit\//);
  await openRoute(page, `/edit/${state.character.id}`);
  await expect(page.getByLabel('Scope', { exact: true })).toHaveValue('Practice silent rehearsal on a train.');
  await openRoute(page, '/chat');
  await expect(page.locator('.chat-messages')).toContainText(opening);
  expect((await readChat()).messages[0].botProse).toBe(true);

  const cards = await (await page.request.get('/api/characters')).json() as { id: string; name: string }[];
  const companion = cards.find((card) => card.name === 'Porch Tester')!;
  const groupName = `${botName} Group`;
  expect((await page.request.post('/api/groups', {
    data: { name: groupName, memberIds: [state.character.id, companion.id] },
  })).ok()).toBe(true);
  const groupList = await (await page.request.get('/api/groups')).json() as {
    groups: { id: string; name: string; members: { id: string; name: string }[] }[];
  };
  const group = groupList.groups.find((candidate) => candidate.name === groupName)!;
  const privateBot = group.members.find((member) => member.name === botName)!;
  expect(privateBot.id).not.toBe(state.character.id);
  await openRoute(page, `/groups/${group.id}/edit`);
  await page.getByRole('button', { name: `Edit ${botName}'s card` }).click();
  const privateRules = page.getByRole('textbox', { name: 'Behavior instructions', exact: true });
  await expect(privateRules).toHaveValue('Offer one written step at a time.');
  await privateRules.fill('Use examples for this group only.');
  await page.getByRole('button', { name: 'Save', exact: true }).press('Enter');
  await expect(page).toHaveURL(new RegExp(`#/groups/${group.id}/edit$`));
  const member = await (await page.request.get(`/api/groups/${group.id}/members/${privateBot.id}/detail`)).json();
  const original = await (await page.request.get(`/api/characters/${state.character.id}/detail`)).json();
  expect(member).toMatchObject({ cardType: 'bot', behaviorInstructions: 'Use examples for this group only.' });
  expect(original).toMatchObject({ cardType: 'bot', behaviorInstructions: 'Offer one written step at a time.' });
});

test('convert an existing Character and recover each type’s instructions', async ({ page, request, botName }) => {
  const created = await request.post('/api/characters/create', {
    data: { name: botName, description: 'Guide', scenario: 'Night market', firstMessage: 'Welcome!' },
  });
  expect(created.ok()).toBe(true);
  const { id } = await created.json();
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
  await page.getByRole('checkbox', { name: /Keep Scenario rules/ }).uncheck();
  await save();
  await edit('bot');
  await type.selectOption('scenario');
  await expect(rules).toHaveValue('');
  await type.selectOption('bot');
  await expect(instructions).toHaveValue('Offer one tip.');
});

test('saving a group member as Character keeps its private Bot instructions separate', async ({ page, request, botName }) => {
  const created = await request.post('/api/characters/create', {
    data: { name: botName, cardType: 'bot', behaviorInstructions: 'Library only.' },
  });
  expect(created.ok()).toBe(true);
  const { id } = await created.json();
  const cards = await (await request.get('/api/characters')).json() as { id: string; name: string }[];
  const companion = cards.find((card) => card.name === 'Porch Tester')!;
  const name = `${botName} Group`;
  expect((await request.post('/api/groups', { data: { name, memberIds: [id, companion.id] } })).ok()).toBe(true);
  const { groups } = await (await request.get('/api/groups')).json() as {
    groups: { id: string; name: string; members: { id: string; name: string }[] }[];
  };
  const group = groups.find((g) => g.name === name)!;
  const member = group.members.find((m) => m.name === botName)!;
  const route = `/groups/${group.id}/members/${member.id}/edit`;
  await openRoute(page, route);
  const behavior = page.getByRole('textbox', { name: 'Behavior instructions', exact: true });
  await behavior.fill('Group only.');
  await page.getByLabel('Card type').selectOption('character');
  await page.getByRole('button', { name: 'Save', exact: true }).click();
  await expect(page).toHaveURL(new RegExp(`#/groups/${group.id}/edit$`));
  await openRoute(page, route);
  await expect(page.getByLabel('Card type')).toHaveValue('character');
  await page.getByLabel('Card type').selectOption('bot');
  await expect(behavior).toHaveValue('Group only.');
  const library = await (await request.get(`/api/characters/${id}/detail`)).json();
  expect(library).toMatchObject({ cardType: 'bot', behaviorInstructions: 'Library only.' });
});
