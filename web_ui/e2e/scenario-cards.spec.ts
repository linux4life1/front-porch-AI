// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { expect, openRoute, test } from './support/fixtures';
import { sendLine } from './support/composer';

interface Reply {
  sender: string;
  text: string;
  isUser: boolean;
  scenarioProse?: boolean;
}

test('author a Scenario, recover a private edit, then give the facilitator a turn', async ({ page, allowHttp }, info) => {
  const suffix = `${info.project.name} ${Date.now()}`;
  const name = `Night Depot ${suffix}`;
  const opening = 'Station lights blink above the platform. “Last train,” calls the keeper.';
  const rules = 'Leave the player’s next move open.';
  const next = page.getByRole('button', { name: 'Next →' });
  const readChat = async () => (await page.request.get('/api/chat/state')).json() as Promise<{
    character: { id: string };
    messages: Reply[];
  }>;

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
  await page.getByLabel('Facilitation rules', { exact: true }).fill(rules);
  await next.click();
  await page.getByLabel('Opening message', { exact: true }).fill(opening);
  for (let step = 0; step < 3; step++) await next.click();
  await expect(page.locator('.review')).toContainText(rules);
  await page.getByRole('button', { name: 'Create character', exact: true }).press('Enter');
  await page.waitForURL(/#\/chat$/);
  await expect(page.locator('.chat-messages')).toContainText(opening);
  const solo = await readChat();
  expect(solo.messages[0]).toMatchObject({ text: opening, scenarioProse: true });

  const characters = (await (await page.request.get('/api/characters')).json()) as { id: string; name: string }[];
  const companion = characters.find((card) => card.name === 'Porch Tester')!;
  const groupName = `Last Train ${suffix}`;
  expect((await page.request.post('/api/groups', {
    data: { name: groupName, memberIds: [solo.character.id, companion.id] },
  })).ok()).toBe(true);
  const groups = (await (await page.request.get('/api/groups')).json()) as {
    groups: { id: string; name: string; members: { id: string; name: string }[] }[];
  };
  const group = groups.groups.find((entry) => entry.name === groupName)!;
  const facilitator = group.members.find((member) => member.name === name)!;
  expect(facilitator.id).not.toBe(solo.character.id);

  await openRoute(page, `/groups/${group.id}/edit`);
  await page.getByRole('button', { name: `Edit ${name}'s card` }).click();
  const field = page.getByRole('textbox', { name: 'Facilitation rules', exact: true });
  await expect(field).toHaveValue(rules);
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
  await expect(page).not.toHaveURL(/\/members\//);
  const saved = await (await page.request.get(`${memberPath}/detail`)).json();
  expect(saved).toMatchObject({ cardType: 'scenario', facilitationRules: groupRules });
  const library = await (await page.request.get(`/api/characters/${solo.character.id}/detail`)).json();
  expect(library).toMatchObject({ facilitationRules: rules });

  expect((await page.request.post('/api/chat/select-group', { data: { groupId: group.id } })).ok()).toBe(true);
  await openRoute(page, '/chat');
  await sendLine(page, `@${name} I wait by the timetable and listen.`);
  await expect.poll(async () => (await readChat()).messages.at(-1)).toMatchObject({
    sender: name, isUser: false, scenarioProse: true,
  });
});
