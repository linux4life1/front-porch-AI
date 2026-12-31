// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useCallback, useLayoutEffect, useRef, type PointerEvent, type RefObject } from 'react';

// Keep pagination and React off the animation path. Temporary faces are
// inert, so only the original text participates in accessibility or input.
function sheets(host: HTMLElement, first: number, target: number, step: number, stride: number, total: number, anchors: Record<string, number>) {
  const source = host.firstElementChild as HTMLElement;
  const d = Math.sign(target - first);
  const wide = step === 2;
  const left = 'inset(0 50% 0 0)';
  const right = 'inset(0 0 0 50%)';
  // Each anchor starts a fresh column. Keep only sections intersecting
  // these two spreads, including any scene continuing from an earlier one.
  const flow = source.querySelector<HTMLElement>('.book-flow')!;
  const sections = Array.from(flow.querySelectorAll<HTMLElement>('[data-anchor]'));
  const pageOf = (section: HTMLElement) => anchors[section.dataset.anchor!] ?? 0;
  const from = Math.min(first, target);
  const until = Math.max(first, target) + step;
  const visible = sections.filter((section, i) => pageOf(section) < until &&
    (i === sections.length - 1 || pageOf(sections[i+1]) > from));
  const base = visible.length ? pageOf(visible[0]) : 0;
  const copy = () => {
    const el = source.cloneNode(false) as HTMLElement;
    const text = flow.cloneNode(false) as HTMLElement;
    for (const section of visible) text.append(section.cloneNode(true));
    el.append(text);
    source.querySelectorAll('.book-folio').forEach(f => el.append(f.cloneNode(true)));
    el.inert = true;
    host.append(el);
    return el;
  };
  function position(el: HTMLElement, start: number) {
    el.querySelector<HTMLElement>('.book-flow')!.style.transform = `translateX(${(base-start) * stride}px)`;
    el.querySelectorAll('.book-folio').forEach((f, i) => {
      f.textContent = start + i < total ? `—  ${start+i+1}  —` : '';
    });
  }
  const under = copy();
  position(under, target);
  if (wide) under.style.clipPath = d > 0 ? right : left;
  const sheet = wide ? copy() : d > 0 ? source : under;
  if (wide) position(sheet, first);
  sheet.classList.add('turning');
  let back = false;
  return {
    paint(p: number) {
      const lift = Math.sin(p * Math.PI);
      if (wide) {
        if ((p >= .5) !== back) {
          back = !back;
          position(sheet, back ? target : first);
        }
        sheet.style.clipPath = (d > 0) !== back ? right : left;
        sheet.style.transform = `rotateY(${-180*d*(p-Number(back))}deg) skewY(${-1.5*d*lift}deg)`;
      } else {
        sheet.style.transform = `translateX(${-100*(d > 0 ? p : 1-p)}%) rotateY(${-10*lift}deg)`;
      }
      sheet.style.setProperty('--lift', String(lift));
      sheet.style.setProperty('--glint', `${45+32*p}%`);
    },
    remove() {
      if (wide) sheet.remove();
      under.remove();
      source.classList.remove('turning');
      source.style.removeProperty('transform');
      source.style.removeProperty('--lift');
      source.style.removeProperty('--glint');
    },
  };
}

export function useLeafTurn(ref: RefObject<HTMLDivElement | null>, first: number, step: number,
  stride: number, total: number, anchors: Record<string, number>, goTo: (page: number) => void, sound: () => void) {
  const drag = useRef<{ id: number; x: number; time: number } | null>(null);
  const active = useRef<{ d: number; progress: number; frame: number; faces?: ReturnType<typeof sheets> } | null>(null);
  const clear = useCallback(() => {
    const t = active.current;
    if (t) {
      cancelAnimationFrame(t.frame);
      t.faces?.remove();
    }
    active.current = null;
    drag.current = null;
  }, []);
  useLayoutEffect(() => clear, [first, step, stride, total, clear]);
  const begin = useCallback((d: number) => {
    const target = first + step*d;
    if (!ref.current || active.current || target < 0 || target >= total) return false;
    const faces = window.matchMedia('(prefers-reduced-motion: reduce)').matches
      ? undefined : sheets(ref.current, first, target, step, stride, total, anchors);
    active.current = { d, progress: 0, frame: 0, faces };
    return true;
  }, [ref, first, step, stride, total, anchors]);
  const settle = useCallback((commit: boolean) => {
    const t = active.current;
    if (!t || t.frame) return;
    if (commit) sound();
    const start = performance.now();
    const delta = Number(commit) - t.progress;
    const duration = t.faces ? 440 * Math.abs(delta) : 0;
    function animate(now: number) {
      if (!t || active.current !== t) return;
      const x = duration ? Math.max(0, Math.min(1, (now-start)/duration)) : 1;
      t.faces?.paint(t.progress + delta*x*x*(3-2*x));
      if (x < 1) t.frame = requestAnimationFrame(animate);
      else {
        clear();
        if (commit) goTo(first + t.d*step);
      }
    }
    animate(start);
  }, [clear, first, goTo, sound, step]);
  const flip = useCallback((d: number) => {
    if (!drag.current && begin(d)) settle(true);
  }, [begin, settle]);
  const handlers = {
    onPointerDown(e: PointerEvent<HTMLDivElement>) {
      if (active.current || drag.current || e.button !== 0) return;
      drag.current = { id: e.pointerId, x: e.clientX, time: e.timeStamp };
      e.currentTarget.setPointerCapture(e.pointerId);
    },
    onPointerMove(e: PointerEvent<HTMLDivElement>) {
      if (drag.current?.id !== e.pointerId) return;
      const dx = drag.current.x - e.clientX;
      if (Math.abs(dx) > 6 && !active.current) begin(Math.sign(dx));
      const t = active.current;
      if (t) {
        t.progress = Math.max(0, Math.min(1, t.d*dx / e.currentTarget.clientWidth));
        t.faces?.paint(t.progress);
      }
    },
    onPointerUp(e: PointerEvent<HTMLDivElement>) {
      if (drag.current?.id !== e.pointerId) return;
      const dx = drag.current.x - e.clientX;
      const speed = dx / Math.max(1, e.timeStamp - drag.current.time);
      drag.current = null;
      const t = active.current;
      if (t) settle(speed*t.d > .32 || (speed*t.d > -.32 && t.progress > .32));
      else if (Math.abs(dx) < 7) {
        const box = e.currentTarget.getBoundingClientRect();
        const x = (e.clientX - box.left) / box.width;
        if (x < .24 || x > .76) flip(x < .5 ? -1 : 1);
      }
    },
    onLostPointerCapture(e: PointerEvent<HTMLDivElement>) {
      if (drag.current?.id !== e.pointerId) return;
      drag.current = null;
      settle(false);
    },
  };
  return { flip, handlers };
}
