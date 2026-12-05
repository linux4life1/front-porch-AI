// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The web half of the inventory data-loss fix.
//
// CharacterEditPage sends `...rv` wholesale, where `rv` is whatever
// realismFromDetail built out of the server's `realism` block. That makes this
// model the gate: a field it does not carry is a field every save drops.
//
// The Dart bridge omitted `inventory` in BOTH directions, so editing a
// character from a phone wiped whatever starting Pockets & Wardrobe its author
// had written — with no inventory control on the page to hint that the save had
// touched it. The Dart side is fixed and guarded in
// test/services/web/inventory_bridge_test.dart; this is the other end of the
// same round trip.

import { describe, expect, it } from 'vitest';

import {
  REALISM_DEFAULTS,
  PCD_OPTIONS,
  PCD_RATE_RARE,
  PCD_RATE_SOMETIMES,
  RECOVERY_PRESETS,
  chipsToInventory,
  compactGreetingPairs,
  inventoryToChips,
  normalizeSex,
  realismFromDetail,
  recoveryClockOffHint,
  recoveryFromDetail,
  recoveryFromPreset,
  recoveryPresetKey,
  recoveryResolvesLine,
  recoverySoftGateHint,
  recoverySuggestionLine,
  recoveryWithMinutes,
  recoveryWithPcdMood,
  suggestRecoveryPresetKey,
} from './realismTypes';

describe('inventory survives detail -> form -> save body', () => {
  const stored = {
    worn: [{ name: 'flour-dusted apron', state: 'well-worn' }],
    carrying: ['shop keys'],
  };

  it('carries the stored record off the detail block', () => {
    const rv = realismFromDetail({ inventory: stored });

    expect(rv.inventory).toEqual(stored);
  });

  it('keeps item condition, which is half of what Pockets tracks', () => {
    const worn = realismFromDetail({ inventory: stored }).inventory.worn!;

    expect(worn[0]).toEqual({ name: 'flour-dusted apron', state: 'well-worn' });
  });

  it('reaches the save body through the spread the edit page uses', () => {
    const rv = realismFromDetail({ inventory: stored });
    const body = { name: 'Jennifer', description: 'edited', ...rv };

    expect(body).toHaveProperty('inventory');
    expect((body as typeof rv).inventory).toEqual(stored);
  });

  it('carries greetingSeeds off the detail block so a phone save cannot drop them', () => {
    const seeds = [{ characterEmotion: 'furious', shortTermBond: -40 }];
    const rv = realismFromDetail({ greetingSeeds: seeds });
    const body = { name: 'Nemu', ...rv };
    expect(body.greetingSeeds).toEqual(seeds);
  });

  it('defaults greetingSeeds to an empty list, never undefined', () => {
    expect(REALISM_DEFAULTS.greetingSeeds).toEqual([]);
    expect(realismFromDetail(null).greetingSeeds).toEqual([]);
  });

  it('defaults to an empty record, never undefined', () => {
    expect(REALISM_DEFAULTS.inventory).toEqual({});
    expect(realismFromDetail(null).inventory).toEqual({});
    expect(realismFromDetail(undefined).inventory).toEqual({});
  });

  it('a card with no realism block at all does not crash', () => {
    expect(() => realismFromDetail({}).inventory).not.toThrow();
    expect(realismFromDetail({}).inventory).toEqual({});
  });
});


describe('wardrobe chip text mirrors the Dart implementation', () => {
  const roundTrips = [
    'car keys',
    'sundress (rain-soaked)',
    'iron sword (notched, needs sharpening)',
    'pepper spray (small)',
    'a candy bar (half-eaten)',
    'keys ()',
    'a (b) c',
  ];

  it.each(roundTrips)('display round-trips exactly: %s', (text) => {
    expect(inventoryToChips(chipsToInventory([text], [])).worn[0]).toBe(text);
  });

  it('a trailing bracket becomes the condition', () => {
    expect(chipsToInventory(['sundress (rain-soaked)'], []).worn).toEqual([
      { name: 'sundress', state: 'rain-soaked' },
    ]);
  });

  it('no brackets means no condition', () => {
    expect(chipsToInventory(['car keys'], []).worn).toEqual([{ name: 'car keys' }]);
  });

  it('an empty half on either side stays part of the name', () => {
    expect(chipsToInventory(['keys ()'], []).worn).toEqual([{ name: 'keys ()' }]);
  });

  it('does not save a wearing chip named nothing', () => {
    expect(chipsToInventory(['nothing', 'red sundress'], []).worn).toEqual([
      { name: 'red sundress' },
    ]);
    expect(chipsToInventory(['nude'], []).worn).toBeUndefined();
  });

  it('only the last bracket group is considered', () => {
    expect(chipsToInventory(['flask (dented) (empty)'], []).worn).toEqual([
      { name: 'flask (dented)', state: 'empty' },
    ]);
  });

  it('collapses whitespace, as the prompt-hardening on the Dart side does', () => {
    expect(chipsToInventory(['  car   keys \n'], []).worn).toEqual([{ name: 'car keys' }]);
  });

  it('drops blank chips', () => {
    expect(chipsToInventory(['', '   ', 'apron'], []).worn).toHaveLength(1);
  });

  it('caps item text at 60 characters', () => {
    const [item] = chipsToInventory([`${'x'.repeat(200)} (${'y'.repeat(200)})`], []).worn!;
    expect((item as { name: string }).name.length).toBeLessThanOrEqual(60);
    expect((item as { state: string }).state.length).toBeLessThanOrEqual(60);
  });

  it('caps each list at 8 items', () => {
    const many = Array.from({ length: 13 }, (_, i) => `thing ${i}`);
    expect(chipsToInventory(many, []).worn).toHaveLength(8);
  });

  it('an empty wardrobe stays ABSENT from the card', () => {
    expect(chipsToInventory([], [])).toEqual({});
    expect(chipsToInventory(['', '  '], [''])).toEqual({});
    expect(chipsToInventory(['apron'], [])).not.toEqual({});
  });

  it('reads the plain-string shape a hand-written card may use', () => {
    expect(inventoryToChips({ worn: ['sundress'], carrying: ['car keys'] })).toEqual({
      worn: ['sundress'],
      carrying: ['car keys'],
    });
  });

  it('survives a card with nothing, or junk, in the field', () => {
    expect(inventoryToChips(undefined)).toEqual({ worn: [], carrying: [] });
    expect(inventoryToChips({})).toEqual({ worn: [], carrying: [] });
    expect(() => inventoryToChips({ worn: 'apron' as never })).not.toThrow();
  });

  it('a reopened editor saves the identical card', () => {
    const worn = ['sundress (rain-soaked)'];
    const carrying = ['car keys', 'a candy bar (half-eaten)'];

    const first = chipsToInventory(worn, carrying);
    const reopened = inventoryToChips(first);
    expect(chipsToInventory(reopened.worn, reopened.carrying)).toEqual(first);
    expect(reopened.worn).toEqual(worn);
    expect(reopened.carrying).toEqual(carrying);
  });
});

describe('compactGreetingPairs keeps seed on the surviving greet', () => {
  it('drops the blank row and keeps furious on Get out.', () => {
    const paired = compactGreetingPairs(['', 'Get out.'], [null, { characterEmotion: 'furious' }]);
    expect(paired.greetings).toEqual(['Get out.']);
    expect(paired.seeds).toEqual([{ characterEmotion: 'furious' }]);
  });

  it('a blank middle row does not steal furious off Get out.', () => {
    const paired = compactGreetingPairs(
      ['Come in.', '', 'Get out.'],
      [null, { characterEmotion: 'stolen' }, { characterEmotion: 'furious' }],
    );
    expect(paired.greetings).toEqual(['Come in.', 'Get out.']);
    expect(paired.seeds).toEqual([null, { characterEmotion: 'furious' }]);
  });
});

describe('the recovery mirror matches the Dart source of truth', () => {
  it('carries decision 3\'s table in menu order', () => {
    expect(RECOVERY_PRESETS.map((p) => p.key)).toEqual([
      'auto',
      'none',
      'personality',
      'short',
      'typical',
      'long',
      'custom',
    ]);
    const byKey = Object.fromEntries(RECOVERY_PRESETS.map((p) => [p.key, p]));
    expect(byKey['none'].recoveryMode).toBe('soft');
    expect(byKey['none'].recoveryMinutes).toBeNull();
    expect(byKey['personality'].recoveryMode).toBe('hard');
    expect(byKey['personality'].recoveryMinutes).toBeNull();
    expect(byKey['short'].recoveryMinutes).toBe(30);
    expect(byKey['typical'].recoveryMinutes).toBe(90);
    expect(byKey['long'].recoveryMinutes).toBe(180);
  });

  it('round-trips preset key and slider the way the menu shows them', () => {
    for (const key of ['auto', 'none', 'personality', 'short', 'typical', 'long']) {
      expect(recoveryPresetKey(recoveryFromPreset(key))).toBe(key);
    }
    expect(recoveryPresetKey({ recoveryMode: 'hard', recoveryMinutes: 45 })).toBe('custom');
    expect(recoveryWithMinutes({ recoveryMode: 'soft', recoveryMinutes: null }, 50)).toEqual({
      recoveryMode: 'hard',
      recoveryMinutes: 50,
      pcdMood: 'off',
    });
    expect(recoveryWithMinutes({ recoveryMode: 'hard', recoveryMinutes: 90 }, -5).recoveryMinutes).toBe(0);
    expect(recoveryWithMinutes({ recoveryMode: 'hard', recoveryMinutes: 90 }, 500).recoveryMinutes).toBe(180);
    expect(
      recoveryWithMinutes({ recoveryMode: 'hard', recoveryMinutes: 90, pcdMood: 'rare' }, 45).pcdMood,
    ).toBe('rare');
    expect(recoveryFromPreset('short', 'sometimes').pcdMood).toBe('sometimes');
    expect(recoveryFromPreset('auto', 'sometimes').pcdMood).toBe('sometimes');
    expect(recoveryFromPreset('glitch', 'rare').pcdMood).toBe('rare');
  });

  it('mirrors the pcd dial table byte-for-byte', () => {
    expect(PCD_OPTIONS.map((o) => o.key)).toEqual(['off', 'rare', 'sometimes']);
    expect(PCD_OPTIONS.map((o) => o.label)).toEqual([
      'Off',
      'Rare — a grey drift after some climaxes (~15%)',
      'Sometimes — often a grey drift after (~35%)',
    ]);
    expect(PCD_OPTIONS[1].label).toContain(`~${Math.round(PCD_RATE_RARE * 100)}%`);
    expect(PCD_OPTIONS[2].label).toContain(`~${Math.round(PCD_RATE_SOMETIMES * 100)}%`);
  });

  it('reads pcd leniently and keeps the dial off unless asked', () => {
    expect(recoveryFromDetail({ recoveryMode: 'hard', recoveryMinutes: 90 }).pcdMood).toBe('off');
    expect(recoveryFromDetail({ pcdMood: 'rare' }).pcdMood).toBe('rare');
    expect(recoveryFromDetail({ pcdMood: ' SOMETIMES ' }).pcdMood).toBe('sometimes');
    expect(recoveryFromDetail({ pcdMood: 'always' }).pcdMood).toBe('off');
    expect(recoveryWithPcdMood({ recoveryMode: 'hard', recoveryMinutes: 30 }, 'rare').recoveryMinutes).toBe(30);
    expect(recoveryWithPcdMood({ recoveryMode: 'hard', recoveryMinutes: 30 }, 'glitch').pcdMood).toBe('off');
  });

  it('reads sex leniently in the same order as Dart', () => {
    expect(normalizeSex('nonbinary female')).toBe('other');
    expect(normalizeSex('female')).toBe('female');
    expect(normalizeSex('male, she/her')).toBe('female');
    expect(normalizeSex('he/him')).toBe('male');
    expect(normalizeSex('f')).toBe('female');
    expect(normalizeSex('m')).toBe('male');
    expect(normalizeSex('glitch')).toBe('other');
    expect(normalizeSex('  ')).toBe('');
  });

  it('coerces a detail payload like the Dart reader does', () => {
    expect(recoveryFromDetail(null)).toEqual({
      recoveryMode: 'auto',
      recoveryMinutes: null,
      pcdMood: 'off',
    });
    expect(recoveryFromDetail('insatiable')).toEqual({
      recoveryMode: 'auto',
      recoveryMinutes: null,
      pcdMood: 'off',
    });
    expect(recoveryFromDetail({ recoveryMode: 'soft', recoveryMinutes: 30 }).recoveryMinutes).toBeNull();
    expect(recoveryFromDetail({ recoveryMode: 'hard', recoveryMinutes: 900 }).recoveryMinutes).toBe(180);
    expect(recoveryFromDetail({ recoveryMode: 'hard', recoveryMinutes: '90' }).recoveryMinutes).toBe(90);
    expect(recoveryFromDetail({ recoveryMode: 'sometimes', recoveryMinutes: 90 }).recoveryMinutes).toBeNull();
  });

  it('suggests only on a clean signal, and never silently', () => {
    expect(suggestRecoveryPresetKey(['insatiable, always ready'])).toBe('none');
    expect(suggestRecoveryPresetKey(['slow to warm up'])).toBe('long');
    expect(suggestRecoveryPresetKey(['cuddling'], ['low sex drive things'])).toBe('long');
    expect(suggestRecoveryPresetKey(['insatiable', 'but slow to warm'])).toBeNull();
    expect(suggestRecoveryPresetKey(['reading'])).toBeNull();
    expect(recoverySuggestionLine('none')).toContain('"None / multiorgasmic"');
    expect(recoverySuggestionLine('none')).toContain('overrides the personality judge');
    expect(recoverySuggestionLine(null)).toBeNull();
  });

  it('tells the same truth about what the engine does', () => {
    expect(recoveryResolvesLine({ recoveryMode: 'auto', recoveryMinutes: null }, '')).toContain(
      'Auto → hard lock (no structured sex',
    );
    expect(
      recoveryResolvesLine({ recoveryMode: 'hard', recoveryMinutes: 90 }, 'male'),
    ).toContain("90 min fixed (replaces the judge's number)");
    expect(recoveryResolvesLine({ recoveryMode: 'soft', recoveryMinutes: null }, 'female')).toContain(
      'tenderness window halves touch gains',
    );
    expect(recoveryClockOffHint(90)).toContain('90 min ≈ 6 replies');
    expect(recoveryClockOffHint(30)).toContain('2 replies');
    expect(recoveryClockOffHint(null)).toContain('each reply of theirs is 15');
    expect(recoverySoftGateHint()).toContain('no length to set');
    expect(recoverySoftGateHint()).toContain('~15 min tenderness window is fixed');
    expect(recoverySoftGateHint()).not.toContain("judge's length");
  });
});
