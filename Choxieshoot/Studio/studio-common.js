/* Choxieshoot Browser Studio — shared utilities, curated wallpapers, API client, QR encoder, and Share modal */
(function () {
  "use strict";

  const Icons = {
    aperture: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"/><path d="M14.31 8l5.74 9.94M9.69 8h11.48M7.38 12l5.74-9.94M9.69 16L3.95 6.06M14.31 16H2.83M16.62 12l-5.74 9.94"/></svg>',
    library: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="3" width="7" height="7" rx="1.5"/><rect x="14" y="3" width="7" height="7" rx="1.5"/><rect x="3" y="14" width="7" height="7" rx="1.5"/><rect x="14" y="14" width="7" height="7" rx="1.5"/></svg>',
    arrowLeft: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><line x1="19" y1="12" x2="5" y2="12"/><polyline points="12 19 5 12 12 5"/></svg>',
    search: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="11" cy="11" r="7"/><line x1="20" y1="20" x2="16.2" y2="16.2"/></svg>',
    upload: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><polyline points="17 8 12 3 7 8"/><line x1="12" y1="3" x2="12" y2="15"/></svg>',
    duplicate: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><rect x="8" y="8" width="12" height="12" rx="2"/><path d="M4 16V6a2 2 0 0 1 2-2h10"/></svg>',
    lock: '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V7a4 4 0 0 1 8 0v4"/></svg>',
    unlock: '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V7a4 4 0 0 1 7.75-1.5"/></svg>',
    undo: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M3 7v6h6"/><path d="M21 17a9 9 0 0 0-9-9 9 9 0 0 0-6 2.3L3 13"/></svg>',
    redo: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M21 7v6h-6"/><path d="M3 17a9 9 0 0 1 9-9 9 9 0 0 1 6 2.3l3 2.7"/></svg>',
    share: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M4 12v8a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-8"/><polyline points="16 6 12 2 8 6"/><line x1="12" y1="2" x2="12" y2="15"/></svg>',
    download: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><polyline points="7 10 12 15 17 10"/><line x1="12" y1="15" x2="12" y2="3"/></svg>',
    copy: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><rect x="9" y="9" width="13" height="13" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/></svg>',
    sun: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.93 4.93l1.41 1.41M17.66 17.66l1.41 1.41M2 12h2M20 12h2M6.34 17.66l-1.41 1.41M19.07 4.93l-1.41 1.41"/></svg>',
    moon: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"/></svg>',
    close: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg>',
    play: '<svg width="15" height="15" viewBox="0 0 24 24" fill="currentColor"><polygon points="6 4 20 12 6 20 6 4"/></svg>',
    pause: '<svg width="15" height="15" viewBox="0 0 24 24" fill="currentColor"><rect x="6" y="4" width="4" height="16" rx="1"/><rect x="14" y="4" width="4" height="16" rx="1"/></svg>',
    scissors: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><circle cx="6" cy="6" r="3"/><circle cx="6" cy="18" r="3"/><line x1="20" y1="4" x2="8.12" y2="15.88"/><line x1="14.47" y1="14.48" x2="20" y2="20"/><line x1="8.12" y1="8.12" x2="12" y2="12"/></svg>',
    trash: '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><polyline points="3 6 5 6 21 6"/><path d="M19 6l-1 14a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2L5 6"/><path d="M10 11v6M14 11v6"/></svg>',
    eye: '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M1 12s4-8 11-8 11 8 11 8-4 8-11 8-11-8-11-8z"/><circle cx="12" cy="12" r="3"/></svg>',
    eyeOff: '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M17.94 17.94A10.07 10.07 0 0 1 12 20c-7 0-11-8-11-8a18.45 18.45 0 0 1 5.06-5.94M9.9 4.24A9.12 9.12 0 0 1 12 4c7 0 11 8 11 8a18.5 18.5 0 0 1-2.16 3.19"/><line x1="1" y1="1" x2="23" y2="23"/></svg>',
    cursor: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M3 3l7.07 16.97 2.51-7.39 7.39-2.51L3 3z"/></svg>',
    brush: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M12 19l7-7 3 3-7 7-3-3z"/><path d="M18 13l-1.5-7.5L2 2l3.5 14.5L13 18l5-5z"/></svg>',
    highlighter: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M9 11l-6 6v3h9l3-3"/><path d="M22 12l-4.6 4.6a2 2 0 0 1-2.8 0l-5.2-5.2a2 2 0 0 1 0-2.8L14 4"/></svg>',
    arrow: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><line x1="5" y1="19" x2="19" y2="5"/><polyline points="10 5 19 5 19 14"/></svg>',
    rect: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="5" width="18" height="14" rx="2"/></svg>',
    ellipse: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75"><ellipse cx="12" cy="12" rx="9" ry="7"/></svg>',
    text: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><polyline points="4 7 4 4 20 4 20 7"/><line x1="9" y1="20" x2="15" y2="20"/><line x1="12" y1="4" x2="12" y2="20"/></svg>',
    callout: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"/></svg>',
    loupe: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><circle cx="11" cy="11" r="7"/><line x1="21" y1="21" x2="16.2" y2="16.2"/><line x1="11" y1="8" x2="11" y2="14"/><line x1="8" y1="11" x2="14" y2="11"/></svg>',
    step: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75"><circle cx="12" cy="12" r="9"/><path d="M12 8v8M10 10l2-2" stroke-linecap="round" stroke-linejoin="round"/></svg>',
    redact: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75"><rect x="3" y="3" width="18" height="18" rx="2"/><path d="M3 9h18M3 15h18M9 3v18M15 3v18"/></svg>',
    spotlight: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75"><rect x="3" y="3" width="18" height="18" rx="2" stroke-dasharray="3 3"/><circle cx="12" cy="12" r="4"/></svg>',
    crop: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M6.13 1L6 16a2 2 0 0 0 2 2h15"/><path d="M1 6.13L16 6a2 2 0 0 1 2 2v15"/></svg>',
    dropper: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M2 22l1-1h3l9-9"/><path d="M3 21v-3l9-9"/><path d="M15 6l3.4-3.4a2.1 2.1 0 1 1 3 3L18 9l.4.4a2.1 2.1 0 1 1-3 3l-3.8-3.8a2.1 2.1 0 1 1 3-3l.4.4z"/></svg>',
    eraser: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M20 20H7L3 16c-.6-.6-.6-1.5 0-2.1l10-10c.6-.6 1.5-.6 2.1 0l6 6c.6.6.6 1.5 0 2.1L13 20"/></svg>',
    split: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round"><line x1="12" y1="3" x2="12" y2="21"/><rect x="3" y="6" width="6" height="12" rx="1"/><rect x="15" y="6" width="6" height="12" rx="1"/></svg>',
    plus: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><line x1="12" y1="5" x2="12" y2="19"/><line x1="5" y1="12" x2="19" y2="12"/></svg>',
    minus: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><line x1="5" y1="12" x2="19" y2="12"/></svg>',
    up: '<svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="18 15 12 9 6 15"/></svg>',
    down: '<svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="6 9 12 15 18 9"/></svg>',
    link: '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 0-7.07-7.07l-1.72 1.71"/><path d="M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71"/></svg>',
    bookmark: '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M19 21l-7-5-7 5V5a2 2 0 0 1 2-2h10a2 2 0 0 1 2 2z"/></svg>',
    bookmarkFill: '<svg width="13" height="13" viewBox="0 0 24 24" fill="currentColor" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"><path d="M19 21l-7-5-7 5V5a2 2 0 0 1 2-2h10a2 2 0 0 1 2 2z"/></svg>',
    checkSquare: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><polyline points="9 11 12 14 22 4"/><path d="M21 12v7a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h11"/></svg>',
    frame: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="3" width="18" height="18" rx="2"/><circle cx="8.5" cy="8.5" r="1.5"/><path d="M21 15l-5-5L5 21"/></svg>',
    volume: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><polygon points="11 5 6 9 2 9 2 15 6 15 11 19 11 5"/><path d="M15.54 8.46a5 5 0 0 1 0 7.07"/></svg>',
    volumeOff: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><polygon points="11 5 6 9 2 9 2 15 6 15 11 19 11 5"/><line x1="23" y1="9" x2="17" y2="15"/><line x1="17" y1="9" x2="23" y2="15"/></svg>',
    mic: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M12 1a3 3 0 0 0-3 3v8a3 3 0 0 0 6 0V4a3 3 0 0 0-3-3z"/><path d="M19 10v2a7 7 0 0 1-14 0v-2"/><line x1="12" y1="19" x2="12" y2="23"/></svg>',
    check: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><polyline points="20 6 9 17 4 12"/></svg>',
    rotate: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M21 12a9 9 0 1 1-9-9c2.52 0 4.93 1 6.74 2.74L21 8"/><path d="M21 3v5h-5"/></svg>',
    flipH: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3v18M8 7l-5 5 5 5V7zM16 7l5 5-5 5V7z"/></svg>',
    flipV: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M3 12h18M7 8l5-5 5 5H7zM7 16l5 5 5-5H7z"/></svg>',
    save: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M19 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h11l5 5v11a2 2 0 0 1-2 2z"/><polyline points="17 21 17 13 7 13 7 21"/><polyline points="7 3 7 8 15 8"/></svg>',
    help: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"/><path d="M9.09 9a3 3 0 0 1 5.83 1c0 2-3 3-3 3"/><line x1="12" y1="17" x2="12.01" y2="17"/></svg>',
    repeat: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><polyline points="17 1 21 5 17 9"/><path d="M3 11V9a4 4 0 0 1 4-4h14"/><polyline points="7 23 3 19 7 15"/><path d="M21 13v2a4 4 0 0 1-4 4H3"/></svg>',
    motion: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round"><path d="M2 8h8M4 12h12M2 16h10"/><circle cx="19" cy="12" r="3"/></svg>'
  };

  /* Shared curated studio wallpapers (tasteful architectural/film tones, zero purple AI slop) */
  const STUDIO_BACKDROPS = [
    { id: "none", name: "None", css: "repeating-conic-gradient(#262e2d 0% 25%, #191f1e 0% 50%) 50% / 10px 10px", type: "none" },
    { id: "obsidian", name: "Obsidian", css: "#0A0D0D", type: "solid", color: "#0A0D0D" },
    { id: "seafoam", name: "Seafoam Mesh", css: "radial-gradient(at 18% 22%, #20CBB3 0%, transparent 56%), radial-gradient(at 84% 78%, #0E4F4C 0%, transparent 60%), linear-gradient(135deg, #07191A 0%, #0D3534 100%)", type: "mesh", stops: ["#07191A", "#0D3534", "#20CBB3", "#0E4F4C"] },
    { id: "deepfjord", name: "Deep Fjord", css: "radial-gradient(at 20% 80%, #1F6E75 0%, transparent 55%), radial-gradient(at 80% 15%, #3A9E99 0%, transparent 50%), linear-gradient(145deg, #0A1B21 0%, #11343D 100%)", type: "mesh", stops: ["#0A1B21", "#11343D", "#3A9E99", "#1F6E75"] },
    { id: "ember", name: "Ember Clay", css: "radial-gradient(at 15% 20%, #FF7A59 0%, transparent 54%), radial-gradient(at 85% 85%, #8F2B1A 0%, transparent 58%), linear-gradient(135deg, #1E0E0A 0%, #461A11 100%)", type: "mesh", stops: ["#1E0E0A", "#461A11", "#FF7A59", "#8F2B1A"] },
    { id: "sandstone", name: "Sandstone", css: "radial-gradient(at 15% 15%, #FBF8F3 0%, transparent 55%), radial-gradient(at 85% 85%, #D9CFC1 0%, transparent 60%), linear-gradient(135deg, #EFEAE2 0%, #DDD4C7 100%)", type: "mesh", stops: ["#EFEAE2", "#DDD4C7", "#FBF8F3", "#D9CFC1"] },
    { id: "alpine", name: "Alpine Mist", css: "radial-gradient(at 80% 20%, #D9ECE9 0%, transparent 55%), radial-gradient(at 20% 85%, #9FC5C0 0%, transparent 58%), linear-gradient(135deg, #E8F0EF 0%, #BDD3D0 100%)", type: "mesh", stops: ["#E8F0EF", "#BDD3D0", "#D9ECE9", "#9FC5C0"] },
    { id: "carbon", name: "Carbon Grid", css: "linear-gradient(rgba(255,255,255,0.06) 1px, transparent 1px) 0 0 / 24px 24px, linear-gradient(90deg, rgba(255,255,255,0.06) 1px, transparent 1px) 0 0 / 24px 24px, #0D1111", type: "grid" },
    { id: "dusk", name: "Cedar Dusk", css: "radial-gradient(at 25% 20%, #D98C5F 0%, transparent 52%), radial-gradient(at 80% 75%, #2D4F52 0%, transparent 58%), linear-gradient(135deg, #171E21 0%, #2C3A3C 100%)", type: "mesh", stops: ["#171E21", "#2C3A3C", "#D98C5F", "#2D4F52"] },
    { id: "graphite", name: "Graphite", css: "radial-gradient(at 22% 18%, #3B4646 0%, transparent 58%), linear-gradient(145deg, #121617 0%, #22292A 100%)", type: "mesh", stops: ["#121617", "#22292A", "#3B4646", "#1C2324"] },
    { id: "blurred", name: "Blur Self", css: "linear-gradient(135deg, #1C2625, #2E4A46)", type: "blur-self" },
    { id: "auto", name: "Auto Palette", css: "conic-gradient(from 135deg, #20CBB3, #0E4F4C, #FF7A59, #20CBB3)", type: "auto" },
    { id: "gradient", name: "Gradient", css: "linear-gradient(135deg, #0E8473, #1D2C2B)", type: "gradient" },
    { id: "solid", name: "Solid", css: "#20CBB3", type: "solid-custom" },
    { id: "image", name: "Image", css: "linear-gradient(135deg, #182020, #2A3534)", type: "image" }
  ];

  function drawStudioBackdrop(ctx, w, h, id, opts) {
    const o = opts || {};
    const bd = STUDIO_BACKDROPS.find((b) => b.id === id);
    if (!bd || id === "none" || id === "transparent") return;

    if (id === "solid" || id === "solid-custom") {
      ctx.fillStyle = o.customColor || "#20CBB3";
      ctx.fillRect(0, 0, w, h);
      return;
    }
    if (id === "slate") {
      ctx.fillStyle = "#111616";
      ctx.fillRect(0, 0, w, h);
      return;
    }
    if (id === "paper") {
      ctx.fillStyle = "#F0ECE5";
      ctx.fillRect(0, 0, w, h);
      return;
    }
    if (id === "mint") {
      drawStudioBackdrop(ctx, w, h, "seafoam", o);
      return;
    }
    if (id === "coral") {
      drawStudioBackdrop(ctx, w, h, "ember", o);
      return;
    }
    if (id === "obsidian") {
      ctx.fillStyle = "#090C0C";
      ctx.fillRect(0, 0, w, h);
      return;
    }
    if (id === "grid" || id === "carbon") {
      ctx.fillStyle = "#0D1111";
      ctx.fillRect(0, 0, w, h);
      ctx.strokeStyle = "rgba(255,255,255,0.055)";
      ctx.lineWidth = Math.max(1, Math.round(w / 1000));
      const step = Math.max(24, Math.round(Math.min(w, h) / 22));
      for (let x = 0; x <= w; x += step) { ctx.beginPath(); ctx.moveTo(x, 0); ctx.lineTo(x, h); ctx.stroke(); }
      for (let y = 0; y <= h; y += step) { ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(w, y); ctx.stroke(); }
      return;
    }
    if (id === "gradient") {
      const ang = ((o.gradAngle != null ? o.gradAngle : 135) * Math.PI) / 180;
      const cx = w / 2, cy = h / 2;
      const r = Math.hypot(w, h) / 2;
      const g = ctx.createLinearGradient(cx - Math.cos(ang) * r, cy - Math.sin(ang) * r, cx + Math.cos(ang) * r, cy + Math.sin(ang) * r);
      g.addColorStop(0, o.gradA || "#0B3A35");
      g.addColorStop(1, o.gradB || "#20CBB3");
      ctx.fillStyle = g;
      ctx.fillRect(0, 0, w, h);
      return;
    }
    if (id === "auto") {
      const [c1, c2] = o.autoColors || ["#0E3A37", "#20CBB3"];
      const g = ctx.createLinearGradient(0, 0, w, h);
      g.addColorStop(0, c1);
      g.addColorStop(1, c2);
      ctx.fillStyle = g;
      ctx.fillRect(0, 0, w, h);
      const r1 = ctx.createRadialGradient(w * 0.2, h * 0.18, 0, w * 0.2, h * 0.18, Math.max(w, h) * 0.65);
      r1.addColorStop(0, "rgba(255,255,255,0.16)");
      r1.addColorStop(1, "rgba(255,255,255,0)");
      ctx.fillStyle = r1;
      ctx.fillRect(0, 0, w, h);
      return;
    }
    if (id === "blurred" && o.sourceMedia) {
      const media = o.sourceMedia;
      const mw = media.videoWidth || media.naturalWidth || media.width || 0;
      const mh = media.videoHeight || media.naturalHeight || media.height || 0;
      if (mw > 0 && mh > 0) {
        const scale = Math.max(w / mw, h / mh) * 1.18;
        const dw = mw * scale, dh = mh * scale;
        ctx.save();
        ctx.filter = `blur(${Math.max(18, Math.round(Math.min(w, h) * 0.045))}px) saturate(1.3) brightness(0.75)`;
        ctx.drawImage(media, (w - dw) / 2, (h - dh) / 2, dw, dh);
        ctx.restore();
        ctx.fillStyle = "rgba(7, 9, 9, 0.22)";
        ctx.fillRect(0, 0, w, h);
        return;
      }
      drawStudioBackdrop(ctx, w, h, "seafoam", o);
      return;
    }
    if (id === "image" && o.customBgImage) {
      const img = o.customBgImage;
      const iw = img.naturalWidth || img.width || 0;
      const ih = img.naturalHeight || img.height || 0;
      if (iw > 0 && ih > 0) {
        const scale = Math.max(w / iw, h / ih);
        const dw = iw * scale, dh = ih * scale;
        ctx.save();
        const blurPx = o.bgBlur || 0;
        if (blurPx > 0) ctx.filter = `blur(${blurPx}px)`;
        ctx.drawImage(img, (w - dw) / 2, (h - dh) / 2, dw, dh);
        ctx.restore();
        if (o.bgDim > 0) {
          ctx.fillStyle = `rgba(0,0,0,${Math.min(0.85, o.bgDim / 100)})`;
          ctx.fillRect(0, 0, w, h);
        }
        return;
      }
    }
    if (bd.type === "mesh" && bd.stops) {
      const [s0, s1, s2, s3] = bd.stops;
      const base = ctx.createLinearGradient(0, 0, w, h);
      base.addColorStop(0, s0);
      base.addColorStop(1, s1);
      ctx.fillStyle = base;
      ctx.fillRect(0, 0, w, h);

      const g1 = ctx.createRadialGradient(w * 0.18, h * 0.22, 0, w * 0.18, h * 0.22, Math.max(w, h) * 0.62);
      g1.addColorStop(0, s2);
      g1.addColorStop(1, "rgba(0,0,0,0)");
      ctx.globalAlpha = 0.62;
      ctx.fillStyle = g1;
      ctx.fillRect(0, 0, w, h);

      const g2 = ctx.createRadialGradient(w * 0.84, h * 0.78, 0, w * 0.84, h * 0.78, Math.max(w, h) * 0.66);
      g2.addColorStop(0, s3);
      g2.addColorStop(1, "rgba(0,0,0,0)");
      ctx.globalAlpha = 0.72;
      ctx.fillStyle = g2;
      ctx.fillRect(0, 0, w, h);
      ctx.globalAlpha = 1;
      return;
    }
    ctx.fillStyle = bd.color || "#111515";
    ctx.fillRect(0, 0, w, h);
  }

  /* Fast 24x24 dominant palette extractor for "Auto Palette" studio backdrops */
  function extractDominantColors(media) {
    try {
      const c = document.createElement("canvas");
      c.width = 24;
      c.height = 24;
      const cx = c.getContext("2d", { willReadFrequently: true });
      cx.drawImage(media, 0, 0, 24, 24);
      const data = cx.getImageData(0, 0, 24, 24).data;
      const buckets = new Map();
      for (let i = 0; i < data.length; i += 4) {
        if (data[i + 3] < 128) continue;
        const r = Math.round(data[i] / 32) * 32;
        const g = Math.round(data[i + 1] / 32) * 32;
        const b = Math.round(data[i + 2] / 32) * 32;
        const key = `${Math.min(255, r)},${Math.min(255, g)},${Math.min(255, b)}`;
        buckets.set(key, (buckets.get(key) || 0) + 1);
      }
      const sorted = Array.from(buckets.entries()).sort((a, b) => b[1] - a[1]).map(([k]) => k.split(",").map(Number));
      const toHex = ([r, g, b]) => `#${[r, g, b].map((v) => Math.max(0, Math.min(255, v)).toString(16).padStart(2, "0")).join("")}`;
      if (sorted.length === 0) return ["#0E3A37", "#20CBB3"];
      const c1 = sorted[0];
      const c2 = sorted.find((c) => Math.hypot(c[0] - c1[0], c[1] - c1[1], c[2] - c1[2]) > 70) || [
        Math.min(255, c1[0] + 48), Math.min(255, c1[1] + 58), Math.min(255, c1[2] + 54)
      ];
      return [toHex(c1), toHex(c2)];
    } catch {
      return ["#0E3A37", "#20CBB3"];
    }
  }

  function el(tag, attrs, children) {
    const node = document.createElement(tag);
    if (attrs) {
      Object.keys(attrs).forEach((key) => {
        const val = attrs[key];
        if (val == null || val === false) return;
        if (key === "class") node.className = val;
        else if (key === "html") node.innerHTML = val;
        else if (key === "text") node.textContent = val;
        else if (key === "value" && (tag === "input" || tag === "textarea" || tag === "select")) node.value = String(val);
        else if (key.startsWith("on") && typeof val === "function") node.addEventListener(key.slice(2).toLowerCase(), val);
        else if (key === "style" && typeof val === "object") Object.assign(node.style, val);
        else node.setAttribute(key, val === true ? "" : String(val));
      });
    }
    if (children != null) {
      const list = Array.isArray(children) ? children : [children];
      list.forEach((child) => {
        if (child == null || child === false) return;
        node.appendChild(typeof child === "string" ? document.createTextNode(child) : child);
      });
    }
    return node;
  }

  function formatTime(sec) {
    const s = Math.max(0, Number(sec) || 0);
    const m = Math.floor(s / 60);
    const r = s - m * 60;
    const whole = Math.floor(r);
    const tenth = Math.floor((r - whole) * 10);
    return `${m}:${String(whole).padStart(2, "0")}.${tenth}`;
  }

  function formatClock(sec) {
    const s = Math.max(0, Math.floor(Number(sec) || 0));
    const m = Math.floor(s / 60);
    return `${m}:${String(s % 60).padStart(2, "0")}`;
  }

  /* Toasts */
  let toastStack = null;
  function showToast(message, isError) {
    if (!toastStack) {
      toastStack = el("div", { class: "toast-stack", role: "status", "aria-live": "polite" });
      document.body.appendChild(toastStack);
    }
    const item = el("div", { class: isError ? "toast is-error" : "toast", text: message });
    toastStack.appendChild(item);
    requestAnimationFrame(() => item.classList.add("is-open"));
    let timer = setTimeout(dismiss, isError ? 3600 : 2200);
    function dismiss() {
      item.classList.remove("is-open");
      setTimeout(() => item.remove(), 240);
    }
    item.addEventListener("pointerenter", () => clearTimeout(timer));
    item.addEventListener("pointerleave", () => { timer = setTimeout(dismiss, 1000); });
  }

  /* Instant-after-first tooltips (emil-design-eng) */
  let tooltipNode = null;
  let tipTimer = null;
  let tipVisibleAt = 0;
  function installTooltips() {
    if (tooltipNode) return;
    tooltipNode = el("div", { class: "cs-tooltip", role: "tooltip" });
    document.body.appendChild(tooltipNode);

    document.addEventListener("pointerover", (e) => {
      const target = e.target.closest("[data-tip]");
      if (!target) return;
      const text = target.getAttribute("data-tip");
      if (!text) return;
      clearTimeout(tipTimer);
      const instant = (Date.now() - tipVisibleAt) < 420;
      const show = () => {
        tooltipNode.textContent = text;
        tooltipNode.classList.toggle("is-instant", instant);
        tooltipNode.classList.add("is-open");
        const r = target.getBoundingClientRect();
        const tr = tooltipNode.getBoundingClientRect();
        let left = Math.round(r.left + r.width / 2 - tr.width / 2);
        left = Math.max(8, Math.min(window.innerWidth - tr.width - 8, left));
        let top = Math.round(r.bottom + 8);
        if (top + tr.height > window.innerHeight - 8) top = Math.round(r.top - tr.height - 8);
        tooltipNode.style.left = `${left}px`;
        tooltipNode.style.top = `${top}px`;
        tipVisibleAt = Date.now();
      };
      if (instant) show();
      else tipTimer = setTimeout(show, 420);
    });
    document.addEventListener("pointerout", (e) => {
      if (!e.target.closest("[data-tip]")) return;
      clearTimeout(tipTimer);
      if (tooltipNode.classList.contains("is-open")) {
        tooltipNode.classList.remove("is-open");
        tipVisibleAt = Date.now();
      }
    });
    document.addEventListener("pointerdown", () => {
      clearTimeout(tipTimer);
      tooltipNode.classList.remove("is-open");
    });
  }

  /* Theme toggle with transition suppression */
  function initTheme() {
    const saved = localStorage.getItem("cs-studio-theme");
    if (saved === "light" || saved === "dark") {
      document.documentElement.setAttribute("data-theme", saved);
    }
  }
  function toggleTheme() {
    document.documentElement.classList.add("theme-switching");
    const cur = document.documentElement.getAttribute("data-theme") === "light" ? "light" : "dark";
    const next = cur === "light" ? "dark" : "light";
    document.documentElement.setAttribute("data-theme", next);
    localStorage.setItem("cs-studio-theme", next);
    requestAnimationFrame(() => requestAnimationFrame(() => {
      document.documentElement.classList.remove("theme-switching");
    }));
    return next;
  }

  /* API Client */
  const API = {
    async listSessions() {
      const res = await fetch("/api/sessions");
      if (!res.ok) throw new Error("Could not load library");
      return res.json();
    },
    async fetchSession(id) {
      const res = await fetch(`/api/sessions/${encodeURIComponent(id)}`);
      if (!res.ok) throw new Error("Session not found");
      return res.json();
    },
    async patchSession(id, patch) {
      const res = await fetch(`/api/sessions/${encodeURIComponent(id)}`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(patch)
      });
      if (!res.ok) throw new Error("Failed to save changes");
      return res.json();
    },
    async deleteSession(id) {
      const res = await fetch(`/api/sessions/${encodeURIComponent(id)}`, { method: "DELETE" });
      if (!res.ok) throw new Error("Could not delete session");
      return res.json();
    },
    async duplicateSession(id) {
      const res = await fetch(`/api/sessions/${encodeURIComponent(id)}/duplicate`, { method: "POST" });
      if (!res.ok) throw new Error("Could not duplicate session");
      return res.json();
    },
    async batchDeleteSessions(ids) {
      const res = await fetch("/api/sessions/batch-delete", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ ids })
      });
      const json = await res.json();
      if (!res.ok || !json.ok) throw new Error(json.error || "Batch delete failed");
      return json;
    },
    async cleanupSessions(mode) {
      const res = await fetch("/api/sessions/cleanup", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ mode })
      });
      const json = await res.json();
      if (!res.ok || !json.ok) throw new Error(json.error || "Cleanup failed");
      return json;
    },
    async copySession(id) {
      const res = await fetch(`/api/sessions/${encodeURIComponent(id)}/copy`, { method: "POST" });
      const json = await res.json();
      if (!res.ok || !json.ok) throw new Error(json.error || "Copy failed");
      return json;
    },
    async importMedia(file) {
      const isVideo = file.type.startsWith("video/") || /\.(mp4|mov|webm|m4v)$/i.test(file.name);
      const extMatch = /\.([a-z0-9]{2,5})$/i.exec(file.name);
      const ext = extMatch ? extMatch[1].toLowerCase() : (isVideo ? "mp4" : "png");
      const title = file.name.replace(/\.[^.]+$/, "") || (isVideo ? "Imported Video" : "Imported Photo");
      const url = `/api/sessions/import?kind=${isVideo ? "video" : "photo"}&ext=${encodeURIComponent(ext)}&title=${encodeURIComponent(title)}`;
      const res = await fetch(url, { method: "POST", body: file });
      const json = await res.json();
      if (!res.ok) throw new Error(json.error || "Import failed");
      return json;
    },
    async saveExport(id, blob, ext) {
      const res = await fetch(`/api/sessions/${encodeURIComponent(id)}/save?ext=${encodeURIComponent(ext)}`, {
        method: "POST",
        body: blob
      });
      const json = await res.json();
      if (!res.ok || !json.ok) throw new Error(json.error || "Save failed");
      return json;
    },
    async exportNativeVideo(id, edit) {
      const res = await fetch(`/api/sessions/${encodeURIComponent(id)}/export-native`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(edit)
      });
      const json = await res.json();
      if (!res.ok || !json.ok) throw new Error(json.error || "Native export failed");
      return json;
    },
    async transcribe(id) {
      const res = await fetch(`/api/sessions/${encodeURIComponent(id)}/transcribe`, { method: "POST" });
      return res.json();
    },
    async sharePublic(id, blob, ext, expiry) {
      const url = `/api/sessions/${encodeURIComponent(id)}/share-public?expiry=${encodeURIComponent(expiry || "24h")}&ext=${encodeURIComponent(ext || "png")}`;
      const res = await fetch(url, { method: "POST", body: blob || new Uint8Array(0) });
      const json = await res.json();
      if (!res.ok || !json.ok) throw new Error(json.error || "Upload failed");
      return json;
    },
    async createPhotoFromFrame(id, pngBlob, title) {
      const url = `/api/sessions/${encodeURIComponent(id)}/create-photo?title=${encodeURIComponent(title || "Video Frame")}`;
      const res = await fetch(url, { method: "POST", body: pngBlob });
      const json = await res.json();
      if (!res.ok || !json.ok) throw new Error(json.error || "Could not open frame");
      return json;
    }
  };

  /* Compact Pure-JS QR Code SVG Generator (Byte mode, ECC L, Versions 1–6) */
  const QR = (function () {
    const EXP = new Uint8Array(512);
    const LOG = new Uint8Array(256);
    let x = 1;
    for (let i = 0; i < 255; i++) {
      EXP[i] = x;
      LOG[x] = i;
      x <<= 1;
      if (x & 256) x ^= 0x11d;
    }
    for (let i = 255; i < 512; i++) EXP[i] = EXP[i - 255];
    const gfMul = (a, b) => (a === 0 || b === 0 ? 0 : EXP[LOG[a] + LOG[b]]);
    function rsGen(ecLen) {
      let poly = [1];
      for (let i = 0; i < ecLen; i++) {
        const next = new Array(poly.length + 1).fill(0);
        for (let j = 0; j < poly.length; j++) {
          next[j] ^= poly[j];
          next[j + 1] ^= gfMul(poly[j], EXP[i]);
        }
        poly = next;
      }
      return poly;
    }
    function rsEncode(data, ecLen) {
      const gen = rsGen(ecLen);
      const out = new Uint8Array(data.length + ecLen);
      out.set(data);
      for (let i = 0; i < data.length; i++) {
        const factor = out[i];
        if (factor === 0) continue;
        for (let j = 0; j < gen.length; j++) out[i + j] ^= gfMul(gen[j], factor);
      }
      return out.slice(data.length);
    }
    const VER = [
      null,
      { size: 21, cap: 17, dataCW: 19, ecCW: 7, blocks: 1, align: [] },
      { size: 25, cap: 32, dataCW: 34, ecCW: 10, blocks: 1, align: [6, 18] },
      { size: 29, cap: 53, dataCW: 55, ecCW: 15, blocks: 1, align: [6, 22] },
      { size: 33, cap: 78, dataCW: 80, ecCW: 20, blocks: 1, align: [6, 26] },
      { size: 37, cap: 106, dataCW: 108, ecCW: 26, blocks: 1, align: [6, 30] },
      { size: 41, cap: 134, dataCW: 136, ecCW: 18, blocks: 2, align: [6, 34] }
    ];
    const FORMAT_L_MASK0 = 0x77c4;

    function encodeSVG(text) {
      const bytes = new TextEncoder().encode(text);
      let v = 1;
      while (v < VER.length && bytes.length > VER[v].cap) v++;
      if (v >= VER.length) return "";
      const info = VER[v];
      const bits = [];
      const push = (val, n) => { for (let i = n - 1; i >= 0; i--) bits.push((val >> i) & 1); };
      push(4, 4);
      push(bytes.length, 8);
      for (let i = 0; i < bytes.length; i++) push(bytes[i], 8);
      push(0, Math.min(4, info.dataCW * 8 - bits.length));
      while (bits.length % 8 !== 0) bits.push(0);
      const data = new Uint8Array(info.dataCW);
      for (let i = 0; i < bits.length / 8; i++) {
        let b = 0;
        for (let j = 0; j < 8; j++) b = (b << 1) | bits[i * 8 + j];
        data[i] = b;
      }
      for (let i = bits.length / 8, p = 0; i < info.dataCW; i++, p++) data[i] = p % 2 === 0 ? 0xec : 0x11;

      const blockSize = info.dataCW / info.blocks;
      const dBlocks = [], eBlocks = [];
      for (let b = 0; b < info.blocks; b++) {
        const sl = data.slice(b * blockSize, (b + 1) * blockSize);
        dBlocks.push(sl);
        eBlocks.push(rsEncode(sl, info.ecCW));
      }
      const stream = [];
      for (let i = 0; i < blockSize; i++) for (let b = 0; b < info.blocks; b++) stream.push(dBlocks[b][i]);
      for (let i = 0; i < info.ecCW; i++) for (let b = 0; b < info.blocks; b++) stream.push(eBlocks[b][i]);

      const n = info.size;
      const mat = Array.from({ length: n }, () => new Int8Array(n).fill(-1));
      const set = (r, c, val) => { if (r >= 0 && r < n && c >= 0 && c < n) mat[r][c] = val; };
      const finder = (r, c) => {
        for (let dr = -1; dr <= 7; dr++) {
          for (let dc = -1; dc <= 7; dc++) {
            const inside = dr >= 0 && dr <= 6 && dc >= 0 && dc <= 6;
            const on = inside && (dr === 0 || dr === 6 || dc === 0 || dc === 6 || (dr >= 2 && dr <= 4 && dc >= 2 && dc <= 4));
            set(r + dr, c + dc, on ? 1 : 0);
          }
        }
      };
      finder(0, 0); finder(0, n - 7); finder(n - 7, 0);
      for (let i = 8; i < n - 8; i++) {
        set(6, i, i % 2 === 0 ? 1 : 0);
        set(i, 6, i % 2 === 0 ? 1 : 0);
      }
      if (info.align.length) {
        const ar = info.align[info.align.length - 1];
        for (let dr = -2; dr <= 2; dr++) {
          for (let dc = -2; dc <= 2; dc++) {
            set(ar + dr, ar + dc, (Math.abs(dr) === 2 || Math.abs(dc) === 2 || (dr === 0 && dc === 0)) ? 1 : 0);
          }
        }
      }
      set(n - 8, 8, 1);
      for (let i = 0; i < 9; i++) { if (mat[8][i] === -1) mat[8][i] = 0; if (mat[i][8] === -1) mat[i][8] = 0; }
      for (let i = 0; i < 8; i++) { if (mat[8][n - 1 - i] === -1) mat[8][n - 1 - i] = 0; if (mat[n - 1 - i][8] === -1) mat[n - 1 - i][8] = 0; }

      let bitIdx = 0;
      const totalBits = stream.length * 8;
      let up = true;
      for (let c = n - 1; c > 0; c -= 2) {
        if (c === 6) c--;
        for (let k = 0; k < n; k++) {
          const r = up ? n - 1 - k : k;
          for (let dc = 0; dc < 2; dc++) {
            const cc = c - dc;
            if (mat[r][cc] !== -1) continue;
            const rawBit = bitIdx < totalBits ? ((stream[bitIdx >> 3] >> (7 - (bitIdx & 7))) & 1) : 0;
            bitIdx++;
            mat[r][cc] = rawBit ^ ((r + cc) % 2 === 0 ? 1 : 0);
          }
        }
        up = !up;
      }
      for (let i = 0; i < 15; i++) {
        const bit = (FORMAT_L_MASK0 >> i) & 1;
        if (i < 6) mat[i][8] = bit;
        else if (i < 8) mat[i + 1][8] = bit;
        else mat[n - 15 + i][8] = bit;
        if (i < 8) mat[8][n - 1 - i] = bit;
        else if (i < 9) mat[8][15 - i] = bit;
        else mat[8][14 - i] = bit;
      }
      let paths = "";
      for (let r = 0; r < n; r++) {
        for (let c = 0; c < n; c++) {
          if (mat[r][c] === 1) paths += `M${c + 1},${r + 1}h1v1h-1z`;
        }
      }
      const vb = n + 2;
      return `<svg viewBox="0 0 ${vb} ${vb}" xmlns="http://www.w3.org/2000/svg" shape-rendering="crispEdges"><rect width="${vb}" height="${vb}" fill="#fff"/><path d="${paths}" fill="#101615"/></svg>`;
    }
    return { encodeSVG };
  })();

  /* Unified Share Modal */
  function openShareModal(opts) {
    const { session, getExportBlob, exportExt, standaloneHTMLBuilder } = opts;
    const existing = document.querySelector(".modal-backdrop.share-modal");
    if (existing) existing.remove();

    let expiry = "24h";
    const WATCH_BASE = "https://choxie77.github.io/Choxieshoot/watch/";
    const pubInput = el("input", { class: "input", readonly: true, value: session.publicURL || "", placeholder: "Click Create public link to generate a temporary watch page" });
    const pubOpenBtn = el("button", {
      class: "btn btn-sm",
      text: "Open",
      disabled: !session.publicURL,
      onClick: () => { if (pubInput.value) window.open(pubInput.value, "_blank", "noopener"); }
    });
    const pubCopyBtn = el("button", { class: "btn btn-sm", text: "Copy", disabled: !session.publicURL, onClick: () => copyText(pubInput.value, "Public watch link copied") });
    const directCopyBtn = el("button", {
      class: "btn btn-ghost btn-sm",
      text: "Copy direct file URL",
      style: { display: session.publicDirectURL ? "inline-flex" : "none" },
      onClick: () => copyText(session.publicDirectURL, "Direct file URL copied")
    });
    const qrWrap = el("div", { class: "qr-svg-wrap" });
    const qrLabel = el("p", { class: "share-desc" });
    const qrBox = el("div", { class: "qr-box", style: { display: "none" } }, [qrWrap, qrLabel]);

    function showQR(url, caption, fallbackDirectURL) {
      let svg = QR.encodeSVG(url);
      if (!svg && fallbackDirectURL) {
        svg = QR.encodeSVG(`${WATCH_BASE}#u=${encodeURIComponent(fallbackDirectURL)}`);
      }
      if (svg) {
        qrWrap.innerHTML = svg;
        qrLabel.textContent = caption;
        qrBox.style.display = "flex";
      }
    }

    const expirySelect = el("select", { class: "select", style: { width: "92px" }, "aria-label": "Link expiry", onChange: (e) => { expiry = e.target.value; } }, [
      el("option", { value: "1h", text: "1 hour" }),
      el("option", { value: "12h", text: "12 hours" }),
      el("option", { value: "24h", text: "24 hours", selected: true }),
      el("option", { value: "72h", text: "72 hours" })
    ]);

    const uploadBtn = el("button", {
      class: "btn btn-primary",
      html: `${Icons.share}<span>Create public link</span>`,
      onClick: async () => {
        uploadBtn.disabled = true;
        uploadBtn.querySelector("span").textContent = "Uploading…";
        try {
          const blob = getExportBlob ? await getExportBlob() : null;
          const res = await API.sharePublic(session.id, blob, exportExt || (session.kind === "video" ? "mp4" : "png"), expiry);
          session.publicURL = res.url;
          session.publicDirectURL = res.directURL || "";
          session.publicExpiresAt = res.expiresAt;
          pubInput.value = res.url;
          pubOpenBtn.disabled = false;
          pubCopyBtn.disabled = false;
          directCopyBtn.style.display = session.publicDirectURL ? "inline-flex" : "none";
          await copyText(res.url, `Watch link copied (expires in ${res.expiresIn})`);
          showQR(res.url, `Scan to watch online on your phone. Hosted on ${res.provider}, expires in ${res.expiresIn}.`, res.directURL);
        } catch (err) {
          showToast(err.message || "Upload failed", true);
        } finally {
          uploadBtn.disabled = false;
          uploadBtn.querySelector("span").textContent = session.publicURL ? "Upload updated link" : "Create public link";
        }
      }
    });

    const lanURL = session.lanURL || session.localViewURL || "";
    const lanInput = el("input", { class: "input", readonly: true, value: lanURL });
    const lanCopyBtn = el("button", { class: "btn btn-sm", text: "Copy", onClick: () => copyText(lanURL, "Local link copied") });
    const lanQRBtn = el("button", { class: "btn btn-sm", text: "QR", onClick: () => showQR(lanURL, "Scan on a phone connected to the same Wi-Fi network. Nothing leaves your Mac.") });

    const backdrop = el("div", { class: "modal-backdrop share-modal", role: "dialog", "aria-modal": "true", "aria-label": "Share link" });
    const close = () => {
      backdrop.classList.remove("is-open");
      setTimeout(() => backdrop.remove(), 220);
    };
    backdrop.addEventListener("click", (e) => { if (e.target === backdrop) close(); });

    const blocks = [
      el("div", { class: "share-block" }, [
        el("div", { class: "section-head" }, [
          el("h3", { class: "section-title", text: "Public temporary watch page" }),
          expirySelect
        ]),
        el("p", { class: "share-desc", text: "Recipients stream and view right in their browser without downloading. Uploads only when you click below." }),
        el("div", { class: "share-row" }, [pubInput, pubOpenBtn, pubCopyBtn]),
        el("div", { class: "share-row", style: { alignItems: "center", justifyContent: "space-between", flexWrap: "wrap", gap: "8px" } }, [uploadBtn, directCopyBtn])
      ]),
      el("div", { class: "share-block" }, [
        el("div", { class: "section-head" }, [
          el("h3", { class: "section-title", text: "Local Wi-Fi watch page" })
        ]),
        el("p", {
          class: "share-desc",
          text: session.kind === "video"
            ? "Instant private watch link with chapters and transcript on your local Wi-Fi network."
            : "Instant private link to view and download on your local Wi-Fi network."
        }),
        el("div", { class: "share-row" }, [lanInput, lanCopyBtn, lanQRBtn])
      ]),
      qrBox
    ];

    if (standaloneHTMLBuilder) {
      blocks.push(
        el("div", { class: "share-block" }, [
          el("div", { class: "section-head" }, [
            el("h3", { class: "section-title", text: "Offline viewer file" }),
            el("button", {
              class: "btn btn-sm",
              html: `${Icons.download}<span>Download HTML</span>`,
              onClick: async () => {
                const html = await standaloneHTMLBuilder();
                const blob = new Blob([html], { type: "text/html" });
                triggerDownload(blob, `${(session.title || "choxieshoot").replace(/[^\w\-]+/g, "-")}.html`);
                showToast("Saved standalone HTML viewer");
              }
            })
          ]),
          el("p", { class: "share-desc", text: "Bundles your edited image inside a single shareable file with no expiry." })
        ])
      );
    }

    const card = el("div", { class: "modal-card" }, [
      el("div", { class: "modal-head" }, [
        el("h2", { class: "modal-title", text: "Share capture" }),
        el("button", { class: "btn btn-ghost btn-icon btn-sm", "aria-label": "Close", html: Icons.close, onClick: close })
      ]),
      ...blocks
    ]);
    backdrop.appendChild(card);
    document.body.appendChild(backdrop);
    requestAnimationFrame(() => backdrop.classList.add("is-open"));
    if (session.publicURL) showQR(session.publicURL, "Scan to watch online on your phone.", session.publicDirectURL);
    else if (lanURL) showQR(lanURL, "Scan on the same Wi-Fi network. Nothing leaves your Mac.");

    const onKey = (e) => { if (e.key === "Escape") { close(); window.removeEventListener("keydown", onKey); } };
    window.addEventListener("keydown", onKey);
  }

  async function copyText(text, successMsg) {
    if (!text) return;
    try {
      await navigator.clipboard.writeText(text);
      showToast(successMsg || "Copied");
    } catch {
      const ta = el("textarea", { style: { position: "fixed", opacity: "0" } });
      ta.value = text;
      document.body.appendChild(ta);
      ta.select();
      document.execCommand("copy");
      ta.remove();
      showToast(successMsg || "Copied");
    }
  }

  function triggerDownload(blob, filename) {
    const url = URL.createObjectURL(blob);
    const a = document.createElement("a");
    a.href = url;
    a.download = filename;
    document.body.appendChild(a);
    a.click();
    a.remove();
    setTimeout(() => URL.revokeObjectURL(url), 4000);
  }

  /* Slider helper with live accent fill progress, non-default reset dot, double-click reset & tabular readout */
  function createSliderRow(opts) {
    const { label, min, max, step, value, defaultValue, unit, onInput, onChange } = opts;
    const dv = defaultValue != null ? Number(defaultValue) : 0;
    const valNode = el("span", { class: "control-value", text: `${formatNum(value, step)}${unit || ""}` });
    const resetDot = el("button", {
      type: "button",
      class: "slider-reset-dot",
      "aria-label": `Reset ${label} to default`,
      "data-tip": `Reset to ${formatNum(dv, step)}${unit || ""}`,
      html: "↺",
      onClick: (e) => {
        e.stopPropagation();
        input.value = dv;
        syncPct(dv);
        valNode.textContent = `${formatNum(dv, step)}${unit || ""}`;
        if (onInput) onInput(dv);
        if (onChange) onChange(dv);
      }
    });
    const input = el("input", {
      class: "slider",
      type: "range",
      min, max, step: step || 1,
      value,
      "aria-label": label
    });
    const syncPct = (v) => {
      const lo = Number(min), hi = Number(max);
      const pct = hi > lo ? Math.max(0, Math.min(100, ((Number(v) - lo) / (hi - lo)) * 100)) : 0;
      const isBipolar = lo < 0 && hi > 0;
      const zeroPct = isBipolar ? ((0 - lo) / (hi - lo)) * 100 : 0;
      const fillStart = isBipolar ? Math.min(zeroPct, pct) : 0;
      const fillEnd = isBipolar ? Math.max(zeroPct, pct) : pct;
      input.style.setProperty("--pct", `${pct}%`);
      input.style.setProperty("--fill-start", `${fillStart}%`);
      input.style.setProperty("--fill-end", `${fillEnd}%`);
      resetDot.classList.toggle("is-dirty", Math.abs(Number(v) - dv) > 1e-4);
    };
    syncPct(value);
    input.addEventListener("input", () => {
      const v = Number(input.value);
      syncPct(v);
      valNode.textContent = `${formatNum(v, step)}${unit || ""}`;
      if (onInput) onInput(v);
    });
    input.addEventListener("change", () => {
      if (onChange) onChange(Number(input.value));
    });
    input.addEventListener("dblclick", () => {
      input.value = dv;
      syncPct(dv);
      valNode.textContent = `${formatNum(dv, step)}${unit || ""}`;
      if (onInput) onInput(dv);
      if (onChange) onChange(dv);
    });
    const row = el("div", { class: "control-row" }, [
      el("div", { class: "control-inline" }, [
        el("span", { class: "control-label", text: label }),
        el("span", { class: "slider-meta" }, [resetDot, valNode])
      ]),
      input
    ]);
    row.setValue = (v) => {
      input.value = v;
      syncPct(v);
      valNode.textContent = `${formatNum(v, step)}${unit || ""}`;
    };
    return row;
  }

  function formatNum(v, step) {
    const n = Number(v);
    if (step && step < 0.1) return n.toFixed(2);
    if (step && step < 1) return n.toFixed(1);
    return String(Math.round(n));
  }

  function createSwitchRow(label, checked, onToggle) {
    const btn = el("button", {
      type: "button",
      class: "switch",
      role: "switch",
      "aria-checked": checked ? "true" : "false",
      "aria-label": label,
      onClick: () => {
        const next = btn.getAttribute("aria-checked") !== "true";
        btn.setAttribute("aria-checked", next ? "true" : "false");
        if (onToggle) onToggle(next);
      }
    }, [el("span", { class: "switch-thumb" })]);
    const row = el("div", { class: "control-inline" }, [
      el("span", { class: "control-label", text: label }),
      btn
    ]);
    row.setChecked = (v) => btn.setAttribute("aria-checked", v ? "true" : "false");
    return row;
  }

  function createSegments(options, activeValue, onSelect) {
    const wrap = el("div", { class: "segments", role: "tablist" });
    const btns = options.map((opt) => {
      const b = el("button", {
        type: "button",
        class: opt.value === activeValue ? "seg-btn is-active" : "seg-btn",
        role: "tab",
        text: opt.label,
        onClick: () => {
          btns.forEach((x) => x.classList.remove("is-active"));
          b.classList.add("is-active");
          if (onSelect) onSelect(opt.value);
        }
      });
      wrap.appendChild(b);
      return b;
    });
    wrap.setValue = (val) => {
      options.forEach((opt, i) => btns[i].classList.toggle("is-active", opt.value === val));
    };
    return wrap;
  }

  function openShortcutsModal(mode) {
    const existing = document.querySelector(".modal-backdrop.shortcuts-modal");
    if (existing) { existing.remove(); return; }
    const items = mode === "video" ? [
      ["Command palette", "⌘K"], ["Save / Export", "⌘S"],
      ["Play / Pause", "Space"], ["Shuttle -2s / +2s", "J / L"],
      ["Pause", "K"], ["Frame step", "← / →"],
      ["Split at playhead", "S"], ["Add chapter", "M"],
      ["Remove / Restore", "Delete"], ["Trim In / Out", "I / O"],
      ["Undo / Redo", "⌘Z / ⇧⌘Z"], ["Show shortcuts", "?"]
    ] : [
      ["Command palette", "⌘K"], ["Save / Copy PNG", "⌘S / ⌘C"],
      ["Select / Move", "V"], ["Brush / Highlighter", "B / H"],
      ["Arrow / Rect / Ellipse", "A / R / E"], ["Text / Step / Callout", "T / N / C"],
      ["Magnifier Loupe", "M"], ["Redact / Spotlight", "P / S"],
      ["Crop / Eyedropper", "K / I"], ["Eraser", "X"],
      ["Pan canvas", "Space + Drag"], ["Duplicate layer", "⌥ + Drag"],
      ["Hold peek original", "\\"], ["Nudge layer", "Arrows / ⇧"],
      ["Zoom fit / 100%", "0 / 1"], ["Undo / Redo", "⌘Z / ⇧⌘Z"]
    ];
    const grid = el("div", { class: "shortcut-grid" }, items.map(([label, key]) =>
      el("div", { class: "shortcut-item" }, [
        el("span", { text: label }),
        el("kbd", { class: "shortcut-kbd", text: key })
      ])
    ));
    const backdrop = el("div", { class: "modal-backdrop shortcuts-modal", role: "dialog", "aria-modal": "true", "aria-label": "Keyboard shortcuts" });
    const close = () => { backdrop.classList.remove("is-open"); setTimeout(() => backdrop.remove(), 220); };
    backdrop.addEventListener("click", (e) => { if (e.target === backdrop) close(); });
    backdrop.appendChild(el("div", { class: "modal-card" }, [
      el("div", { class: "modal-head" }, [
        el("h2", { class: "modal-title", text: mode === "video" ? "Video Studio shortcuts" : "Photo Studio shortcuts" }),
        el("button", { class: "btn btn-ghost btn-icon btn-sm", "aria-label": "Close", html: Icons.close, onClick: close })
      ]),
      grid
    ]));
    document.body.appendChild(backdrop);
    requestAnimationFrame(() => backdrop.classList.add("is-open"));
    const onKey = (e) => { if (e.key === "Escape") { close(); window.removeEventListener("keydown", onKey); } };
    window.addEventListener("keydown", onKey);
  }

  /* Sliding active indicator pill (compositor transform + width, 160ms ease-out) */
  function syncSlidingIndicator(container, activeBtn) {
    if (!container || !activeBtn) return;
    const apply = () => {
      if (!activeBtn.isConnected || activeBtn.offsetWidth === 0) {
        container.classList.remove("has-indicator");
        return;
      }
      container.style.setProperty("--ind-x", `${activeBtn.offsetLeft}px`);
      container.style.setProperty("--ind-w", `${activeBtn.offsetWidth}px`);
      container.classList.add("has-indicator");
    };
    requestAnimationFrame(apply);
  }

  /* Hold-to-confirm destructive action (850ms linear fill, keyboard double-press fallback) */
  function attachHoldToConfirm(button, opts) {
    const durationMs = (opts && opts.durationMs) || 850;
    const onConfirm = (opts && opts.onConfirm) || (() => {});
    button.classList.add("hold-confirm");
    button.style.setProperty("--hold-dur", `${durationMs}ms`);
    let holdTimer = null;
    let completed = false;
    let armedKey = false;
    let armReset = null;

    const cancelHold = () => {
      clearTimeout(holdTimer);
      holdTimer = null;
      button.classList.remove("is-holding");
    };

    button.addEventListener("pointerdown", (e) => {
      if (e.button !== 0) return;
      e.preventDefault();
      e.stopPropagation();
      completed = false;
      button.classList.add("is-holding");
      holdTimer = setTimeout(() => {
        completed = true;
        button.classList.remove("is-holding");
        onConfirm();
      }, durationMs);
    });
    ["pointerup", "pointerleave", "pointercancel"].forEach((evt) => {
      button.addEventListener(evt, (e) => {
        if (holdTimer) e.stopPropagation();
        cancelHold();
      });
    });
    button.addEventListener("click", (e) => {
      e.preventDefault();
      e.stopPropagation();
      if (completed) { completed = false; return; }
      // Keyboard activation fallback (Enter/Space) uses 2-press arming.
      if (e.detail === 0) {
        if (!armedKey) {
          armedKey = true;
          button.classList.add("is-armed");
          showToast("Press Enter again to delete");
          clearTimeout(armReset);
          armReset = setTimeout(() => { armedKey = false; button.classList.remove("is-armed"); }, 2600);
          return;
        }
        armedKey = false;
        button.classList.remove("is-armed");
        onConfirm();
      } else {
        showToast("Hold to delete");
      }
    });
  }

  /* Instant Cmd+K Command Palette (0ms open/close — keyboard actions never animate) */
  let cmdkProvider = null;
  let cmdkOverlay = null;
  function closeCommandPalette() {
    if (cmdkOverlay) { cmdkOverlay.remove(); cmdkOverlay = null; }
  }
  function openCommandPalette() {
    if (cmdkOverlay) { closeCommandPalette(); return; }
    const all = (typeof cmdkProvider === "function" ? cmdkProvider() : []) || [];
    if (!all.length) return;

    const search = el("input", {
      type: "text",
      class: "cmdk-input",
      placeholder: "Type a command or jump to…",
      "aria-label": "Command palette search",
      autocomplete: "off",
      spellcheck: "false"
    });
    const listEl = el("div", { class: "cmdk-list", role: "listbox" });
    const backdrop = el("div", { class: "cmdk-backdrop", role: "dialog", "aria-modal": "true", "aria-label": "Command palette" });
    const card = el("div", { class: "cmdk-card" }, [
      el("div", { class: "cmdk-head" }, [
        el("span", { class: "cmdk-icon", html: Icons.search }),
        search,
        el("kbd", { class: "shortcut-kbd", text: "Esc" })
      ]),
      listEl
    ]);
    backdrop.appendChild(card);
    backdrop.addEventListener("mousedown", (e) => { if (e.target === backdrop) closeCommandPalette(); });

    let filtered = all.slice();
    let activeIdx = 0;

    function runItem(item) {
      closeCommandPalette();
      if (item && typeof item.run === "function") item.run();
    }

    function renderList() {
      const q = search.value.trim().toLowerCase();
      filtered = q
        ? all.filter((it) => (`${it.label} ${it.group || ""} ${it.keywords || ""}`).toLowerCase().includes(q))
        : all.slice();
      activeIdx = Math.max(0, Math.min(activeIdx, Math.max(0, filtered.length - 1)));
      listEl.innerHTML = "";
      if (!filtered.length) {
        listEl.appendChild(el("div", { class: "cmdk-empty", text: `No commands match “${search.value.trim()}”` }));
        return;
      }
      let lastGroup = null;
      filtered.forEach((it, idx) => {
        if (it.group && it.group !== lastGroup) {
          lastGroup = it.group;
          listEl.appendChild(el("div", { class: "cmdk-group-label", text: it.group }));
        }
        const row = el("button", {
          type: "button",
          role: "option",
          "aria-selected": idx === activeIdx ? "true" : "false",
          class: idx === activeIdx ? "cmdk-item is-active" : "cmdk-item",
          onPointerEnter: () => {
            if (activeIdx === idx) return;
            activeIdx = idx;
            listEl.querySelectorAll(".cmdk-item").forEach((n, i) => {
              n.classList.toggle("is-active", i === activeIdx);
              n.setAttribute("aria-selected", i === activeIdx ? "true" : "false");
            });
          },
          onClick: () => runItem(it)
        }, [
          it.icon ? el("span", { class: "cmdk-item-icon", html: it.icon }) : null,
          el("span", { class: "cmdk-item-label", text: it.label }),
          it.shortcut ? el("kbd", { class: "shortcut-kbd", text: it.shortcut }) : null
        ]);
        listEl.appendChild(row);
      });
      const activeNode = listEl.querySelector(".cmdk-item.is-active");
      if (activeNode) activeNode.scrollIntoView({ block: "nearest" });
    }

    search.addEventListener("input", () => { activeIdx = 0; renderList(); });
    search.addEventListener("keydown", (e) => {
      if (e.key === "ArrowDown") { e.preventDefault(); activeIdx = (activeIdx + 1) % Math.max(1, filtered.length); renderList(); }
      else if (e.key === "ArrowUp") { e.preventDefault(); activeIdx = (activeIdx - 1 + Math.max(1, filtered.length)) % Math.max(1, filtered.length); renderList(); }
      else if (e.key === "Enter") { e.preventDefault(); if (filtered[activeIdx]) runItem(filtered[activeIdx]); }
      else if (e.key === "Escape") { e.preventDefault(); closeCommandPalette(); }
    });

    document.body.appendChild(backdrop);
    cmdkOverlay = backdrop;
    renderList();
    search.focus({ preventScroll: true });
  }

  let cmdkListenerInstalled = false;
  function installCommandPalette(provider) {
    cmdkProvider = provider;
    if (cmdkListenerInstalled) return;
    cmdkListenerInstalled = true;
    window.addEventListener("keydown", (e) => {
      if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "k") {
        e.preventDefault();
        e.stopPropagation();
        openCommandPalette();
      }
    }, true);
  }

  /* Studio Complexity Mode: Simple (default) vs Advanced */
  function getComplexityMode() {
    const saved = localStorage.getItem("cs-studio-complexity");
    return saved === "advanced" ? "advanced" : "simple";
  }
  function setComplexityMode(mode) {
    const next = mode === "advanced" ? "advanced" : "simple";
    localStorage.setItem("cs-studio-complexity", next);
    return next;
  }
  function createComplexitySwitch(activeMode, onChange) {
    const current = activeMode === "advanced" ? "advanced" : "simple";
    const wrap = el("div", { class: "mode-switch", role: "tablist", "aria-label": "Editor complexity" });
    const btns = [
      { value: "simple", label: "Simple", tip: "Focused essentials" },
      { value: "advanced", label: "Advanced", tip: "Full pro controls" }
    ].map((opt) => {
      const b = el("button", {
        type: "button",
        role: "tab",
        "aria-selected": opt.value === current ? "true" : "false",
        class: opt.value === current ? "mode-switch-btn is-active" : "mode-switch-btn",
        "data-tip": opt.tip,
        text: opt.label,
        onClick: () => {
          const next = setComplexityMode(opt.value);
          wrap.setMode(next);
          if (onChange) onChange(next);
        }
      });
      wrap.appendChild(b);
      return b;
    });
    wrap.setMode = (val) => {
      const v = val === "advanced" ? "advanced" : "simple";
      ["simple", "advanced"].forEach((k, i) => {
        btns[i].classList.toggle("is-active", k === v);
        btns[i].setAttribute("aria-selected", k === v ? "true" : "false");
      });
      const activeIdx = v === "advanced" ? 1 : 0;
      syncSlidingIndicator(wrap, btns[activeIdx]);
    };
    requestAnimationFrame(() => syncSlidingIndicator(wrap, btns[current === "advanced" ? 1 : 0]));
    window.addEventListener("resize", () => {
      const activeBtn = wrap.querySelector(".mode-switch-btn.is-active");
      if (activeBtn) syncSlidingIndicator(wrap, activeBtn);
    });
    return wrap;
  }

  initTheme();
  window.CSStudio = {
    Icons, STUDIO_BACKDROPS, drawStudioBackdrop, extractDominantColors,
    el, formatTime, formatClock, showToast, installTooltips,
    toggleTheme, API, QR, openShareModal, openShortcutsModal, copyText, triggerDownload,
    createSliderRow, createSwitchRow, createSegments,
    getComplexityMode, setComplexityMode, createComplexitySwitch,
    syncSlidingIndicator, attachHoldToConfirm, installCommandPalette, openCommandPalette
  };
})();
