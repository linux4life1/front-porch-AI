// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import type { VisibleFeeling } from './chatTypes';
import type { ExpandSignal } from './porchLife/FeatureGroup';
import { FeatureRow } from './porchLife/FeatureRow';

export function InnerLifeSettings({ enabled, reveal, onEnable, onReveal, signal }: {
  enabled: boolean;
  reveal: boolean;
  onEnable: (v: boolean) => void;
  onReveal: (v: boolean) => void;
  signal?: ExpandSignal;
}) {
  return (
    <>
      <FeatureRow icon="🎭" label="Inner Life" need="alone"
        subtitle="Carry a second feeling beneath the main mood."
        blurb="With Realism on, a strong feeling can linger as the mood changes. The reply model may receive a subtle cue. No extra AI request is needed."
        expandDetailsSignal={signal} value={enabled} onChange={onEnable} />
      <FeatureRow icon="👁" label="Show inner feelings" need="needs"
        dependsOn="Inner Life" satisfied={enabled}
        subtitle="Reveal unspoken feelings in Character State."
        blurb="This only changes what you see. Private means the character tends to keep it unspoken. Feelings are saved with the chat."
        expandDetailsSignal={signal} value={reveal} onChange={onReveal} />
    </>
  );
}

function FeelingRow({ feeling }: { feeling: VisibleFeeling }) {
  return (
    <div className="inner-life-feeling">
      <div className="inner-life-name">
        <strong>{feeling.name}</strong>
        <span>
          <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" aria-hidden>
            <rect x="5" y="10" width="14" height="11" rx="2" />
            <path d={feeling.open ? 'M8 10V7a4 4 0 0 1 8 0' : 'M8 10V7a4 4 0 0 1 8 0v3'} />
            <path d="M12 14v3" />
          </svg>
          {feeling.open ? 'Open' : 'Private'}
        </span>
      </div>
      <Strength level={feeling.level} strength={feeling.strength} />
      <p>{feeling.explanation}</p>
    </div>
  );
}

function Strength({ level, strength }: { level: number; strength: string }) {
  return (
      <div className="inner-life-strength">
        <span className="inner-life-meter" aria-hidden>
          {[1, 2, 3].map(n => <span key={n} className={n <= level ? 'filled' : undefined} />)}
        </span>
        {strength}
      </div>
  );
}

export function MoodBar({ label, level = 0 }: { label: string; level?: number }) {
  const mood = label.trim().replace(/_/g, ' ');
  if (!mood) return null;
  return (
    <div className="primary-mood">
      <strong>
        <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" aria-hidden>
          <circle cx="12" cy="12" r="10" />
          <path d="M8 14q4 6 8 0M9 8v2m6-2v2" />
        </svg>
        Mood: {mood[0].toUpperCase() + mood.slice(1)}
      </strong>
      <Strength level={level} strength={['—', 'Mild', 'Moderate', 'Strong'][level]} />
    </div>
  );
}

export function InnerLifeRow({ lines, feelings, enabled, onChange, busy }: {
  lines?: string[];
  feelings?: VisibleFeeling[];
  enabled?: boolean;
  onChange?: (value: boolean) => void;
  busy?: boolean;
}) {
  const title = (
    <>
        <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinejoin="round" aria-hidden>
          <path d="M9 21v-4H6v-4H3l3-5a7 7 0 1 1 12 6v7z" />
          <circle cx="13" cy="9" r="2.5" />
        </svg>
        Inner Life
    </>
  );
  return (
    <div className="inner-life-section">
      {lines && enabled !== false ? (
        <details className="inner-life">
          <summary>
            <span className="card-chev inner-life-chevron" aria-hidden>❯</span>
            {title}
          </summary>
          {feelings?.length
            ? feelings.map(feeling => <FeelingRow key={feeling.name} feeling={feeling} />)
            : (lines.length ? lines : ['No other feelings right now.']).map(line => (
                <p className="inner-life-fallback" key={line}>{line}</p>
              ))}
        </details>
      ) : <div className="inner-life-title">{title}</div>}
      {enabled !== undefined && (
        <input type="checkbox" className="state-switch" aria-label="Inner Life for this character"
          checked={enabled} disabled={busy} onChange={e => onChange?.(e.target.checked)} />
      )}
    </div>
  );
}
