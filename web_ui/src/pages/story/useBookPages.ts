// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// CSS-columns pagination for the web book reader. The book content flows into a
// fixed-height multi-column box; each column is one "page". This measures the
// total page count, the per-page horizontal stride (for the flip transform), and
// the page index of every TOC anchor ([data-anchor] element). Recomputes on
// resize and whenever the content signature changes.
//
import { useCallback, useEffect, useState, type RefObject } from 'react';

const GAP = 72; // column-gap; ≥ page side inset (36) so margins stay clean.

export interface BookLayout {
  totalPages: number;
  stride: number;
  step: number;
  anchors: Record<string, number>;
}

// Preserve the section and approximate progress through it on a reflow.
export function remapPage(page: number, before: Record<string, number>, after: Record<string, number>) {
  const keys = Object.keys(before);
  const i = keys.findIndex((key, idx) => before[key] <= page && (idx === keys.length-1 || before[keys[idx+1]] > page));
  if (i < 0 || after[keys[i]] === undefined) return page;
  const start = keys[i], end = keys[i+1];
  if (!end || after[end] === undefined) return after[start];
  const fraction = (page - before[start]) / Math.max(1, before[end] - before[start]);
  return after[start] + Math.floor(fraction * (after[end] - after[start]));
}

export function useBookPages(
  flowRef: RefObject<HTMLDivElement | null>,
  viewportRef: RefObject<HTMLDivElement | null>,
  signature: string,
) {
  const [layout, setLayout] = useState<BookLayout>({ totalPages: 1, stride: 1, step: 1, anchors: {} });

  const remeasure = useCallback(() => {
    const flow = flowRef.current;
    if (!flow) return;
    const width = viewportRef.current?.clientWidth ?? 0;
    const step = width > 752 ? 2 : 1;
    const fw = Math.floor(width / step) - GAP;
    if (fw <= 0) return;
    flow.style.width = `${fw}px`;
    flow.style.columnWidth = `${fw}px`;
    flow.style.columnGap = `${GAP}px`;

    const stride = fw + GAP;
    const totalPages = Math.max(1, Math.round((flow.scrollWidth + GAP) / stride));

    const anchors: Record<string, number> = {};
    flow.querySelectorAll<HTMLElement>('[data-anchor]').forEach((el) => {
      const key = el.dataset.anchor;
      if (key) anchors[key] = Math.max(0, Math.round(el.offsetLeft / stride));
    });

    setLayout({ totalPages, stride, anchors, step });
  }, [flowRef, viewportRef]);

  useEffect(() => {
    let active = true;
    remeasure();
    void document.fonts?.ready.then(() => { if (active) remeasure(); });
    return () => { active = false; };
  }, [remeasure, signature]);

  useEffect(() => {
    const vp = viewportRef.current;
    if (!vp || typeof ResizeObserver === 'undefined') return;
    const ro = new ResizeObserver(() => remeasure());
    ro.observe(vp);
    return () => ro.disconnect();
  }, [viewportRef, remeasure]);

  return { ...layout, remeasure };
}
