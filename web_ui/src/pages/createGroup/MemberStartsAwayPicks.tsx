// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later


export function MemberStartsAwayPicks({
  members,
  cardStartsAway,
  picks,
  set,
}: {
  members: { id: string; name: string }[];
  /** Library id → the card's own switch, once it has loaded. */
  cardStartsAway: Record<string, boolean>;
  picks: Record<string, boolean>;
  set: (next: Record<string, boolean>) => void;
}) {
  if (members.length === 0) return null;
  const pick = (id: string, away: boolean) => set({ ...picks, [id]: away });
  const state = (id: string) =>
    id in picks
      ? picks[id]
        ? 'away in every chat here'
        : 'present in every chat here'
      : "their card's own";
  return (
    <div className="cg-field" data-testid="member-starts-away">
      <span className="cg-field-label">Starts away</span>
      {members.map((m) => (
        <label key={m.id} className="tool-toggle" data-testid={`starts-away-row-${m.id}`}>
          <span>
            {m.name}{' '}
            <span className="muted small" data-testid={`starts-away-value-${m.id}`}>
              {state(m.id)}
            </span>
          </span>
          <input
            type="checkbox"
            data-testid={`starts-away-check-${m.id}`}
            checked={m.id in picks ? picks[m.id] : (cardStartsAway[m.id] ?? false)}
            onChange={(e) => pick(m.id, e.target.checked)}
          />
        </label>
      ))}
    </div>
  );
}
