// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

const accents = { irish: 'Irish', australian: 'Australian' } as const;
type AccentId = keyof typeof accents;
export interface ZonosAccent {
  id: AccentId;
  strength: number;
}

export function ZonosAccentFields({ value, onChange }: {
  value: ZonosAccent | null;
  onChange: (value: ZonosAccent | null) => void;
}) {
  return (
    <>
      <label>
        ZONOS3 accent
        <select className="voice-select" value={value?.id ?? ''} onChange={(event) => {
          const id = event.target.value as AccentId | '';
          onChange(id ? { id, strength: value?.strength ?? 2 } : null);
        }}>
          <option value="">Off · use the voice’s own accent</option>
          {Object.entries(accents).map(([id, name]) => <option key={id} value={id}>{name}</option>)}
        </select>
      </label>
      {value && <>
        <label>
          Accent strength
          <select className="voice-select" value={value.strength} onChange={(event) => onChange({ ...value, strength: Number(event.target.value) })}>
            {[1.5, 2, 2.5, 3].map((strength) => <option key={strength} value={strength}>{strength.toFixed(1)}×</option>)}
          </select>
        </label>
        <p className="muted small">Higher strengths can change the voice quality. Start at 2.0×.</p>
      </>}
    </>
  );
}
