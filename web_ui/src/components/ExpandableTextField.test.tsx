// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { act } from 'react';
import { createRoot, type Root } from 'react-dom/client';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { ExpandableTextField } from './ExpandableTextField';
import { MacroField } from './MacroField';

(globalThis as { IS_REACT_ACT_ENVIRONMENT?: boolean }).IS_REACT_ACT_ENVIRONMENT = true;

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
  document.querySelectorAll('.expanded-field-backdrop').forEach((el) => el.remove());
});

function setTextarea(el: HTMLTextAreaElement, value: string) {
  const setter = Object.getOwnPropertyDescriptor(HTMLTextAreaElement.prototype, 'value')!.set!;
  setter.call(el, value);
  el.dispatchEvent(new Event('input', { bubbles: true }));
}

function byLabel(name: string): HTMLElement {
  const match = container.querySelector<HTMLElement>(`[aria-label="${name}"]`);
  if (!match) throw new Error(`No element with aria-label "${name}"`);
  return match;
}

function editorByLabel(name: string): HTMLTextAreaElement {
  const match = document.querySelector<HTMLTextAreaElement>(
    `.expanded-field-page [aria-label="${name}"], .macro-modal [aria-label="${name}"]`,
  );
  if (!match) throw new Error(`No editor with aria-label "${name}"`);
  return match;
}

function button(name: string): HTMLButtonElement {
  const match = Array.from(document.querySelectorAll('button')).find(
    (b) => b.getAttribute('aria-label') === name || b.textContent?.trim() === name,
  );
  if (!match) throw new Error(`No button "${name}"`);
  return match as HTMLButtonElement;
}

test('shows an expander for editable fields and hides it when locked', () => {
  const change = vi.fn();
  act(() =>
    root.render(
      <ExpandableTextField label="Description (place prose)" value="A quiet town." onChange={change} />,
    ),
  );
  expect(button('Expand Description (place prose)').getAttribute('aria-haspopup')).toBe('dialog');

  act(() =>
    root.render(
      <ExpandableTextField label="Description (place prose)" value="A quiet town." onChange={change} disabled />,
    ),
  );
  expect(document.querySelector('[aria-label="Expand Description (place prose)"]')).toBeNull();
});

test('Cancel and Escape discard the draft; Apply commits changed text once, including clearing', () => {
  const change = vi.fn();
  act(() => root.render(<ExpandableTextField label="Description" value="First draft" onChange={change} />));

  act(() => button('Expand Description').click());
  expect(document.querySelector('[role="dialog"]')?.getAttribute('aria-modal')).toBe('true');
  expect(document.querySelector('[role="dialog"] h2')?.textContent).toBe('Description');
  const editor = editorByLabel('Description');
  act(() => setTextarea(editor, 'Thrown away'));
  act(() => button('Cancel').click());
  expect(change).not.toHaveBeenCalled();
  expect(document.querySelector('[role="dialog"]')).toBeNull();
  expect((byLabel('Description') as HTMLTextAreaElement).value).toBe('First draft');

  act(() => button('Expand Description').click());
  act(() => setTextarea(editorByLabel('Description'), 'Escaped draft'));
  act(() => {
    window.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true }));
  });
  expect(document.querySelector('[role="dialog"]')).toBeNull();
  expect(change).not.toHaveBeenCalled();

  act(() => button('Expand Description').click());
  act(() => setTextarea(editorByLabel('Description'), 'First draft\n\nSecond paragraph.'));
  act(() => button('Apply').click());
  expect(change).toHaveBeenCalledTimes(1);
  expect(change).toHaveBeenLastCalledWith('First draft\n\nSecond paragraph.');
  act(() =>
    root.render(
      <ExpandableTextField label="Description" value={'First draft\n\nSecond paragraph.'} onChange={change} />,
    ),
  );
  expect((byLabel('Description') as HTMLTextAreaElement).value).toBe('First draft\n\nSecond paragraph.');

  act(() => button('Expand Description').click());
  act(() => setTextarea(editorByLabel('Description'), 'First draft\n\nSecond paragraph.'));
  act(() => button('Apply').click());
  expect(change).toHaveBeenCalledTimes(1);

  act(() => button('Expand Description').click());
  act(() => setTextarea(editorByLabel('Description'), ''));
  act(() => button('Apply').click());
  expect(change).toHaveBeenLastCalledWith('');
  expect(change).toHaveBeenCalledTimes(2);
});

test('keeps macro highlighting, limits and help inside the full-page editor and restores focus', () => {
  const change = vi.fn();
  act(() =>
    root.render(
      <ExpandableTextField
        label="Description"
        value="Hello {{user}}"
        onChange={change}
        highlighted
        helpText="Write freely."
        maxLength={40}
      />,
    ),
  );
  const trigger = button('Expand Description');
  act(() => trigger.focus());
  act(() => trigger.click());
  const dialog = document.querySelector('[role="dialog"]')!;
  expect(dialog.textContent).toContain('Write freely.');
  const editor = editorByLabel('Description');
  expect(editor.maxLength).toBe(40);
  expect(document.activeElement).toBe(editor);
  expect(dialog.querySelector('.macro-token')?.textContent).toBe('{{user}}');
  expect(button('Cancel')).toBeTruthy();
  expect(button('Apply')).toBeTruthy();

  act(() => button('Cancel').click());
  expect(document.activeElement).toBe(trigger);
});

test('legacy MacroField callers keep Done/live editing and are not given Cancel or Apply', () => {
  const change = vi.fn();
  act(() => root.render(<MacroField label="Legacy field" ariaLabel="Legacy field" value="Old" onChange={change} />));
  act(() => button('Expand to fullscreen').click());
  const editor = document.querySelector<HTMLTextAreaElement>('.macro-modal textarea')!;
  act(() => setTextarea(editor, 'Live edit'));
  expect(change).toHaveBeenLastCalledWith('Live edit');
  expect(Array.from(document.querySelectorAll('button')).some((b) => b.textContent?.trim() === 'Cancel')).toBe(false);
  expect(Array.from(document.querySelectorAll('button')).some((b) => b.textContent?.trim() === 'Apply')).toBe(false);
  act(() => button('Done').click());
  expect(document.querySelector('.macro-modal')).toBeNull();
});
