// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useEffect, useRef, useState, type CSSProperties, type ReactNode } from 'react';
import { createPortal } from 'react-dom';

type TooltipPosition = CSSProperties & { '--stat-anchor-left': string };

export function StatDetails({ details, className, style, children }: {
  details: string; className: string; style?: CSSProperties; children: ReactNode;
}) {
  const [position, setPosition] = useState<TooltipPosition>();
  const anchor = useRef<HTMLDivElement>(null);
  const press = useRef<number | undefined>(undefined);
  const hideAfterTouch = useRef<number | undefined>(undefined);

  const cancelPress = () => window.clearTimeout(press.current);
  const hide = () => setPosition(undefined);
  const show = () => {
    if (!anchor.current) return;
    window.clearTimeout(hideAfterTouch.current);
    const rect = anchor.current.getBoundingClientRect();
    const safeTop = Number.parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--fp-safe-top')) || 0;
    setPosition({
      '--stat-anchor-left': `${rect.left}px`,
      ...(rect.top >= safeTop + 100 ? { bottom: window.innerHeight - rect.top + 6 } : { top: rect.bottom + 6 }),
    });
  };

  useEffect(() => () => {
    window.clearTimeout(press.current);
    window.clearTimeout(hideAfterTouch.current);
  }, []);

  useEffect(() => {
    if (!position) return;
    const dismissOutside = (event: PointerEvent) => {
      if (event.target instanceof Node && !anchor.current?.contains(event.target)) hide();
    };
    const dismissOnEscape = (event: KeyboardEvent) => {
      if (event.key === 'Escape') hide();
    };
    window.addEventListener('pointerdown', dismissOutside);
    window.addEventListener('keydown', dismissOnEscape);
    window.addEventListener('scroll', hide, true);
    window.addEventListener('resize', hide);
    return () => {
      window.removeEventListener('pointerdown', dismissOutside);
      window.removeEventListener('keydown', dismissOnEscape);
      window.removeEventListener('scroll', hide, true);
      window.removeEventListener('resize', hide);
    };
  }, [position]);

  return (
    <div
      ref={anchor}
      className={className}
      style={style}
      tabIndex={0}
      aria-description={details.split('\n').join('. ')}
      onPointerEnter={(event) => { if (event.pointerType === 'mouse') show(); }}
      onPointerLeave={(event) => { if (event.pointerType === 'mouse') hide(); }}
      onFocus={(event) => { if (event.currentTarget.matches(':focus-visible')) show(); }}
      onBlur={hide}
      onPointerDown={(event) => {
        if (event.pointerType !== 'touch') return;
        cancelPress();
        press.current = window.setTimeout(() => {
          show();
          hideAfterTouch.current = window.setTimeout(hide, 4000);
        }, 500);
      }}
      onPointerUp={cancelPress}
      onPointerMove={(event) => { if (event.pointerType === 'touch') cancelPress(); }}
      onPointerCancel={cancelPress}
      onContextMenu={(event) => event.preventDefault()}
    >
      {children}
      {position && createPortal(<span className="stat-details-tip" role="tooltip" style={position}>{details}</span>, document.body)}
    </div>
  );
}
