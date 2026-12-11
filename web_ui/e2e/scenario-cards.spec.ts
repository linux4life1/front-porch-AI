// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { expect, openRoute, test as base } from './support/fixtures';
import { sendLine } from './support/composer';

interface NamedCard {
  id: string;
  name: string;
}

const test = base.extend<{ scenario: { name: string; groupName: string } }>({
  scenario: async ({ request }, use, info) => {
    const suffix = `${info.project.name} ${Date.now()}`;
    const name = `Night Depot ${suffix}`;
    const groupName = `Last Train ${suffix}`;
    await use({ name, groupName });

    // Later specs share the same library. Remove this journey's records
    // even if it failed after creating a card or group.
    const { groups } = await (await request.get('/api/groups')).json() as { groups: NamedCard[] };
    const group = groups.find((entry) => entry.name === groupName);
    if (group) expect((await request.post(`/api/groups/${group.id}/delete`)).ok()).toBe(true);
    const cards = await (await request.get('/api/characters')).json() as NamedCard[];
    const card = cards.find((entry) => entry.name === name);
    if (card) expect((await request.post(`/api/characters/${card.id}/delete`)).ok()).toBe(true);
  },
});

// The service worker can let WebKit's save bypass Playwright's 503 route.
test.use({ serviceWorkers: 'block' });

interface Reply {
  sender: string;
  text: string;
  isUser: boolean;
  scenarioProse?: boolean;
}

test('author a Scenario, recover a private edit, then give the facilitator a turn', async ({ page, allowHttp, scenario }) => {
  const { name, groupName } = scenario;
  const opening = 'Station lights blink above the platform. “Last train,” calls the keeper.';
  const rules = 'Leave the player’s next move open.';
  const npcInteraction = 'The attendant smiles at you. The bell rings twice.';
  const next = page.getByRole('button', { name: 'Next →' });
  const tokenStyles: boolean[] = [];
  let finishedReplies = 0;
  page.on('websocket', (socket) => {
    socket.on('framereceived', ({ payload }) => {
      const frame = JSON.parse(payload.toString());
      if (frame.event === 'token') tokenStyles.push(frame.scenarioProse === true);
      if (frame.event === 'done') finishedReplies++;
    });
  });
  const readChat = async () => (await page.request.get('/api/chat/state')).json() as Promise<{
    character: { id: string };
    messages: Reply[];
    isGenerating: boolean;
    isSettlingTurn: boolean;
    cast: { id: string; name: string; queued: boolean }[];
  }>;

  const continueAndSettle = async () => {
    const before = finishedReplies;
    await page.locator('.chat-messages .msg-row').last()
      .locator('button[title="Continue"]').click();
    await expect.poll(() => finishedReplies).toBeGreaterThan(before);
    await expect.poll(readChat).toMatchObject({ isGenerating: false, isSettlingTurn: false });
    await expect(page.getByRole('button', { name: 'Stop', exact: true })).toBeHidden();
  };

  await openRoute(page, '/create');
  await page.getByLabel('Name').first().fill(name);
  const cardType = page.getByLabel('Card type');
  await cardType.focus();
  await expect(cardType).toBeFocused();
  await cardType.press('ArrowDown');
  await cardType.press('Enter');
  await expect(cardType).toHaveValue('scenario');
  await next.click();
  await page.getByLabel('Setting', { exact: true }).fill('A station at the end of the line.');
  const facilitationRules = page.getByLabel('Facilitation rules', { exact: true });
  await expect(facilitationRules).toHaveValue(
    /Leave the player’s actions and dialogue to them/,
  );
  for (let step = 0; step < 4 && !await facilitationRules.evaluate((field) => field === document.activeElement); step++) {
    await page.keyboard.press('Tab');
  }
  await expect(facilitationRules).toBeFocused();
  await page.getByRole('button', { name: 'Expand Facilitation rules' }).click();
  const expandedRules = page.locator('.macro-modal');
  await expandedRules.getByRole('textbox').fill(rules);
  await expandedRules.getByRole('button', { name: 'Done' }).click();
  await expect(page.getByLabel('Facilitation rules', { exact: true })).toHaveValue(rules);
  await next.click();
  await page.getByLabel('Opening message', { exact: true }).fill(opening);
  const example = 'The dispatcher waves from the far platform.';
  await page.getByLabel('Reply examples', { exact: true }).fill(example);
  for (let step = 0; step < 3; step++) await next.click();
  const review = page.locator('.review');
  await expect(review.getByLabel('Facilitation rules')).toHaveValue(rules);
  await expect(review.getByLabel('Reply examples')).toHaveValue(example);
  await review.getByLabel('Reply examples').fill('');
  await expect(review.getByLabel('Reply examples')).toBeFocused();
  await review.getByLabel('Reply examples').fill(example);
  const reviewRules = review.getByLabel('Facilitation rules');
  await reviewRules.press('ControlOrMeta+a');
  await reviewRules.press('Backspace');
  await expect(reviewRules).toHaveValue('');
  await page.getByRole('button', { name: 'Create character', exact: true }).press('Enter');
  await page.waitForURL(/#\/chat$/);
  await expect(page.locator('.chat-messages')).toContainText(opening);
  const solo = await readChat();
  expect(solo.messages[0]).toMatchObject({ text: opening, scenarioProse: true });
  await continueAndSettle();
  expect((await readChat()).messages).toHaveLength(solo.messages.length);
  expect((await readChat()).messages.at(-1)?.text).toBe(`${opening} ${npcInteraction}`);
  await openRoute(page, `/edit/${solo.character.id}`);
  await expect(page.getByRole('textbox', { name: 'Facilitation rules', exact: true })).toHaveValue('');

  const characters = (await (await page.request.get('/api/characters')).json()) as NamedCard[];
  const companion = characters.find((card) => card.name === 'Porch Tester')!;
  expect((await page.request.post('/api/groups', {
    data: { name: groupName, memberIds: [solo.character.id, companion.id] },
  })).ok()).toBe(true);
  const groups = (await (await page.request.get('/api/groups')).json()) as {
    groups: (NamedCard & { members: NamedCard[] })[];
  };
  const group = groups.groups.find((entry) => entry.name === groupName)!;
  const facilitator = group.members.find((member) => member.name === name)!;
  const ordinary = group.members.find((member) => member.name === companion.name)!;
  expect(facilitator.id).not.toBe(solo.character.id);

  await openRoute(page, `/groups/${group.id}/edit`);
  await page.getByRole('button', { name: `Edit ${name}'s card` }).click();
  const field = page.getByRole('textbox', { name: 'Facilitation rules', exact: true });
  await expect(field).toHaveValue('');
  const groupRules = 'Ask where the player wants to wait.';
  await field.fill(groupRules);
  const save = page.getByRole('button', { name: 'Save', exact: true });
  const memberPath = `/api/groups/${group.id}/members/${facilitator.id}`;
  allowHttp((url, status) => status === 503 && new URL(url).pathname === memberPath);
  await page.route(`**${memberPath}`, (route) => route.fulfill({
    status: 503,
    json: { error: 'Temporary save failure.' },
  }), { times: 1 });
  await save.press('Enter');
  await expect(page.getByRole('alert')).toContainText('Temporary save failure.');
  await expect(field).toHaveValue(groupRules);
  await save.press('Enter');
  await expect(page).toHaveURL(new RegExp(`#/groups/${group.id}/edit$`));
  const saved = await (await page.request.get(`${memberPath}/detail`)).json();
  expect(saved).toMatchObject({ cardType: 'scenario', facilitationRules: groupRules });
  const library = await (await page.request.get(`/api/characters/${solo.character.id}/detail`)).json();
  expect(library).toMatchObject({ facilitationRules: '' });

  expect((await page.request.post('/api/chat/select-group', { data: { groupId: group.id } })).ok()).toBe(true);
  await openRoute(page, '/chat');
  const sidebar = page.locator('.chat-sidebar').filter({ has: page.locator('.cast-bar') }).last();
  const sidebarToggle = page.getByRole('button', { name: 'Toggle sidebar' });
  const openSidebar = async () => {
    await expect(page.locator('.chat-title')).toHaveText(groupName);
    const drawer = page.locator('.chat-sidebar-host');
    if (!await sidebar.isVisible() || (await drawer.count() > 0 && await drawer.getAttribute('aria-hidden') === 'true')) {
      await sidebarToggle.click();
    }
    await expect(sidebar).toBeVisible();
  };
  const expectFacilitatorHeld = async () => expect.poll(
    async () => (await readChat()).cast.find((member) => member.name === name)?.queued,
  ).toBe(true);
  const queue = sidebar.getByTitle(`Queue ${name} to answer the next turn`);
  await openSidebar();
  await queue.press('Enter');
  await expectFacilitatorHeld();
  const closeDrawer = page.locator('.chat-sidebar-drawer').getByRole('button', { name: 'Close', exact: true });
  if (await closeDrawer.isVisible()) await closeDrawer.click();
  await sendLine(page, 'I wait by the timetable and listen.');
  await expect.poll(async () => (await readChat()).messages.at(-1)).toMatchObject({
    sender: name, isUser: false, scenarioProse: true,
  });
  await expect.poll(() => tokenStyles).toContain(true);
  const beforeContinue = (await readChat()).messages;
  const prefix = beforeContinue.at(-1)!.text;
  await continueAndSettle();
  await expect.poll(async () => (await readChat()).messages.at(-1)?.text.length)
    .toBeGreaterThan(prefix.length);
  const continued = (await readChat()).messages;
  expect(continued).toHaveLength(beforeContinue.length);
  expect(continued.at(-1)).toMatchObject({ sender: name, scenarioProse: true });
  expect(continued.at(-1)!.text.startsWith(prefix)).toBe(true);

  const closedPlatform = 'The chalkboard reads “All platforms closed.”';
  expect((await page.request.post('/api/chat/edit', {
    data: { index: continued.length - 1, text: closedPlatform },
  })).ok()).toBe(true);
  await page.reload();
  await expect(page.locator('.chat-messages').getByText(closedPlatform)).toBeVisible();
  if (await closeDrawer.isVisible()) await closeDrawer.click();
  await expect(closeDrawer).toBeHidden();
  await continueAndSettle();
  expect((await readChat()).messages.at(-1)?.text).toBe(`${closedPlatform} ${npcInteraction}`);

  await openSidebar();
  await queue.click();
  await expectFacilitatorHeld();
  tokenStyles.length = 0;
  await sidebar.getByRole('button', { name: 'Step out to direct' }).click();
  await expect(sidebar.getByText('Scenario facilitators take turns in Player mode.')).toBeVisible();
  await expect(queue).toHaveCount(0);
  const cues = sidebar.locator('.director-tools').getByRole('button');
  await expect(cues.filter({ hasText: name })).toHaveCount(0);
  await expect(cues.filter({ hasText: companion.name })).toBeVisible();
  await expect.poll(async () => (await readChat()).messages.at(-1)).toMatchObject({
    sender: companion.name, isUser: false,
  });
  await expect.poll(() => tokenStyles).toContain(false);
  expect(tokenStyles).not.toContain(true);

  expect((await page.request.post(`/api/groups/${group.id}/members/${ordinary.id}`, {
    data: { name },
  })).ok()).toBe(true);
  await page.reload();
  await openSidebar();
  const sameNameCue = cues.filter({ hasText: name });
  await expect(sameNameCue).toHaveCount(1);
  await sameNameCue.click();
  await expect.poll(async () => (await readChat()).cast
    .filter((member) => member.queued).map((member) => member.id)).toEqual([ordinary.id]);
  const rejected = await page.request.post('/api/chat/cast/queue', {
    data: { id: facilitator.id, queue: true },
  });
  expect(rejected.status()).toBe(409);
  expect((await readChat()).cast.filter((member) => member.queued).map((member) => member.id))
    .toEqual([ordinary.id]);
});
