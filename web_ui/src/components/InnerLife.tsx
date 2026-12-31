// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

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

export function InnerLifeRow({ lines }: { lines: string[] }) {
  return (
    <details className="inner-life">
      <summary>Inner Life<span className="inner-life-chevron" aria-hidden="true" /></summary>
      {(lines.length ? lines : ['No other feelings right now.']).map(line => (
        <p className="muted small" key={line}>{line}</p>
      ))}
    </details>
  );
}
