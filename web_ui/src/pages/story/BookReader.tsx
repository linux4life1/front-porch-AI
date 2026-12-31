// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The web book reader: a paper, two-margin, CSS-columns paginated book with
// prev/next, keyboard flips, a Contents drawer, reading-progress persistence
// (last_read_page_index), continuous "Read aloud" scene narration, and the
// page-turn sound when ambient sound is on.

import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react';
import { api } from '../../api/client';
import type { StoryProject } from '../../storyTypes';
import { ChevronLeftIcon, ChevronRightIcon } from './icons';
import { splitParagraphs } from './paragraphs';
import { ReaderBar, ReaderStatus, type ReaderChrome } from './ReaderBar';
import { TocDrawer } from './TocDrawer';
import { bookTocEntries } from './tocEntries';
import { useLeafTurn } from './useLeafTurn';
import { remapPage, useBookPages } from './useBookPages';
import { paragraphRanges, wordRange, useSceneNarration } from './useSceneNarration';

export function BookReader({ id, project, chrome }: { id: string; project: StoryProject; chrome: ReaderChrome }) {
  const flowRef = useRef<HTMLDivElement | null>(null);
  const viewportRef = useRef<HTMLDivElement | null>(null);
  const [page, setPage] = useState(0);
  const [tocOpen, setTocOpen] = useState(false);
  const restoredRef = useRef(false);
  const saveTimer = useRef<ReturnType<typeof setTimeout> | null>(null);
  const soundRef = useRef(chrome.ambient.on);
  useEffect(() => { soundRef.current = chrome.ambient.on; }, [chrome.ambient.on]);

  const sceneProse = useCallback((ai: number, si: number): string => {
    const beats = project.beats[`${ai}-${si}`] ?? [];
    return beats
      .map((_, bi) => project.prose[`${ai}-${si}-${bi}`]?.final ?? project.prose[`${ai}-${si}-${bi}`]?.draft ?? '')
      .filter(Boolean)
      .join('\n\n');
  }, [project]);

  const proseScenes = useMemo(() => {
    const out: { ai: number; si: number; text: string }[] = [];
    project.acts.forEach((_, ai) => {
      (project.scenes[String(ai)] ?? []).forEach((_, si) => {
        const text = sceneProse(ai, si);
        if (text.trim()) out.push({ ai, si, text });
      });
    });
    return out;
  }, [project, sceneProse]);

  const signature = `${id}:${project.updated_at}:${proseScenes.length}`;
  const { totalPages, stride, anchors, step } = useBookPages(flowRef, viewportRef, signature);

  const first = page - page % step;
  const label = step === 2 && first + 1 < totalPages ? `${first+1}-${first+2}` : String(first+1);
  const anchorsRef = useRef(anchors);
  useLayoutEffect(() => {
    const previous = anchorsRef.current;
    anchorsRef.current = anchors;
    if (restoredRef.current) setPage(p => remapPage(p, previous, anchors));
  }, [anchors]);

  const playPageTurn = useCallback(() => {
    if (!soundRef.current) return;
    try {
      const a = new Audio('/audio/page_turn.wav');
      a.volume = 0.5;
      void a.play().catch(() => {});
    } catch { /* asset not served — silent */ }
  }, []);
  const pageCount = useRef(totalPages);
  pageCount.current = totalPages;
  const goTo = useCallback((p: number) => {
    setPage(Math.max(0, Math.min(p, pageCount.current - 1)));
  }, []);

  const jumpToScene = useCallback((ai: number, si: number) => {
    const pg = anchorsRef.current[`scene:${ai}-${si}`];
    if (pg !== undefined) goTo(pg);
  }, [goTo]);

  const sceneElement = (idx: number) => {
    const sc = proseScenes[idx];
    return flowRef.current?.querySelector<HTMLElement>(`[data-anchor="scene:${sc.ai}-${sc.si}"]`) ?? null;
  };
  const narration = useSceneNarration(id, proseScenes, jumpToScene, sceneElement, (range) => {
    const vp = viewportRef.current;
    if (!vp || !stride) return;
    const delta = Math.floor((range.getBoundingClientRect().left - vp.getBoundingClientRect().left) / stride);
    if (delta >= step || delta < 0) goTo(first + delta);
  });

  const { stop } = narration;
  const manualTurn = useCallback(() => {
    stop();
    playPageTurn();
  }, [stop, playPageTurn]);
  const { flip, handlers } = useLeafTurn(viewportRef, first, step, stride, totalPages, anchors, goTo, manualTurn);

  const readVisible = () => {
    let at = 0;
    proseScenes.forEach((s, i) => {
      const start = anchors[`scene:${s.ai}-${s.si}`];
      if (start !== undefined && start <= page) at = i;
    });
    const scene = sceneElement(at);
    const vp = viewportRef.current;
    let from = 0;
    if (scene && vp) {
      const text = proseScenes[at].text;
      const parts = paragraphRanges(scene, text);
      const left = vp.getBoundingClientRect().left;
      for (const match of text.matchAll(/\S+/g)) {
        const range = wordRange(parts,match.index,match.index+match[0].length);
        if (range && range.getBoundingClientRect().left >= left) { from = match.index; break; }
      }
    }
    void narration.start(at,from);
  };

  useEffect(() => {
    if (restoredRef.current || totalPages <= 1) return;
    restoredRef.current = true;
    const saved = project.last_read_page_index || 0;
    if (saved > 0) setPage(Math.min(saved, totalPages - 1));
  }, [totalPages, project.last_read_page_index]);

  useEffect(() => {
    setPage((p) => Math.min(p, Math.max(0, totalPages - 1)));
  }, [totalPages]);

  useEffect(() => {
    if (!restoredRef.current) return;
    if (saveTimer.current) clearTimeout(saveTimer.current);
    saveTimer.current = setTimeout(() => {
      api
        .post(`/api/stories/${id}/reading-position`, { page })
        .catch((e) => console.warn('[story] reading position not saved', e));
    }, 900);
    return () => { if (saveTimer.current) clearTimeout(saveTimer.current); };
  }, [page, id]);

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (tocOpen || e.defaultPrevented || e.altKey || e.ctrlKey || e.metaKey) return;
      if (e.key === 'ArrowRight' || e.key === 'ArrowLeft') {
        e.preventDefault();
        flip(e.key === 'ArrowRight' ? 1 : -1);
      }
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [flip, tocOpen]);

  const entries = bookTocEntries(project, anchors, page, p => { narration.stop(); goTo(p); }).map(entry => ({
    ...entry, current: entry.num !== '' && entry.num > first && entry.num <= first + step,
  }));

  return (
    <div>
      <ReaderBar chrome={chrome} where={`Page ${label} of ${totalPages}`}
        reading={narration.reading} canRead={proseScenes.length > 0}
        onRead={readVisible} onStop={narration.stop}
        onContents={() => setTocOpen(true)} />
      <ReaderStatus chrome={chrome} narration={narration} />

      <div className="s-reader-book">
        <div className="book-wrap">
          <div className="book-page" data-step={step} ref={viewportRef} {...handlers}>
            <div className="book-spread">
              <div className="book-flow" ref={flowRef}
                style={{ transform: `translateX(-${first * stride}px)` }}>
                <div className="book-cover" data-anchor="title">
                  <h1>{project.title}</h1>
                  <p className="byline">A Porch Story</p>
                  {project.concept && <p className="concept">{project.concept}</p>}
                </div>

                {project.acts.map((act, ai) => {
                  const scenes = project.scenes[String(ai)] ?? [];
                  return (
                    <div key={ai} style={{ display: 'contents' }}>
                      <div className="book-act" data-anchor={`act:${ai}`}>
                        <ActPlate />
                        <span className="act-kicker">Act {act.number}</span>
                        {act.title && <h2>{act.title}</h2>}
                        {act.description && <p className="act-desc">{act.description}</p>}
                      </div>
                      {scenes.map((sc, si) => {
                        const text = sceneProse(ai, si);
                        if (!text) return null;
                        return (
                          <div key={si} className="book-scene" data-anchor={`scene:${ai}-${si}`}>
                            <div className="scene-h">
                              <h3>{sc.title || `Scene ${sc.number}`}</h3>
                              {sc.location && <div className="scene-loc">{sc.location}</div>}
                            </div>
                            {splitParagraphs(text).map((para, pi) => <p key={pi}>{para}</p>)}
                          </div>
                        );
                      })}
                    </div>
                  );
                })}

                <div className="book-end" data-anchor="end">
                  <h2>The End</h2>
                  <p>— {project.title} —</p>
                </div>
              </div>
              {Array.from({ length: step }, (_, i) =>
                <span key={i} className="book-folio">{first+i < totalPages ? `—  ${first+i+1}  —` : ''}</span>)}
            </div>
          </div>
        </div>
      </div>

      <div className="s-pager">
        <div className="s-pager-prog">
          <i style={{ width: `${totalPages > step ? Math.round((first / step / (Math.ceil(totalPages / step) - 1)) * 100) : 100}%` }} />
        </div>
        <div className="s-pager-pill">
          <button type="button" className="s-btn-ico ghost" data-testid="reader-prev-page" aria-label="Previous page"
            disabled={first <= 0} onClick={() => flip(-1)}><ChevronLeftIcon /></button>
          <span className="s-pager-ind">Page {label} / {totalPages}</span>
          <button type="button" className="s-btn-ico ghost" data-testid="reader-next-page" aria-label="Next page"
            disabled={first + step >= totalPages} onClick={() => flip(1)}><ChevronRightIcon /></button>
        </div>
      </div>

      {tocOpen && <TocDrawer title={project.title} entries={entries} onClose={() => setTocOpen(false)} />}
    </div>
  );
}

function ActPlate() {
  return (
    <svg className="book-plate" viewBox="0 0 182 90" aria-hidden="true" stroke="currentColor"
      fill="none" strokeWidth="1.1" strokeLinejoin="round">
      <path d="M58 41A33 33 0 1 1 124 41M12 63L34 56 47 49 56 51 75 32 87 44 92 43 117 62M96 45L110 35 117 41 123 39 143 55 170 63M49 61L75 32 69 47 75 44 79 51 82 46 96 61M101 49L110 35 112 46 117 44 133 61" />
      <circle cx="98" cy="26" r="8" />
      {Array.from({length: 6}, (_,i) =>
        <path key={i} d={`M${56+i*4} 61L${66+i*3} ${50+i}M${116+i*4} 61L${111+i*3} ${53-i*.5}`} />)}
      {[[24,38],[36,27],[45,41],[139,38],[150,30],[158,44]].map(([x,y]) =>
        <g key={x}>
          <path d={`M${x} ${y}V63`} />
          {Array.from({length:5}, (_,i) =>
            <path key={i} d={`M${x-i-2} ${y+(62-y)*i/5+6}l${i+2} -6 ${i+2} 6`} />)}
        </g>)}
      <path d="M6 64H176M21 68H74M81 68H118M124 68H161M37 72H97M109 72H142M58 76H80M86 76H123M73 80H107M87 84H96" />
    </svg>
  );
}
