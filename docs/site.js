(function () {
  const root = document.documentElement;
  root.classList.add("js");
  const reducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)");

  const DOWNLOAD_PKG = "https://github.com/Choxie77/Choxieshoot/releases/latest/download/Choxieshoot.pkg";
  const DOWNLOAD_DMG = "https://github.com/Choxie77/Choxieshoot/releases/latest/download/Choxieshoot.dmg";
  const GITHUB_URL = "https://github.com/Choxie77/Choxieshoot";

  const INSTALL_COMMANDS = {
    terminal: "curl -fsSL https://raw.githubusercontent.com/Choxie77/Choxieshoot/main/install.sh | bash",
    homebrew: "brew tap choxie77/choxieshoot https://github.com/Choxie77/Choxieshoot\nbrew install --cask --no-quarantine choxieshoot",
    source: "git clone --depth 1 https://github.com/Choxie77/Choxieshoot.git\ncd Choxieshoot\n./build.sh --install"
  };

  /* ---------- Utilities ---------- */

  async function copyText(text, btn, doneLabel) {
    try {
      await navigator.clipboard.writeText(text);
    } catch {
      const ta = document.createElement("textarea");
      ta.value = text;
      ta.style.position = "fixed";
      ta.style.opacity = "0";
      document.body.appendChild(ta);
      ta.select();
      document.execCommand("copy");
      ta.remove();
    }
    if (btn) {
      const prev = btn.dataset.origLabel || btn.textContent;
      btn.dataset.origLabel = prev;
      btn.textContent = doneLabel || "Copied";
      clearTimeout(btn._copyTimer);
      btn._copyTimer = setTimeout(() => { btn.textContent = prev; }, 1500);
    }
  }

  /* ---------- Sliding Segmented Controls ---------- */

  const segGroups = Array.from(document.querySelectorAll(".seg"));

  function updateSegIndicator(seg, immediate) {
    const indicator = seg.querySelector(".seg-indicator");
    const active = seg.querySelector('.seg-btn[aria-selected="true"]');
    if (!indicator || !active) return;
    const prevDuration = indicator.style.transitionDuration;
    if (immediate) indicator.style.transitionDuration = "0ms";
    const left = Math.max(0, active.offsetLeft - 4);
    const width = seg.clientWidth - 8;
    const right = Math.max(0, width - (left + active.offsetWidth));
    indicator.style.clipPath = `inset(0 ${right}px 0 ${left}px round 8px)`;
    if (immediate) {
      indicator.getBoundingClientRect();
      indicator.style.transitionDuration = prevDuration;
    }
  }

  function refreshAllSegs(immediate) {
    segGroups.forEach((seg) => updateSegIndicator(seg, immediate));
  }

  function selectSegButton(seg, btn) {
    seg.querySelectorAll(".seg-btn").forEach((b) => {
      b.setAttribute("aria-selected", b === btn ? "true" : "false");
    });
    updateSegIndicator(seg, false);
  }

  window.addEventListener("resize", () => refreshAllSegs(true));
  if (document.fonts && document.fonts.ready) {
    document.fonts.ready.then(() => refreshAllSegs(true));
  }

  /* ---------- Pointer-tracked Specular Rim Highlights ---------- */

  document.querySelectorAll("[data-specular]").forEach((el) => {
    el.addEventListener("pointermove", (e) => {
      const r = el.getBoundingClientRect();
      el.style.setProperty("--mx", `${e.clientX - r.left}px`);
      el.style.setProperty("--my", `${e.clientY - r.top}px`);
      el.style.setProperty("--spec-op", "1");
    });
    el.addEventListener("pointerleave", () => {
      el.style.setProperty("--spec-op", "0");
    });
  });

  /* ---------- Optical Sensor Dot-Grid Canvas ---------- */

  const dotCanvas = document.getElementById("dot-grid");
  const dotCtx = dotCanvas ? dotCanvas.getContext("2d") : null;
  let dotW = 0;
  let dotH = 0;
  const dotSpacing = 28;
  let dotMouseX = -9999;
  let dotMouseY = -9999;
  let dotVisible = true;
  let dotRaf = 0;

  function readDotColors() {
    const cs = getComputedStyle(root);
    return {
      base: cs.getPropertyValue("--dot-base").trim() || "rgba(210,232,227,0.14)",
      active: cs.getPropertyValue("--dot-active").trim() || "rgba(32,203,179,0.9)"
    };
  }

  function sizeDotCanvas() {
    if (!dotCanvas || !dotCtx) return;
    const rect = dotCanvas.parentElement.getBoundingClientRect();
    const dpr = Math.min(2, window.devicePixelRatio || 1);
    dotW = rect.width;
    dotH = rect.height;
    dotCanvas.width = Math.max(1, Math.round(dotW * dpr));
    dotCanvas.height = Math.max(1, Math.round(dotH * dpr));
    dotCtx.setTransform(dpr, 0, 0, dpr, 0, 0);
    drawDotGrid();
  }

  function drawDotGrid() {
    dotRaf = 0;
    if (!dotCtx || dotW === 0 || dotH === 0) return;
    dotCtx.clearRect(0, 0, dotW, dotH);
    const { base, active } = readDotColors();
    const radius = 155;
    const cols = Math.ceil(dotW / dotSpacing);
    const rows = Math.ceil(dotH / dotSpacing);

    for (let r = 0; r <= rows; r++) {
      const y = r * dotSpacing + 14;
      for (let c = 0; c <= cols; c++) {
        const x = c * dotSpacing + 14;
        const dx = x - dotMouseX;
        const dy = y - dotMouseY;
        const dist = Math.hypot(dx, dy);
        if (dist < radius && !reducedMotion.matches) {
          const t = 1 - dist / radius;
          const pull = t * t * 3.5;
          const ang = Math.atan2(dy, dx);
          dotCtx.fillStyle = active;
          dotCtx.globalAlpha = 0.25 + t * 0.72;
          dotCtx.beginPath();
          dotCtx.arc(x + Math.cos(ang) * pull, y + Math.sin(ang) * pull, 1.3 + t * 1.4, 0, Math.PI * 2);
          dotCtx.fill();
        } else {
          dotCtx.fillStyle = base;
          dotCtx.globalAlpha = 1;
          dotCtx.beginPath();
          dotCtx.arc(x, y, 1.15, 0, Math.PI * 2);
          dotCtx.fill();
        }
      }
    }
    dotCtx.globalAlpha = 1;
  }

  function scheduleDotDraw() {
    if (!dotVisible || dotRaf) return;
    dotRaf = requestAnimationFrame(drawDotGrid);
  }

  if (dotCanvas) {
    const heroEl = dotCanvas.parentElement;
    heroEl.addEventListener("pointermove", (e) => {
      if (reducedMotion.matches) return;
      const r = heroEl.getBoundingClientRect();
      dotMouseX = e.clientX - r.left;
      dotMouseY = e.clientY - r.top;
      scheduleDotDraw();
    });
    heroEl.addEventListener("pointerleave", () => {
      dotMouseX = -9999;
      dotMouseY = -9999;
      scheduleDotDraw();
    });
    if ("IntersectionObserver" in window) {
      new IntersectionObserver((entries) => {
        dotVisible = entries[0].isIntersecting;
        if (dotVisible) scheduleDotDraw();
      }).observe(heroEl);
    }
    window.addEventListener("resize", sizeDotCanvas);
    sizeDotCanvas();
  }

  /* ---------- Theme Toggle ---------- */

  const themeToggle = document.getElementById("theme-toggle");
  const iconSun = themeToggle.querySelector(".icon-sun");
  const iconMoon = themeToggle.querySelector(".icon-moon");

  function syncThemeUI() {
    const isLight = root.getAttribute("data-theme") === "light";
    iconSun.hidden = isLight;
    iconMoon.hidden = !isLight;
    themeToggle.setAttribute("aria-label", isLight ? "Switch to dark theme" : "Switch to light theme");
  }

  function setTheme(nextTheme) {
    root.classList.add("theme-switching");
    if (nextTheme === "light") root.setAttribute("data-theme", "light");
    else root.removeAttribute("data-theme");
    try { localStorage.setItem("cs-site-theme", nextTheme); } catch {}
    syncThemeUI();
    scheduleDotDraw();
    requestAnimationFrame(() => requestAnimationFrame(() => {
      root.classList.remove("theme-switching");
    }));
  }

  try {
    if (localStorage.getItem("cs-site-theme") === "light") root.setAttribute("data-theme", "light");
  } catch {}
  syncThemeUI();

  themeToggle.addEventListener("click", () => {
    setTheme(root.getAttribute("data-theme") === "light" ? "dark" : "light");
  });

  /* ---------- Mobile Nav ---------- */

  const menuToggle = document.getElementById("menu-toggle");
  const mobileNav = document.getElementById("mobile-nav");
  menuToggle.addEventListener("click", () => {
    const open = mobileNav.hidden;
    mobileNav.hidden = !open;
    menuToggle.setAttribute("aria-expanded", String(open));
  });
  mobileNav.querySelectorAll("a").forEach((link) => {
    link.addEventListener("click", () => {
      mobileNav.hidden = true;
      menuToggle.setAttribute("aria-expanded", "false");
    });
  });

  /* ---------- Chapter 1: Hero 3D Viewfinder ---------- */

  const viewfinder = document.getElementById("viewfinder");
  const vfGlare = document.getElementById("vf-glare");
  const vfStage = document.getElementById("vf-stage");
  const vfImg = document.getElementById("vf-img");
  const vfStatus = document.getElementById("vf-status");
  const vfChH = document.getElementById("vf-ch-h");
  const vfChV = document.getElementById("vf-ch-v");
  const vfReticle = document.getElementById("vf-reticle");
  const vfDim = document.getElementById("vf-dim");
  const vfToolbar = document.getElementById("vf-toolbar");
  const vfCopyBtn = document.getElementById("vf-copy-btn");
  const vfResetBtn = document.getElementById("vf-reset-btn");
  const vfMasks = {
    top: document.getElementById("vf-mask-top"),
    bottom: document.getElementById("vf-mask-bottom"),
    left: document.getElementById("vf-mask-left"),
    right: document.getElementById("vf-mask-right")
  };

  let currentMode = "photo";
  let dragStart = null;
  let selectionRect = null;

  function updateHeroScrollTilt() {
    if (reducedMotion.matches || window.innerWidth <= 960 || selectionRect || dragStart) {
      viewfinder.style.setProperty("--scroll-tilt", "0deg");
      viewfinder.style.setProperty("--scroll-scale", "1");
      return;
    }
    const progress = Math.max(0, Math.min(1, window.scrollY / 360));
    viewfinder.style.setProperty("--scroll-tilt", `${(6.5 * (1 - progress)).toFixed(2)}deg`);
    viewfinder.style.setProperty("--scroll-scale", (0.97 + 0.03 * progress).toFixed(3));
  }

  let scrollTick = false;
  window.addEventListener("scroll", () => {
    if (scrollTick) return;
    scrollTick = true;
    requestAnimationFrame(() => { updateHeroScrollTilt(); scrollTick = false; });
  }, { passive: true });
  updateHeroScrollTilt();

  viewfinder.addEventListener("pointermove", (e) => {
    if (reducedMotion.matches || window.innerWidth <= 960) return;
    const r = viewfinder.getBoundingClientRect();
    const nx = (e.clientX - r.left) / r.width - 0.5;
    const ny = (e.clientY - r.top) / r.height - 0.5;
    vfGlare.style.setProperty("--gx", `${e.clientX - r.left}px`);
    vfGlare.style.setProperty("--gy", `${e.clientY - r.top}px`);
    vfGlare.style.setProperty("--glare-op", "1");
    if (e.target.closest("#vf-stage") || selectionRect || dragStart) {
      viewfinder.style.setProperty("--ptr-ry", "0deg");
      return;
    }
    viewfinder.style.setProperty("--ptr-ry", `${(nx * 5).toFixed(2)}deg`);
    viewfinder.style.setProperty("--scroll-tilt", `${(-ny * 4).toFixed(2)}deg`);
  });

  viewfinder.addEventListener("pointerleave", () => {
    vfGlare.style.setProperty("--glare-op", "0");
    viewfinder.style.setProperty("--ptr-ry", "0deg");
    updateHeroScrollTilt();
  });

  function setMode(mode) {
    currentMode = mode === "video" ? "video" : "photo";
    if (currentMode === "video") {
      root.setAttribute("data-mode", "video");
      vfImg.src = "video.png";
      vfImg.alt = "Choxieshoot native video editor showing filmstrip timeline and crop controls";
    } else {
      root.removeAttribute("data-mode");
      vfImg.src = "editor.png";
      vfImg.alt = "Choxieshoot native screenshot editor showing an annotated analytics window";
    }
    const modeSeg = document.querySelector('[data-seg="mode"]');
    const modeBtn = modeSeg.querySelector(`[data-mode-choice="${currentMode}"]`);
    if (modeBtn) selectSegButton(modeSeg, modeBtn);
    setStudioMode(currentMode);
    clearSelection();
    scheduleDotDraw();
  }

  document.querySelectorAll("[data-mode-choice]").forEach((btn) => {
    btn.addEventListener("click", () => setMode(btn.dataset.modeChoice));
  });

  function clearSelection() {
    selectionRect = null;
    dragStart = null;
    vfStage.classList.remove("has-selection", "is-dragging");
    viewfinder.classList.remove("is-flat");
    vfReticle.hidden = true;
    vfDim.hidden = true;
    vfToolbar.hidden = true;
    Object.values(vfMasks).forEach((m) => { m.hidden = true; });
    vfStatus.textContent = "Drag on frame";
    updateHeroScrollTilt();
  }

  function renderSelection(rect) {
    const w = vfStage.clientWidth;
    const h = vfStage.clientHeight;
    if (!rect || w === 0 || h === 0) return;

    viewfinder.classList.add("is-flat");
    const x1 = Math.max(0, Math.min(w, rect.x));
    const y1 = Math.max(0, Math.min(h, rect.y));
    const rw = Math.max(0, Math.min(w - x1, rect.w));
    const rh = Math.max(0, Math.min(h - y1, rect.h));

    vfStage.classList.add("has-selection");
    vfMasks.top.hidden = false; vfMasks.top.style.height = `${y1}px`;
    vfMasks.bottom.hidden = false; vfMasks.bottom.style.height = `${Math.max(0, h - (y1 + rh))}px`;
    vfMasks.left.hidden = false; vfMasks.left.style.top = `${y1}px`; vfMasks.left.style.height = `${rh}px`; vfMasks.left.style.width = `${x1}px`;
    vfMasks.right.hidden = false; vfMasks.right.style.top = `${y1}px`; vfMasks.right.style.height = `${rh}px`; vfMasks.right.style.width = `${Math.max(0, w - (x1 + rw))}px`;

    vfReticle.hidden = false;
    vfReticle.style.transform = `translate3d(${x1}px, ${y1}px, 0)`;
    vfReticle.style.width = `${rw}px`;
    vfReticle.style.height = `${rh}px`;

    const realScaleX = (currentMode === "video" ? 1936 : 2496) / w;
    const realScaleY = (currentMode === "video" ? 1456 : 1700) / h;
    const pxW = Math.round(rw * realScaleX);
    const pxH = Math.round(rh * realScaleY);
    vfDim.hidden = false;
    vfDim.textContent = `${pxW} × ${pxH}`;
    vfDim.style.transform = `translate3d(${Math.min(w - 96, Math.max(8, x1))}px, ${y1 > 28 ? y1 - 26 : y1 + 8}px, 0)`;
    vfStatus.textContent = `${pxW} × ${pxH} px`;

    if (!dragStart) {
      vfToolbar.hidden = false;
      const tbW = vfToolbar.offsetWidth || 132;
      const tbH = vfToolbar.offsetHeight || 38;
      const tbX = Math.max(8, Math.min(w - tbW - 8, x1 + rw - tbW));
      const tbY = y1 + rh + tbH + 12 < h ? y1 + rh + 8 : Math.max(8, y1 - tbH - 8);
      vfToolbar.style.transform = `translate3d(${tbX}px, ${tbY}px, 0)`;
    } else {
      vfToolbar.hidden = true;
    }
  }

  function stagePoint(e) {
    const r = vfStage.getBoundingClientRect();
    return {
      x: Math.max(0, Math.min(r.width, e.clientX - r.left)),
      y: Math.max(0, Math.min(r.height, e.clientY - r.top))
    };
  }

  vfStage.addEventListener("pointerenter", () => vfStage.classList.add("is-hovering"));
  vfStage.addEventListener("pointerleave", () => vfStage.classList.remove("is-hovering"));
  vfStage.addEventListener("pointermove", (e) => {
    const p = stagePoint(e);
    vfChH.style.transform = `translateY(${p.y}px)`;
    vfChV.style.transform = `translateX(${p.x}px)`;
    if (!dragStart) return;
    selectionRect = {
      x: Math.min(dragStart.x, p.x),
      y: Math.min(dragStart.y, p.y),
      w: Math.abs(p.x - dragStart.x),
      h: Math.abs(p.y - dragStart.y)
    };
    renderSelection(selectionRect);
  });

  vfStage.addEventListener("pointerdown", (e) => {
    if (e.target.closest(".vf-toolbar") || e.button !== 0) return;
    viewfinder.classList.add("is-flat");
    dragStart = stagePoint(e);
    vfStage.classList.add("is-dragging");
    vfStage.setPointerCapture(e.pointerId);
    selectionRect = { x: dragStart.x, y: dragStart.y, w: 0, h: 0 };
  });

  vfStage.addEventListener("pointerup", (e) => {
    if (!dragStart) return;
    const p = stagePoint(e);
    const w = Math.abs(p.x - dragStart.x);
    const h = Math.abs(p.y - dragStart.y);
    const finalRect = { x: Math.min(dragStart.x, p.x), y: Math.min(dragStart.y, p.y), w, h };
    dragStart = null;
    vfStage.classList.remove("is-dragging");
    if (vfStage.hasPointerCapture(e.pointerId)) vfStage.releasePointerCapture(e.pointerId);
    if (w < 24 || h < 24) { clearSelection(); return; }
    selectionRect = finalRect;
    renderSelection(selectionRect);
  });

  vfResetBtn.addEventListener("click", clearSelection);
  vfCopyBtn.addEventListener("click", () => copyText(vfStatus.textContent, vfCopyBtn, "Copied"));
  window.addEventListener("resize", () => { if (selectionRect) clearSelection(); updateHeroScrollTilt(); });

  /* ---------- Chapter 2: Live Quick Text -> Clipboard History ---------- */

  const ocrCanvas = document.getElementById("ocr-canvas");
  let scanMode = "lines";

  ocrCanvas.querySelectorAll(".ocr-line").forEach((line) => {
    const raw = line.dataset.text || line.textContent;
    const parts = raw.split(/(\s+)/);
    line.replaceChildren();
    parts.forEach((part) => {
      if (/^\s+$/.test(part)) {
        line.appendChild(document.createTextNode(part));
      } else if (part) {
        const w = document.createElement("span");
        w.className = "ocr-word";
        w.textContent = part;
        w.dataset.word = part.replace(/[,.;:]+$/, "") || part;
        line.appendChild(w);
      }
    });
  });

  function setScanMode(mode) {
    scanMode = mode === "words" ? "words" : "lines";
    ocrCanvas.setAttribute("data-scan-mode", scanMode);
    const seg = document.querySelector('[data-seg="ocr"]');
    const btn = seg.querySelector(`[data-ocr-mode="${scanMode}"]`);
    if (btn) selectSegButton(seg, btn);
  }

  document.querySelectorAll("[data-ocr-mode]").forEach((btn) => {
    btn.addEventListener("click", () => setScanMode(btn.dataset.ocrMode));
  });

  ocrCanvas.addEventListener("keydown", (e) => {
    if (e.key === "Tab") {
      e.preventDefault();
      setScanMode(scanMode === "lines" ? "words" : "lines");
    }
  });

  ocrCanvas.addEventListener("click", (e) => {
    const targetEl = scanMode === "words" ? e.target.closest(".ocr-word") : e.target.closest(".ocr-line");
    const value = scanMode === "words" ? targetEl?.dataset.word : targetEl?.dataset.text;
    if (!targetEl || !value) return;
    targetEl.classList.add("is-flash");
    setTimeout(() => targetEl.classList.remove("is-flash"), 280);
    copyText(value);
    const isHex = /^#[0-9a-fA-F]{6}$/.test(value.trim());
    pushClipboardEntry({
      type: isHex ? "color" : "text",
      value: value.trim(),
      meta: isHex ? "Color swatch" : `Copied (${scanMode})`
    });
  });

  const clipList = document.getElementById("clip-list");
  const clipCount = document.getElementById("clip-count");
  const clipSearch = document.getElementById("clip-search-input");
  let clipFilter = "all";
  let nextClipId = 10;

  let clipEntries = [
    { id: 1, type: "image", value: "Harbor Analytics capture", meta: "2496 × 1700 PNG", thumb: "editor.png", pinned: true },
    { id: 2, type: "color", value: "#20CBB3", meta: "Seafoam Mint", pinned: false },
    { id: 3, type: "color", value: "#FF6B4A", meta: "Ember Coral", pinned: false },
    { id: 4, type: "text", value: "curl -fsSL https://raw.githubusercontent.com/Choxie77/Choxieshoot/main/install.sh | bash", meta: "Terminal snippet", pinned: false }
  ];

  function pushClipboardEntry(entry) {
    const clean = { id: nextClipId++, pinned: false, isNew: true, ...entry };
    clipEntries = [clean, ...clipEntries.filter((i) => i.value !== clean.value)].slice(0, 8);
    renderClipboard();
    setTimeout(() => { clean.isNew = false; renderClipboard(); }, 1200);
  }

  function renderClipboard() {
    const q = clipSearch.value.trim().toLowerCase();
    const visible = clipEntries
      .slice()
      .sort((a, b) => Number(b.pinned) - Number(a.pinned))
      .filter((item) => clipFilter === "all" || item.type === clipFilter)
      .filter((item) => !q || `${item.value} ${item.meta}`.toLowerCase().includes(q));

    clipCount.textContent = `${clipEntries.length} items`;
    clipList.replaceChildren();

    if (!visible.length) {
      const empty = document.createElement("div");
      empty.className = "cmd-empty";
      empty.textContent = "No matching entries.";
      clipList.appendChild(empty);
      return;
    }

    visible.forEach((item) => {
      const row = document.createElement("div");
      row.className = item.isNew ? "clip-item is-new" : "clip-item";

      const main = document.createElement("button");
      main.type = "button";
      main.className = "clip-main";
      main.addEventListener("click", () => {
        copyText(item.value);
        const metaEl = main.querySelector(".clip-meta");
        if (metaEl) {
          const orig = item.meta;
          metaEl.textContent = "Copied";
          setTimeout(() => { metaEl.textContent = orig; }, 1200);
        }
      });

      if (item.type === "color") {
        const sw = document.createElement("span");
        sw.className = "clip-swatch";
        sw.style.backgroundColor = item.value;
        main.appendChild(sw);
      } else if (item.type === "image" && item.thumb) {
        const im = document.createElement("img");
        im.className = "clip-thumb";
        im.src = item.thumb;
        im.alt = item.value;
        main.appendChild(im);
      }

      const txt = document.createElement("span");
      txt.className = "clip-copy-text";
      const st = document.createElement("strong");
      st.textContent = item.value;
      const meta = document.createElement("span");
      meta.className = "clip-meta";
      meta.textContent = item.meta;
      txt.append(st, meta);
      main.appendChild(txt);

      const pinBtn = document.createElement("button");
      pinBtn.type = "button";
      pinBtn.className = "clip-pin";
      pinBtn.setAttribute("aria-pressed", String(Boolean(item.pinned)));
      pinBtn.setAttribute("aria-label", item.pinned ? "Unpin item" : "Pin item");
      pinBtn.textContent = item.pinned ? "★" : "☆";
      pinBtn.addEventListener("click", () => {
        item.pinned = !item.pinned;
        renderClipboard();
      });

      row.append(main, pinBtn);
      clipList.appendChild(row);
    });
  }

  clipSearch.addEventListener("input", renderClipboard);
  document.querySelectorAll("[data-clip-filter]").forEach((btn) => {
    btn.addEventListener("click", () => {
      clipFilter = btn.dataset.clipFilter;
      document.querySelectorAll("[data-clip-filter]").forEach((b) => {
        b.setAttribute("aria-pressed", String(b === btn));
      });
      renderClipboard();
    });
  });
  renderClipboard();

  /* ---------- Chapter 3: Full-Width Browser Studio Split ---------- */

  const compareFrame = document.getElementById("compare-frame");
  const compareBefore = document.getElementById("compare-before");
  const compareAfter = document.getElementById("compare-after");
  const compareAfterWrap = document.getElementById("compare-after-wrap");
  const compareHandle = document.getElementById("compare-handle");
  const compareLabelAfter = document.getElementById("compare-label-after");
  let splitPct = 48;
  let scrubbing = false;

  function applySplit(pct) {
    splitPct = Math.max(5, Math.min(95, pct));
    const x = (splitPct / 100) * compareFrame.clientWidth;
    compareAfterWrap.style.clipPath = `inset(0 0 0 ${splitPct}%)`;
    compareHandle.style.transform = `translateX(${x}px)`;
    compareHandle.setAttribute("aria-valuenow", String(Math.round(splitPct)));
  }

  function setStudioMode(mode) {
    const isVideo = mode === "video";
    compareBefore.src = isVideo ? "video.png" : "editor.png";
    compareAfter.src = isVideo ? "studio-video.png" : "studio-photo.png";
    compareLabelAfter.textContent = isVideo ? "Video Studio" : "Photo Studio";
    const seg = document.querySelector('[data-seg="studio"]');
    const btn = seg.querySelector(`[data-studio-choice="${isVideo ? "video" : "photo"}"]`);
    if (btn) selectSegButton(seg, btn);
  }

  document.querySelectorAll("[data-studio-choice]").forEach((btn) => {
    btn.addEventListener("click", () => setStudioMode(btn.dataset.studioChoice));
  });

  compareFrame.addEventListener("pointerdown", (e) => {
    if (e.button !== 0) return;
    scrubbing = true;
    compareFrame.setPointerCapture(e.pointerId);
    const r = compareFrame.getBoundingClientRect();
    applySplit(((e.clientX - r.left) / r.width) * 100);
  });
  compareFrame.addEventListener("pointermove", (e) => {
    if (!scrubbing) return;
    const r = compareFrame.getBoundingClientRect();
    applySplit(((e.clientX - r.left) / r.width) * 100);
  });
  compareFrame.addEventListener("pointerup", (e) => {
    scrubbing = false;
    if (compareFrame.hasPointerCapture(e.pointerId)) compareFrame.releasePointerCapture(e.pointerId);
  });
  compareHandle.addEventListener("keydown", (e) => {
    const step = e.shiftKey ? 10 : 4;
    if (e.key === "ArrowLeft") { e.preventDefault(); applySplit(splitPct - step); }
    else if (e.key === "ArrowRight") { e.preventDefault(); applySplit(splitPct + step); }
    else if (e.key === "Home") { e.preventDefault(); applySplit(5); }
    else if (e.key === "End") { e.preventDefault(); applySplit(95); }
  });
  window.addEventListener("resize", () => applySplit(splitPct));
  applySplit(splitPct);

  /* ---------- Chapter 4: 4-Panel 3D Native Accordion ---------- */

  const accPanels = Array.from(document.querySelectorAll(".acc-panel"));

  function setAccActive(idx) {
    accPanels.forEach((p, i) => {
      const isActive = i === idx;
      p.classList.toggle("is-active", isActive);
      p.setAttribute("aria-pressed", String(isActive));
      const rot = isActive ? 0 : i < idx ? 7 : -7;
      p.style.setProperty("--acc-rot", `${rot}deg`);
    });
  }

  accPanels.forEach((panel, i) => {
    panel.addEventListener("click", (e) => {
      if (e.target.closest("#acc-gif-toggle")) return;
      setAccActive(i);
    });
    panel.addEventListener("keydown", (e) => {
      if (e.key === "Enter" || e.key === " ") {
        e.preventDefault();
        setAccActive(i);
      }
    });
  });
  setAccActive(0);

  const accCutImg = document.getElementById("acc-cut-img");
  const accGifToggle = document.getElementById("acc-gif-toggle");
  let cutPaused = reducedMotion.matches;

  function syncCutGif() {
    if (cutPaused) {
      accCutImg.src = "video.png";
      accGifToggle.textContent = "Play";
      accGifToggle.setAttribute("aria-pressed", "true");
    } else {
      accCutImg.src = "cut.gif";
      accGifToggle.textContent = "Pause";
      accGifToggle.setAttribute("aria-pressed", "false");
    }
  }
  syncCutGif();
  accGifToggle.addEventListener("click", (e) => {
    e.stopPropagation();
    cutPaused = !cutPaused;
    syncCutGif();
  });

  /* ---------- Chapter 5: Keycap Strip + Install Workbench ---------- */

  const keycapTiles = Array.from(document.querySelectorAll(".keycap-tile"));
  document.getElementById("keycap-palette-btn").addEventListener("click", () => openPalette());

  const installCode = document.getElementById("install-code");
  const copyCmdBtn = document.getElementById("copy-cmd-btn");
  let activeInstallTab = "terminal";

  document.querySelectorAll("[data-install-tab]").forEach((btn) => {
    btn.addEventListener("click", () => {
      activeInstallTab = btn.dataset.installTab;
      selectSegButton(btn.closest(".seg"), btn);
      installCode.textContent = INSTALL_COMMANDS[activeInstallTab];
    });
  });
  copyCmdBtn.addEventListener("click", () => copyText(INSTALL_COMMANDS[activeInstallTab], copyCmdBtn, "Copied"));

  /* ---------- 0ms Command Palette ---------- */

  const cmdDialog = document.getElementById("cmd-palette");
  const cmdInput = document.getElementById("cmd-input");
  const cmdList = document.getElementById("cmd-list");

  const PALETTE_ACTIONS = [
    { label: "Switch to Screenshot mode", meta: "Seafoam palette", keys: "1", run: () => { setMode("photo"); window.scrollTo({ top: 0, behavior: reducedMotion.matches ? "auto" : "smooth" }); } },
    { label: "Switch to Video mode", meta: "Ember Coral palette", keys: "2", run: () => { setMode("video"); window.scrollTo({ top: 0, behavior: reducedMotion.matches ? "auto" : "smooth" }); } },
    { label: "Toggle light or dark theme", meta: "Matches macOS appearance", keys: "T", run: () => setTheme(root.getAttribute("data-theme") === "light" ? "dark" : "light") },
    { label: "Jump to Quick Text & Clipboard", meta: "Live hover-press OCR lab", keys: "", run: () => document.getElementById("labs").scrollIntoView({ behavior: reducedMotion.matches ? "auto" : "smooth" }) },
    { label: "Jump to Browser Studio", meta: "Before and after split", keys: "S", run: () => document.getElementById("studio").scrollIntoView({ behavior: reducedMotion.matches ? "auto" : "smooth" }) },
    { label: "Jump to Native surfaces", meta: "Command Deck, Timeline, Video, Settings", keys: "", run: () => document.getElementById("showcase").scrollIntoView({ behavior: reducedMotion.matches ? "auto" : "smooth" }) },
    { label: "Download Installer (.pkg)", meta: "Universal Apple silicon and Intel", keys: "D", run: () => { location.href = DOWNLOAD_PKG; } },
    { label: "Download Disk Image (.dmg)", meta: "Drag to Applications", keys: "", run: () => { location.href = DOWNLOAD_DMG; } },
    { label: "Copy Terminal install command", meta: "SHA-256 verified", keys: "C", run: () => copyText(INSTALL_COMMANDS.terminal, copyCmdBtn, "Copied") },
    { label: "Open Watch Player", meta: "Temporary #v1 share link player", keys: "W", run: () => { location.href = "watch/"; } },
    { label: "View source on GitHub", meta: "MIT licensed Objective-C", keys: "G", run: () => { window.open(GITHUB_URL, "_blank", "noopener"); } }
  ];

  let filteredActions = PALETTE_ACTIONS.slice();
  let selectedIndex = 0;

  function renderPalette() {
    const q = cmdInput.value.trim().toLowerCase();
    filteredActions = q
      ? PALETTE_ACTIONS.filter((a) => `${a.label} ${a.meta}`.toLowerCase().includes(q))
      : PALETTE_ACTIONS.slice();
    selectedIndex = 0;
    cmdList.replaceChildren();
    if (!filteredActions.length) {
      const empty = document.createElement("div");
      empty.className = "cmd-empty";
      empty.textContent = "No matching commands.";
      cmdList.appendChild(empty);
      return;
    }
    filteredActions.forEach((action, idx) => {
      const btn = document.createElement("button");
      btn.type = "button";
      btn.className = "cmd-item";
      btn.setAttribute("role", "option");
      btn.setAttribute("aria-selected", idx === selectedIndex ? "true" : "false");
      const left = document.createElement("span");
      left.className = "cmd-item-label";
      const title = document.createElement("span");
      title.textContent = action.label;
      const meta = document.createElement("span");
      meta.className = "cmd-item-meta";
      meta.textContent = action.meta;
      left.append(title, meta);
      btn.appendChild(left);
      if (action.keys) {
        const kbd = document.createElement("kbd");
        kbd.className = "key";
        kbd.textContent = action.keys;
        btn.appendChild(kbd);
      }
      btn.addEventListener("mouseenter", () => { selectedIndex = idx; syncPaletteSelection(); });
      btn.addEventListener("click", () => runPaletteAction(idx));
      cmdList.appendChild(btn);
    });
  }

  function syncPaletteSelection() {
    cmdList.querySelectorAll(".cmd-item").forEach((item, idx) => {
      item.setAttribute("aria-selected", idx === selectedIndex ? "true" : "false");
    });
  }

  function runPaletteAction(idx) {
    const action = filteredActions[idx];
    if (!action) return;
    cmdDialog.close();
    action.run();
  }

  function openPalette() {
    if (cmdDialog.open) return;
    cmdInput.value = "";
    renderPalette();
    cmdDialog.showModal();
    cmdInput.focus();
  }

  document.getElementById("cmd-open-btn").addEventListener("click", openPalette);
  cmdInput.addEventListener("input", renderPalette);
  cmdDialog.addEventListener("click", (e) => { if (e.target === cmdDialog) cmdDialog.close(); });
  cmdDialog.addEventListener("keydown", (e) => {
    if (e.key === "ArrowDown") { e.preventDefault(); if (filteredActions.length) { selectedIndex = (selectedIndex + 1) % filteredActions.length; syncPaletteSelection(); } }
    else if (e.key === "ArrowUp") { e.preventDefault(); if (filteredActions.length) { selectedIndex = (selectedIndex - 1 + filteredActions.length) % filteredActions.length; syncPaletteSelection(); } }
    else if (e.key === "Enter") { e.preventDefault(); runPaletteAction(selectedIndex); }
  });

  /* ---------- Global Keyboard ---------- */

  document.addEventListener("keydown", (e) => {
    if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "k") {
      e.preventDefault();
      if (cmdDialog.open) cmdDialog.close();
      else openPalette();
      return;
    }
    if (cmdDialog.open) return;
    if (["INPUT", "TEXTAREA", "SELECT"].includes(document.activeElement?.tagName)) return;
    const k = e.key.toLowerCase();
    const tile = keycapTiles.find((t) => t.dataset.match === k);
    if (tile) {
      tile.classList.add("is-pressed");
      clearTimeout(tile._pressTimer);
      tile._pressTimer = setTimeout(() => tile.classList.remove("is-pressed"), 360);
    }
  });

  requestAnimationFrame(() => refreshAllSegs(true));
})();
