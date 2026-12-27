/* Choxieshoot Browser Studio — shared utilities, API client, QR encoder, and Share modal */
(function () {
  "use strict";

  const Icons = {
    aperture: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"/><path d="M14.31 8l5.74 9.94M9.69 8h11.48M7.38 12l5.74-9.94M9.69 16L3.95 6.06M14.31 16H2.83M16.62 12l-5.74 9.94"/></svg>',
    undo: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M3 7v6h6"/><path d="M21 17a9 9 0 0 0-9-9 9 9 0 0 0-6 2.3L3 13"/></svg>',
    redo: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M21 7v6h-6"/><path d="M3 17a9 9 0 0 1 9-9 9 9 0 0 1 6 2.3l3 2.7"/></svg>',
    share: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M4 12v8a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-8"/><polyline points="16 6 12 2 8 6"/><line x1="12" y1="2" x2="12" y2="15"/></svg>',
    download: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><polyline points="7 10 12 15 17 10"/><line x1="12" y1="15" x2="12" y2="3"/></svg>',
    copy: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><rect x="9" y="9" width="13" height="13" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/></svg>',
    sun: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.93 4.93l1.41 1.41M17.66 17.66l1.41 1.41M2 12h2M20 12h2M6.34 17.66l-1.41 1.41M19.07 4.93l-1.41 1.41"/></svg>',
    moon: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"/></svg>',
    close: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg>',
    play: '<svg width="16" height="16" viewBox="0 0 24 24" fill="currentColor"><polygon points="6 4 20 12 6 20 6 4"/></svg>',
    pause: '<svg width="16" height="16" viewBox="0 0 24 24" fill="currentColor"><rect x="6" y="4" width="4" height="16" rx="1"/><rect x="14" y="4" width="4" height="16" rx="1"/></svg>',
    scissors: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><circle cx="6" cy="6" r="3"/><circle cx="6" cy="18" r="3"/><line x1="20" y1="4" x2="8.12" y2="15.88"/><line x1="14.47" y1="14.48" x2="20" y2="20"/><line x1="8.12" y1="8.12" x2="12" y2="12"/></svg>',
    trash: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><polyline points="3 6 5 6 21 6"/><path d="M19 6l-1 14a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2L5 6"/><path d="M10 11v6M14 11v6"/></svg>',
    eye: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M1 12s4-8 11-8 11 8 11 8-4 8-11 8-11-8-11-8z"/><circle cx="12" cy="12" r="3"/></svg>',
    eyeOff: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M17.94 17.94A10.07 10.07 0 0 1 12 20c-7 0-11-8-11-8a18.45 18.45 0 0 1 5.06-5.94M9.9 4.24A9.12 9.12 0 0 1 12 4c7 0 11 8 11 8a18.5 18.5 0 0 1-2.16 3.19"/><line x1="1" y1="1" x2="23" y2="23"/></svg>',
    cursor: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M3 3l7.07 16.97 2.51-7.39 7.39-2.51L3 3z"/></svg>',
    brush: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M12 19l7-7 3 3-7 7-3-3z"/><path d="M18 13l-1.5-7.5L2 2l3.5 14.5L13 18l5-5z"/></svg>',
    highlighter: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M9 11l-6 6v3h9l3-3"/><path d="M22 12l-4.6 4.6a2 2 0 0 1-2.8 0l-5.2-5.2a2 2 0 0 1 0-2.8L14 4"/></svg>',
    arrow: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><line x1="5" y1="19" x2="19" y2="5"/><polyline points="10 5 19 5 19 14"/></svg>',
    rect: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="5" width="18" height="14" rx="2"/></svg>',
    ellipse: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75"><ellipse cx="12" cy="12" rx="9" ry="7"/></svg>',
    text: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><polyline points="4 7 4 4 20 4 20 7"/><line x1="9" y1="20" x2="15" y2="20"/><line x1="12" y1="4" x2="12" y2="20"/></svg>',
    step: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75"><circle cx="12" cy="12" r="9"/><path d="M12 8v8M10 10l2-2" stroke-linecap="round" stroke-linejoin="round"/></svg>',
    redact: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75"><rect x="3" y="3" width="18" height="18" rx="2"/><path d="M3 9h18M3 15h18M9 3v18M15 3v18"/></svg>',
    spotlight: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75"><rect x="3" y="3" width="18" height="18" rx="2" stroke-dasharray="3 3"/><circle cx="12" cy="12" r="4"/></svg>',
    crop: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M6.13 1L6 16a2 2 0 0 0 2 2h15"/><path d="M1 6.13L16 6a2 2 0 0 1 2 2v15"/></svg>',
    dropper: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M2 22l1-1h3l9-9"/><path d="M3 21v-3l9-9"/><path d="M15 6l3.4-3.4a2.1 2.1 0 1 1 3 3L18 9l.4.4a2.1 2.1 0 1 1-3 3l-3.8-3.8a2.1 2.1 0 1 1 3-3l.4.4z"/></svg>',
    eraser: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M20 20H7L3 16c-.6-.6-.6-1.5 0-2.1l10-10c.6-.6 1.5-.6 2.1 0l6 6c.6.6.6 1.5 0 2.1L13 20"/></svg>',
    split: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round"><line x1="12" y1="3" x2="12" y2="21"/><rect x="3" y="6" width="6" height="12" rx="1"/><rect x="15" y="6" width="6" height="12" rx="1"/></svg>',
    plus: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><line x1="12" y1="5" x2="12" y2="19"/><line x1="5" y1="12" x2="19" y2="12"/></svg>',
    minus: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><line x1="5" y1="12" x2="19" y2="12"/></svg>',
    up: '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="18 15 12 9 6 15"/></svg>',
    down: '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="6 9 12 15 18 9"/></svg>',
    link: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 0-7.07-7.07l-1.72 1.71"/><path d="M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71"/></svg>',
    frame: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="3" width="18" height="18" rx="2"/><circle cx="8.5" cy="8.5" r="1.5"/><path d="M21 15l-5-5L5 21"/></svg>',
    volume: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><polygon points="11 5 6 9 2 9 2 15 6 15 11 19 11 5"/><path d="M15.54 8.46a5 5 0 0 1 0 7.07"/></svg>',
    volumeOff: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><polygon points="11 5 6 9 2 9 2 15 6 15 11 19 11 5"/><line x1="23" y1="9" x2="17" y2="15"/><line x1="17" y1="9" x2="23" y2="15"/></svg>',
    mic: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M12 1a3 3 0 0 0-3 3v8a3 3 0 0 0 6 0V4a3 3 0 0 0-3-3z"/><path d="M19 10v2a7 7 0 0 1-14 0v-2"/><line x1="12" y1="19" x2="12" y2="23"/></svg>',
    check: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><polyline points="20 6 9 17 4 12"/></svg>',
    rotate: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M21 12a9 9 0 1 1-9-9c2.52 0 4.93 1 6.74 2.74L21 8"/><path d="M21 3v5h-5"/></svg>',
    flipH: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3v18M8 7l-5 5 5 5V7zM16 7l5 5-5 5V7z"/></svg>',
    flipV: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M3 12h18M7 8l5-5 5 5H7zM7 16l5 5 5-5H7z"/></svg>',
    save: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M19 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h11l5 5v11a2 2 0 0 1-2 2z"/><polyline points="17 21 17 13 7 13 7 21"/><polyline points="7 3 7 8 15 8"/></svg>',
    help: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"/><path d="M9.09 9a3 3 0 0 1 5.83 1c0 2-3 3-3 3"/><line x1="12" y1="17" x2="12.01" y2="17"/></svg>',
    repeat: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><polyline points="17 1 21 5 17 9"/><path d="M3 11V9a4 4 0 0 1 4-4h14"/><polyline points="7 23 3 19 7 15"/><path d="M21 13v2a4 4 0 0 1-4 4H3"/></svg>'
  };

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
    // Version table (ECC L, single block for v1..v5, 2 blocks for v6)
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
      // Reserve format cells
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
      // Write format info (ECC L, mask 0)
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
    const pubInput = el("input", { class: "input", readonly: true, value: session.publicURL || "", placeholder: "Click Create public link to generate an HTTPS link" });
    const pubCopyBtn = el("button", { class: "btn btn-sm", text: "Copy", disabled: !session.publicURL, onClick: () => copyText(pubInput.value, "Public link copied") });
    const qrWrap = el("div", { class: "qr-svg-wrap" });
    const qrLabel = el("p", { class: "share-desc" });
    const qrBox = el("div", { class: "qr-box", style: { display: "none" } }, [qrWrap, qrLabel]);

    function showQR(url, caption) {
      const svg = QR.encodeSVG(url);
      if (svg) {
        qrWrap.innerHTML = svg;
        qrLabel.textContent = caption;
        qrBox.style.display = "flex";
      }
    }

    const expirySelect = el("select", { class: "select", style: { width: "86px" }, "aria-label": "Link expiry", onChange: (e) => { expiry = e.target.value; } }, [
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
          session.publicExpiresAt = res.expiresAt;
          pubInput.value = res.url;
          pubCopyBtn.disabled = false;
          await copyText(res.url, `Public link copied (expires in ${res.expiresIn})`);
          showQR(res.url, `Scan to open on your phone. Hosted on ${res.provider}, expires in ${res.expiresIn}.`);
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
          el("h3", { class: "section-title", text: "Public link" }),
          expirySelect
        ]),
        el("p", { class: "share-desc", text: "Uploads only when you click the button below. Nothing is uploaded automatically." }),
        el("div", { class: "share-row" }, [pubInput, pubCopyBtn]),
        uploadBtn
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
    if (session.publicURL) showQR(session.publicURL, "Public link QR code.");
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

  /* Slider helper with double-click reset & tabular readout */
  function createSliderRow(opts) {
    const { label, min, max, step, value, defaultValue, unit, onInput, onChange } = opts;
    const valNode = el("span", { class: "control-value", text: `${formatNum(value, step)}${unit || ""}` });
    const input = el("input", {
      class: "slider",
      type: "range",
      min, max, step: step || 1,
      value,
      "aria-label": label
    });
    input.addEventListener("input", () => {
      const v = Number(input.value);
      valNode.textContent = `${formatNum(v, step)}${unit || ""}`;
      if (onInput) onInput(v);
    });
    input.addEventListener("change", () => {
      if (onChange) onChange(Number(input.value));
    });
    input.addEventListener("dblclick", () => {
      const dv = defaultValue != null ? defaultValue : 0;
      input.value = dv;
      valNode.textContent = `${formatNum(dv, step)}${unit || ""}`;
      if (onInput) onInput(dv);
      if (onChange) onChange(dv);
    });
    const row = el("div", { class: "control-row" }, [
      el("div", { class: "control-inline" }, [
        el("span", { class: "control-label", text: label }),
        valNode
      ]),
      input
    ]);
    row.setValue = (v) => {
      input.value = v;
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
      ["Play / Pause", "Space"], ["Shuttle -2s / +2s", "J / L"],
      ["Pause", "K"], ["Frame step", "← / →"],
      ["Split at playhead", "S"], ["Remove / Restore", "Delete"],
      ["Trim In / Out", "I / O"], ["Undo / Redo", "⌘Z / ⇧⌘Z"],
      ["Show shortcuts", "?"]
    ] : [
      ["Select / Move", "V"], ["Brush / Highlighter", "B / H"],
      ["Arrow / Rect / Ellipse", "A / R / E"], ["Text / Step", "T / N"],
      ["Redact / Spotlight", "P / S"], ["Crop / Eyedropper", "K / I"],
      ["Eraser", "X"], ["Before / After", "\\"],
      ["Nudge layer", "Arrows / ⇧"], ["Zoom to fit / 100%", "0 / 1"],
      ["Undo / Redo", "⌘Z / ⇧⌘Z"], ["Show shortcuts", "?"]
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

  initTheme();
  window.CSStudio = {
    Icons, el, formatTime, formatClock, showToast, installTooltips,
    toggleTheme, API, QR, openShareModal, openShortcutsModal, copyText, triggerDownload,
    createSliderRow, createSwitchRow, createSegments
  };
})();
