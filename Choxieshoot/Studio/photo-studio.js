/* Choxieshoot Browser Studio — Photo Studio (Mini-Photoshop engine) */
(function () {
  "use strict";

  const {
    Icons, STUDIO_BACKDROPS, drawStudioBackdrop, extractDominantColors,
    el, showToast, toggleTheme, API, openShareModal, openShortcutsModal,
    triggerDownload, createSliderRow, createSwitchRow, createSegments,
    getComplexityMode, createComplexitySwitch,
    syncSlidingIndicator, installCommandPalette, openCommandPalette
  } = window.CSStudio;

  const SIMPLE_TOOLS = new Set(["select", "arrow", "rect", "text", "highlighter", "redact", "crop"]);

  const COLOR_LOOKS = [
    { id: "original", name: "Original", chip: "linear-gradient(135deg,#252c2b,#71807d)", vals: {} },
    { id: "crisp", name: "Crisp UI", chip: "linear-gradient(135deg,#0f2d29,#20cbb3)", vals: { contrast: 16, sharpen: 38, clarity: 22, saturation: 8, exposure: 4 } },
    { id: "matte", name: "Editorial", chip: "linear-gradient(135deg,#3b3935,#b8afa2)", vals: { contrast: -10, shadows: 22, fade: 28, saturation: -18, warmth: 12, grain: 14 } },
    { id: "tealamber", name: "Teal & Amber", chip: "linear-gradient(135deg,#0e3d40,#e88d4f)", vals: { contrast: 18, saturation: 14, splitStrength: 34, splitShadow: "#0e4f54", splitHighlight: "#f0a060" } },
    { id: "warm", name: "Warm Film", chip: "linear-gradient(135deg,#5a3a26,#f2b880)", vals: { warmth: 26, contrast: 8, fade: 14, saturation: 6, vignette: 18, grain: 16 } },
    { id: "cool", name: "Cool Studio", chip: "linear-gradient(135deg,#1d2e38,#6ea8c9)", vals: { warmth: -22, contrast: 14, highlights: 10, clarity: 16, sharpen: 20 } },
    { id: "noir", name: "Noir Mono", chip: "linear-gradient(135deg,#101111,#a8b0ae)", vals: { saturation: -100, contrast: 32, shadows: -12, clarity: 24, vignette: 26, grain: 14 } },
    { id: "velvet", name: "Velvet", chip: "linear-gradient(135deg,#1b1718,#c95f44)", vals: { contrast: 28, fade: 18, highlights: -14, shadows: -8, saturation: 8, vignette: 22 } },
    { id: "golden", name: "Golden Hour", chip: "linear-gradient(135deg,#522d14,#f7b754)", vals: { warmth: 36, exposure: 6, saturation: 20, splitStrength: 24, splitShadow: "#3b2318", splitHighlight: "#ffd28a" } },
    { id: "duomint", name: "Seafoam Duo", chip: "linear-gradient(135deg,#0a2b29,#53dec9)", vals: { saturation: -55, contrast: 22, splitStrength: 55, splitShadow: "#092c29", splitHighlight: "#74ebd8" } },
    { id: "portra", name: "Portra", chip: "linear-gradient(135deg,#4d3d33,#d9b498)", vals: { warmth: 12, highlights: -12, shadows: 18, fade: 16, saturation: -4, grain: 12 } },
    { id: "highkey", name: "High Key", chip: "linear-gradient(135deg,#99a8a6,#f4f7f6)", vals: { exposure: 18, brightness: 12, contrast: 8, shadows: 24, saturation: -8 } }
  ];

  const BACKDROPS = [
    { id: "transparent", name: "None", css: "repeating-conic-gradient(#2a3331 0% 25%, #1d2422 0% 50%) 50% / 12px 12px" },
    { id: "slate", name: "Slate Ink", css: "#141A19" },
    { id: "paper", name: "Warm Paper", css: "#F2EFE9" },
    { id: "mint", name: "Choxie Mint", css: "linear-gradient(135deg, #0D2D28 0%, #178272 100%)" },
    { id: "coral", name: "Coral Studio", css: "linear-gradient(135deg, #3A160E 0%, #CF4526 100%)" },
    { id: "grid", name: "Grid", css: "#0F1413" },
    { id: "obsidian", name: "Obsidian", css: "#080B0A" },
    { id: "solid", name: "Custom", css: "#2BC4AE" }
  ];

  const ASPECTS = [
    { label: "Auto", value: "auto" },
    { label: "16:9", value: "16:9" },
    { label: "4:3", value: "4:3" },
    { label: "1:1", value: "1:1" },
    { label: "4:5", value: "4:5" },
    { label: "9:16", value: "9:16" },
    { label: "1200×630", value: "og" }
  ];

  const TOOLS = [
    { id: "select", icon: "cursor", label: "Select & Move (V)" },
    { id: "brush", icon: "brush", label: "Brush (B)" },
    { id: "highlighter", icon: "highlighter", label: "Highlighter (H)" },
    { id: "arrow", icon: "arrow", label: "Arrow (A)" },
    { id: "rect", icon: "rect", label: "Rectangle (R)" },
    { id: "ellipse", icon: "ellipse", label: "Ellipse (E)" },
    { id: "text", icon: "text", label: "Text (T)" },
    { id: "callout", icon: "callout", label: "Speech Callout (C)" },
    { id: "step", icon: "step", label: "Numbered Step (N)" },
    { id: "loupe", icon: "loupe", label: "Magnifier Loupe (M)" },
    { id: "redact", icon: "redact", label: "Redact Pixelate / Blur (P)" },
    { id: "spotlight", icon: "spotlight", label: "Spotlight Focus (S)" },
    { id: "crop", icon: "crop", label: "Crop (K)" },
    { id: "dropper", icon: "dropper", label: "Eyedropper (I)" },
    { id: "eraser", icon: "eraser", label: "Eraser (X)" }
  ];

  const SWATCHES = ["#FF6B4A", "#F0B145", "#FECA57", "#20CBB3", "#48DBFB", "#FFFFFF", "#0B0E0E"];

  const DEFAULT_ADJ = {
    exposure: 0, brightness: 0, contrast: 0, highlights: 0, shadows: 0,
    saturation: 0, warmth: 0, hue: 0, clarity: 0, fade: 0, sharpen: 0,
    vignette: 0, grain: 0, blur: 0,
    splitStrength: 0, splitShadow: "#0E4F54", splitHighlight: "#F0A060",
    curve: [0, 0.25, 0.5, 0.75, 1]
  };

  function buildCurveLUT(pts) {
    const p = Array.isArray(pts) && pts.length === 5 ? pts : [0, 0.25, 0.5, 0.75, 1];
    const lut = new Uint8Array(256);
    for (let i = 0; i < 256; i++) {
      const t = i / 255;
      const seg = Math.min(3, Math.floor(t * 4));
      const u = t * 4 - seg;
      const y0 = p[Math.max(0, seg - 1)];
      const y1 = p[seg];
      const y2 = p[seg + 1];
      const y3 = p[Math.min(4, seg + 2)];
      // Catmull-Rom smooth spline
      const u2 = u * u, u3 = u2 * u;
      const y = 0.5 * ((2 * y1) + (-y0 + y2) * u + (2 * y0 - 5 * y1 + 4 * y2 - y3) * u2 + (-y0 + 3 * y1 - 3 * y2 + y3) * u3);
      lut[i] = Math.max(0, Math.min(255, Math.round(y * 255)));
    }
    return lut;
  }

  function cloneState(s) {
    return JSON.parse(JSON.stringify(s));
  }

  function makeId() {
    return Math.random().toString(36).slice(2, 10);
  }

  window.mountPhotoStudio = function (root, session) {
    const state = {
      adj: cloneState(DEFAULT_ADJ),
      look: "original",
      frame: {
        aspect: "auto", padding: 0, radius: 0, shadow: 42,
        chrome: "none", chromeTitle: session.title || "Screenshot", chromeURL: "choxieshoot.local",
        tiltX: 0, tiltY: 0, backdrop: "none",
        customColor: "#20CBB3", gradA: "#0B3A35", gradB: "#20CBB3", gradAngle: 135,
        bgBlur: 0, bgDim: 0
      },
      transform: { rotation: 0, straighten: 0, flipH: false, flipV: false, crop: null },
      layers: [],
      baseVisible: true,
      baseOpacity: 1,
      tool: "select",
      color: "#20CBB3",
      strokeWidth: 4,
      fillShape: false,
      redactMode: "pixelate",
      loupeZoom: 2.5,
      textSize: 28,
      textBold: true,
      textPill: true,
      selectedLayerId: "base",
      activeTab: "adjust",
      complexity: getComplexityMode(),
      zoom: 1,
      fitMode: true,
      compare: false,
      comparePos: 0.5,
      exportFormat: (["jpg", "png", "webp"].includes(session.defaultImageFormat) ? session.defaultImageFormat : "jpg"),
      exportQuality: (typeof session.defaultImageQuality === "number" && session.defaultImageQuality >= 0.4 && session.defaultImageQuality <= 1.0)
        ? session.defaultImageQuality
        : 0.85,
      exportScale: 1
    };

    let customBgImage = null;
    let autoColors = ["#0B3A35", "#20CBB3"];

    const undoStack = [];
    const redoStack = [];
    function pushHistory() {
      undoStack.push(cloneState({
        adj: state.adj, look: state.look, frame: state.frame,
        transform: state.transform, layers: state.layers,
        baseVisible: state.baseVisible, baseOpacity: state.baseOpacity
      }));
      if (undoStack.length > 50) undoStack.shift();
      redoStack.length = 0;
      syncUndoBtns();
    }
    function restoreSnapshot(snap) {
      Object.assign(state, cloneState(snap));
      filteredDirty = true;
      syncInspectorUI();
      scheduleRender();
      syncUndoBtns();
    }
    function undo() {
      if (!undoStack.length) return;
      redoStack.push(cloneState({
        adj: state.adj, look: state.look, frame: state.frame,
        transform: state.transform, layers: state.layers,
        baseVisible: state.baseVisible, baseOpacity: state.baseOpacity
      }));
      restoreSnapshot(undoStack.pop());
    }
    function redo() {
      if (!redoStack.length) return;
      undoStack.push(cloneState({
        adj: state.adj, look: state.look, frame: state.frame,
        transform: state.transform, layers: state.layers,
        baseVisible: state.baseVisible, baseOpacity: state.baseOpacity
      }));
      restoreSnapshot(redoStack.pop());
    }

    const sourceImg = new Image();
    sourceImg.crossOrigin = "anonymous";
    let filteredCanvas = document.createElement("canvas");
    let filteredDirty = true;
    let rafId = 0;
    let stageScale = 1;
    let activeCropDraft = null;
    let dragState = null;

    // Build Shell
    root.className = "studio-app is-photo";
    root.innerHTML = "";

    const titleInput = el("input", {
      class: "title-input",
      value: session.title || "Screenshot",
      "aria-label": "Capture title",
      onChange: async () => {
        session.title = titleInput.value.trim() || "Screenshot";
        document.title = `${session.title} — Choxieshoot Studio`;
        try { await API.patchSession(session.id, { title: session.title }); } catch {}
      }
    });
    const dimReadout = el("span", { class: "meta-readout", text: session.width && session.height ? `${session.width} × ${session.height}` : "" });
    const undoBtn = el("button", { class: "btn btn-ghost btn-icon", "aria-label": "Undo", "data-tip": "Undo (⌘Z)", html: Icons.undo, onClick: undo });
    const redoBtn = el("button", { class: "btn btn-ghost btn-icon", "aria-label": "Redo", "data-tip": "Redo (⇧⌘Z)", html: Icons.redo, onClick: redo });
    const compareBtn = el("button", { class: "btn btn-sm", html: `${Icons.split}<span>Compare</span>`, "aria-label": "Compare before and after", "data-tip": "Before / After slider (\\)", onClick: () => { state.compare = !state.compare; compareBtn.classList.toggle("is-active", state.compare); syncCompareUI(); scheduleRender(); } });
    const helpBtn = el("button", { class: "btn btn-ghost btn-icon", "aria-label": "Keyboard shortcuts", "data-tip": "Shortcuts (?)", html: Icons.help, onClick: () => openShortcutsModal("photo") });
    const copyTopBtn = el("button", {
      class: "btn btn-sm",
      html: `${Icons.copy}<span>Copy</span>`,
      "data-tip": "Copy edited image to clipboard",
      onClick: async () => {
        try {
          const blob = await renderExportBlob("png");
          await navigator.clipboard.write([new ClipboardItem({ "image/png": blob })]);
          showToast("Image copied to clipboard");
        } catch { showToast("Clipboard copy blocked — use Save instead.", true); }
      }
    });
    const themeBtn = el("button", { class: "btn btn-ghost btn-icon", "aria-label": "Toggle theme", "data-tip": "Toggle light / dark", onClick: () => { toggleTheme(); syncThemeIcon(); syncInspectorUI(); } });
    const shareBtn = el("button", { class: "btn", html: `${Icons.share}<span>Share</span>`, onClick: openShare });
    const exportBtn = el("button", {
      class: "btn btn-primary",
      html: `${Icons.save}<span>Save</span>`,
      onClick: async () => {
        if (state.complexity === "simple") {
          exportBtn.disabled = true;
          exportBtn.querySelector("span").textContent = "Saving…";
          try {
            const blob = await renderExportBlob(state.exportFormat);
            const res = await API.saveExport(session.id, blob, state.exportFormat);
            showToast(`Saved ${res.filename} to ${res.folder}`);
          } catch (err) { showToast(err.message || "Save failed", true); }
          finally {
            exportBtn.disabled = false;
            exportBtn.querySelector("span").textContent = "Save";
          }
          return;
        }
        state.activeTab = "export";
        syncTabs();
      }
    });

    const modeSwitch = createComplexitySwitch(state.complexity, (next) => {
      state.complexity = next;
      applyComplexityMode();
    });

    function syncThemeIcon() {
      themeBtn.innerHTML = document.documentElement.getAttribute("data-theme") === "light" ? Icons.moon : Icons.sun;
    }
    syncThemeIcon();
    function syncUndoBtns() {
      undoBtn.disabled = !undoStack.length;
      redoBtn.disabled = !redoStack.length;
    }
    syncUndoBtns();

    const cmdkBtn = el("button", {
      type: "button", class: "btn btn-ghost btn-sm cmdk-trigger",
      "aria-label": "Command palette", "data-tip": "Command palette (⌘K)",
      html: `${Icons.search}<kbd class="cmdk-kbd">⌘K</kbd>`,
      onClick: () => openCommandPalette()
    });
    const topbar = el("header", { class: "topbar" }, [
      el("div", { class: "topbar-group topbar-left" }, [
        el("a", { class: "nav-back-link", href: "/", html: `${Icons.arrowLeft}<span>Library</span>` }),
        el("span", { class: "brand-mark", html: `${Icons.aperture}<span class="brand-name">Photo Studio</span>` }),
        el("span", { class: "bar-divider bar-divider-brand" }),
        titleInput,
        dimReadout
      ]),
      el("div", { class: "topbar-group topbar-right" }, [
        cmdkBtn,
        modeSwitch,
        el("span", { class: "bar-divider" }),
        undoBtn, redoBtn, compareBtn,
        helpBtn, themeBtn, copyTopBtn, shareBtn, exportBtn
      ])
    ]);

    // Tool Rail
    const railBtns = {};
    const rail = el("nav", { class: "tool-rail", "aria-label": "Editing tools" });
    const sepAfter = new Set([0, 5, 9, 11]);
    TOOLS.forEach((t, idx) => {
      const b = el("button", {
        type: "button",
        class: t.id === state.tool ? "rail-btn is-active" : "rail-btn",
        "aria-label": t.label,
        "data-tip": t.label,
        html: Icons[t.icon],
        onClick: () => setTool(t.id)
      });
      railBtns[t.id] = b;
      rail.appendChild(b);
      if (sepAfter.has(idx)) {
        const sep = el("span", { class: "rail-sep", "data-adv-only": "1" });
        rail.appendChild(sep);
      }
    });

    function applyComplexityMode() {
      const isSimple = state.complexity === "simple";
      compareBtn.style.display = isSimple ? "none" : "";
      helpBtn.style.display = isSimple ? "none" : "";
      dimReadout.style.display = isSimple ? "none" : "";
      if (isSimple && state.compare) {
        state.compare = false;
        compareBtn.classList.remove("is-active");
        syncCompareUI();
        scheduleRender();
      }
      TOOLS.forEach((t) => {
        railBtns[t.id].style.display = (!isSimple || SIMPLE_TOOLS.has(t.id)) ? "" : "none";
      });
      rail.querySelectorAll("[data-adv-only]").forEach((sep) => {
        sep.style.display = isSimple ? "none" : "";
      });
      if (isSimple && !SIMPLE_TOOLS.has(state.tool)) {
        setTool("select");
      }
      tabBtns.layers.style.display = isSimple ? "none" : "";
      if (isSimple && state.activeTab === "layers") {
        state.activeTab = "adjust";
      }
      syncTabs();
    }

    function setTool(id) {
      if (state.tool === "crop" && id !== "crop") activeCropDraft = null;
      state.tool = id;
      Object.keys(railBtns).forEach((k) => railBtns[k].classList.toggle("is-active", k === id));
      canvasShell.className = "photo-canvas-shell" + (id === "select" ? " cursor-default" : ((id === "text" || id === "callout") ? " cursor-text" : ""));
      renderToolOptions();
      scheduleRender();
    }

    // Tool Options Strip
    const optStrip = el("div", { class: "tool-options-strip" });
    function renderToolOptions() {
      optStrip.innerHTML = "";
      if (["brush", "highlighter", "arrow", "rect", "ellipse", "text", "callout", "step"].includes(state.tool)) {
        const sw = el("div", { class: "swatch-row" });
        SWATCHES.forEach((c) => {
          sw.appendChild(el("button", {
            type: "button",
            class: state.color.toLowerCase() === c.toLowerCase() ? "color-dot is-active" : "color-dot",
            style: { backgroundColor: c },
            "aria-label": `Color ${c}`,
            onClick: () => { state.color = c; renderToolOptions(); }
          }));
        });
        const picker = el("input", {
          type: "color", value: state.color, "aria-label": "Custom color",
          style: { width: "22px", height: "22px", border: "0", padding: "0", background: "transparent", cursor: "pointer" },
          onInput: (e) => { state.color = e.target.value; }
        });
        sw.appendChild(picker);
        optStrip.appendChild(sw);
        optStrip.appendChild(el("span", { class: "bar-divider" }));
      }
      if (["brush", "highlighter", "arrow", "rect", "ellipse", "redact", "eraser"].includes(state.tool)) {
        const rng = el("input", {
          class: "slider", type: "range", min: 1, max: 32, value: state.strokeWidth,
          style: { width: "92px" }, "aria-label": "Size",
          onInput: (e) => { state.strokeWidth = Number(e.target.value); lbl.textContent = `${state.strokeWidth}px`; }
        });
        const lbl = el("span", { class: "control-value", text: `${state.strokeWidth}px` });
        optStrip.appendChild(el("span", { class: "control-label", text: state.tool === "redact" ? "Intensity" : "Size" }));
        optStrip.appendChild(rng);
        optStrip.appendChild(lbl);
      }
      if (["rect", "ellipse"].includes(state.tool)) {
        optStrip.appendChild(el("button", {
          class: state.fillShape ? "btn btn-sm is-active" : "btn btn-sm",
          text: "Fill",
          onClick: () => { state.fillShape = !state.fillShape; renderToolOptions(); }
        }));
      }
      if (state.tool === "redact") {
        optStrip.appendChild(createSegments([
          { label: "Pixelate", value: "pixelate" },
          { label: "Blur", value: "blur" }
        ], state.redactMode, (v) => { state.redactMode = v; }));
      }
      if (state.tool === "text" || state.tool === "callout") {
        const sz = el("input", {
          class: "slider", type: "range", min: 14, max: 72, value: state.textSize,
          style: { width: "84px" }, "aria-label": "Font size",
          onInput: (e) => { state.textSize = Number(e.target.value); szVal.textContent = `${state.textSize}px`; }
        });
        const szVal = el("span", { class: "control-value", text: `${state.textSize}px` });
        optStrip.appendChild(el("span", { class: "control-label", text: "Font" }));
        optStrip.appendChild(sz);
        optStrip.appendChild(szVal);
        optStrip.appendChild(el("button", {
          class: state.textBold ? "btn btn-sm is-active" : "btn btn-sm",
          text: "Bold", onClick: () => { state.textBold = !state.textBold; renderToolOptions(); }
        }));
        optStrip.appendChild(el("button", {
          class: state.textPill ? "btn btn-sm is-active" : "btn btn-sm",
          text: "Backdrop", onClick: () => { state.textPill = !state.textPill; renderToolOptions(); }
        }));
        optStrip.appendChild(el("span", { class: "bar-divider" }));
        optStrip.appendChild(el("span", { class: "helper-note", text: state.tool === "callout" ? "Click canvas to place callout · Enter to commit" : "Click canvas to type · Enter to place · Dbl-click to edit" }));
      }
      if (state.tool === "crop") {
        optStrip.appendChild(el("span", { class: "control-label", text: "Drag a crop box on the image" }));
        optStrip.appendChild(el("button", { class: "btn btn-sm btn-primary", text: "Apply crop", onClick: applyCrop }));
        if (state.transform.crop) {
          optStrip.appendChild(el("button", { class: "btn btn-sm", text: "Reset crop", onClick: () => { pushHistory(); state.transform.crop = null; activeCropDraft = null; filteredDirty = true; scheduleRender(); renderToolOptions(); } }));
        }
      }
      if (state.tool === "loupe") {
        optStrip.appendChild(el("span", { class: "control-label", text: "Magnification" }));
        optStrip.appendChild(createSegments([
          { label: "2×", value: 2 },
          { label: "2.5×", value: 2.5 },
          { label: "3×", value: 3 }
        ], state.loupeZoom, (v) => { state.loupeZoom = v; }));
        optStrip.appendChild(el("span", { class: "helper-note", text: "Drag to place a magnified lens over any detail." }));
      }
      if (state.tool === "dropper") {
        const hex = state.color.toUpperCase();
        const r = parseInt(hex.slice(1, 3), 16) || 0;
        const g = parseInt(hex.slice(3, 5), 16) || 0;
        const b = parseInt(hex.slice(5, 7), 16) || 0;
        optStrip.appendChild(el("div", { class: "eyedropper-readout" }, [
          el("span", { class: "eyedropper-swatch", style: { background: hex } }),
          el("span", { text: `${hex}  rgb(${r}, ${g}, ${b})` })
        ]));
        optStrip.appendChild(el("span", { class: "bar-divider" }));
        optStrip.appendChild(el("span", { class: "helper-note", text: "Click any pixel to copy its HEX color." }));
      }
      if (optStrip.children.length === 0) {
        const tipMap = {
          select: "Drag layers to move. Arrow keys nudge (Shift = 10px), Delete removes.",
          spotlight: "Drag to highlight a focus area while dimming the rest.",
          callout: "Click to place a speech bubble callout with editable text.",
          eraser: "Click or drag across drawn layers to remove them."
        };
        optStrip.appendChild(el("span", { class: "helper-note", text: tipMap[state.tool] || "Pick a tool from the dock to edit." }));
      }
    }

    // Canvas Stage
    const canvas = el("canvas");
    const ctx = canvas.getContext("2d");
    const compareHandle = el("button", { type: "button", class: "compare-handle", "aria-label": "Drag to compare before and after", html: Icons.split });
    const compareDivider = el("div", { class: "compare-divider", style: { display: "none" } }, [compareHandle]);
    const beforeTag = el("span", { class: "compare-tag before", text: "Before", style: { display: "none" } });
    const afterTag = el("span", { class: "compare-tag after", text: "After", style: { display: "none" } });
    const layerQuickBar = el("div", { class: "layer-quick-bar", style: { display: "none" } });
    const canvasShell = el("div", { class: "photo-canvas-shell cursor-default" }, [canvas, compareDivider, beforeTag, afterTag, layerQuickBar]);
    const viewport = el("div", { class: "stage-viewport" }, [canvasShell]);

    function syncCompareUI() {
      const show = state.compare ? "" : "none";
      compareDivider.style.display = show;
      beforeTag.style.display = show;
      afterTag.style.display = show;
      compareDivider.style.left = `${(state.comparePos * 100).toFixed(2)}%`;
    }

    compareHandle.addEventListener("pointerdown", (e) => {
      e.stopPropagation();
      compareHandle.setPointerCapture(e.pointerId);
      const move = (ev) => {
        const r = canvas.getBoundingClientRect();
        state.comparePos = Math.max(0.02, Math.min(0.98, (ev.clientX - r.left) / Math.max(1, r.width)));
        compareDivider.style.left = `${(state.comparePos * 100).toFixed(2)}%`;
        scheduleRender();
      };
      const up = () => {
        compareHandle.removeEventListener("pointermove", move);
        compareHandle.removeEventListener("pointerup", up);
      };
      compareHandle.addEventListener("pointermove", move);
      compareHandle.addEventListener("pointerup", up);
    });

    const zoomReadout = el("span", {
      class: "hud-readout", text: "Fit", title: "Double-click to fit canvas",
      style: { cursor: "pointer" },
      onDblClick: () => { state.fitMode = true; scheduleRender(); }
    });
    const stageHud = el("div", { class: "stage-hud" }, [
      el("button", { class: "btn btn-ghost btn-icon btn-sm", "aria-label": "Zoom out", html: Icons.minus, onClick: () => setZoom(state.zoom / 1.25) }),
      zoomReadout,
      el("button", { class: "btn btn-ghost btn-icon btn-sm", "aria-label": "Zoom in", html: Icons.plus, onClick: () => setZoom(state.zoom * 1.25) }),
      el("button", { class: "btn btn-ghost btn-sm", text: "Fit", onClick: () => { state.fitMode = true; scheduleRender(); } }),
      el("button", { class: "btn btn-ghost btn-sm", text: "100%", onClick: () => { state.fitMode = false; state.zoom = 1; scheduleRender(); } })
    ]);
    function setZoom(z) {
      state.fitMode = false;
      state.zoom = Math.max(0.2, Math.min(4, z));
      scheduleRender();
    }

    const stageCol = el("main", { class: "stage-column" }, [optStrip, viewport, stageHud]);

    // Inspector Tabs
    const tabDefs = [
      { id: "adjust", label: "Adjust" },
      { id: "frame", label: "Frame" },
      { id: "layers", label: "Layers" },
      { id: "export", label: "Export" }
    ];
    const tabBtns = {};
    const tabsBar = el("div", { class: "inspector-tabs", role: "tablist" });
    tabDefs.forEach((t) => {
      const b = el("button", {
        type: "button", role: "tab",
        class: t.id === state.activeTab ? "tab-btn is-active" : "tab-btn",
        text: t.label,
        onClick: () => { state.activeTab = t.id; syncTabs(); }
      });
      tabBtns[t.id] = b;
      tabsBar.appendChild(b);
    });
    const inspectorBody = el("div", { class: "inspector-body" });
    const inspector = el("aside", { class: "inspector" }, [tabsBar, inspectorBody]);

    function syncTabs() {
      Object.keys(tabBtns).forEach((k) => tabBtns[k].classList.toggle("is-active", k === state.activeTab));
      syncSlidingIndicator(tabsBar, tabBtns[state.activeTab]);
      inspectorBody.classList.remove("is-tab-entering");
      void inspectorBody.offsetWidth;
      inspectorBody.classList.add("is-tab-entering");
      syncInspectorUI();
    }
    window.addEventListener("resize", () => syncSlidingIndicator(tabsBar, tabBtns[state.activeTab]));

    function syncInspectorUI() {
      inspectorBody.innerHTML = "";
      if (state.activeTab === "adjust") buildAdjustTab();
      else if (state.activeTab === "frame") buildFrameTab();
      else if (state.activeTab === "layers") buildLayersTab();
      else buildExportTab();
    }

    function buildCurveEditor() {
      const cv = el("canvas", { class: "curve-canvas", width: 276, height: 156 });
      const cc = cv.getContext("2d");
      const pts = Array.isArray(state.adj.curve) && state.adj.curve.length === 5 ? state.adj.curve : [0, 0.25, 0.5, 0.75, 1];
      state.adj.curve = pts;
      const pad = 12;

      const draw = () => {
        const w = cv.width, h = cv.height;
        const pw = w - pad * 2, ph = h - pad * 2;
        const cs = getComputedStyle(document.documentElement);
        const accentCol = (cs.getPropertyValue("--accent") || "#20CBB3").trim();
        const isLight = document.documentElement.getAttribute("data-theme") === "light";
        const gridCol = isLight ? "rgba(12,20,19,0.09)" : "rgba(255,255,255,0.07)";
        const diagCol = isLight ? "rgba(12,20,19,0.20)" : "rgba(255,255,255,0.16)";
        const dotFill = isLight ? "#FBFCFC" : "#FFFFFF";

        cc.clearRect(0, 0, w, h);
        cc.strokeStyle = gridCol;
        cc.lineWidth = 1;
        for (let i = 0; i <= 4; i++) {
          cc.beginPath(); cc.moveTo(pad + (pw * i) / 4, pad); cc.lineTo(pad + (pw * i) / 4, pad + ph); cc.stroke();
          cc.beginPath(); cc.moveTo(pad, pad + (ph * i) / 4); cc.lineTo(pad + pw, pad + (ph * i) / 4); cc.stroke();
        }
        cc.strokeStyle = diagCol;
        cc.setLineDash([4, 4]);
        cc.beginPath(); cc.moveTo(pad, pad + ph); cc.lineTo(pad + pw, pad); cc.stroke();
        cc.setLineDash([]);

        const lut = buildCurveLUT(pts);
        // Subtle area wash under spline
        cc.beginPath();
        cc.moveTo(pad, pad + ph);
        for (let i = 0; i < 256; i++) {
          cc.lineTo(pad + (i / 255) * pw, pad + ph - (lut[i] / 255) * ph);
        }
        cc.lineTo(pad + pw, pad + ph);
        cc.closePath();
        cc.fillStyle = isLight ? "rgba(14,132,115,0.10)" : "rgba(32,203,179,0.12)";
        cc.fill();

        cc.strokeStyle = accentCol;
        cc.lineWidth = 2;
        cc.beginPath();
        for (let i = 0; i < 256; i++) {
          const x = pad + (i / 255) * pw;
          const y = pad + ph - (lut[i] / 255) * ph;
          if (i === 0) cc.moveTo(x, y); else cc.lineTo(x, y);
        }
        cc.stroke();
        for (let i = 0; i < 5; i++) {
          const hx = pad + (i / 4) * pw;
          const hy = pad + ph - pts[i] * ph;
          cc.fillStyle = dotFill;
          cc.beginPath(); cc.arc(hx, hy, 5, 0, Math.PI * 2); cc.fill();
          cc.strokeStyle = accentCol;
          cc.lineWidth = 2;
          cc.stroke();
        }
      };
      draw();

      let dragIdx = -1;
      const updateAt = (e) => {
        if (dragIdx < 0) return;
        const r = cv.getBoundingClientRect();
        const py = (e.clientY - r.top) / Math.max(1, r.height) * cv.height;
        const ny = Math.max(0, Math.min(1, 1 - (py - pad) / (cv.height - pad * 2)));
        pts[dragIdx] = Number(ny.toFixed(3));
        state.look = "custom";
        filteredDirty = true;
        draw();
        scheduleRender();
      };
      cv.addEventListener("pointerdown", (e) => {
        const r = cv.getBoundingClientRect();
        const nx = (e.clientX - r.left) / Math.max(1, r.width);
        let best = 0, bestD = 9;
        for (let i = 0; i < 5; i++) {
          const d = Math.abs(nx - i / 4);
          if (d < bestD) { bestD = d; best = i; }
        }
        dragIdx = best;
        cv.setPointerCapture(e.pointerId);
        updateAt(e);
      });
      cv.addEventListener("pointermove", updateAt);
      cv.addEventListener("pointerup", () => { if (dragIdx >= 0) { dragIdx = -1; pushHistory(); } });
      return el("div", { class: "curve-box" }, [
        el("div", { class: "section-head" }, [
          el("span", { class: "control-label", text: "Tone curve (5-point)" }),
          el("button", { class: "btn btn-ghost btn-sm", text: "Reset", onClick: () => { pushHistory(); state.adj.curve = [0, 0.25, 0.5, 0.75, 1]; pts.splice(0, 5, 0, 0.25, 0.5, 0.75, 1); filteredDirty = true; draw(); scheduleRender(); } })
        ]),
        cv
      ]);
    }

    function buildAdjustTab() {
      const isSimple = state.complexity === "simple";
      const looksToShow = isSimple ? COLOR_LOOKS.slice(0, 6) : COLOR_LOOKS;
      const lookGrid = el("div", { class: "preset-grid" });
      looksToShow.forEach((look) => {
        lookGrid.appendChild(el("button", {
          type: "button",
          class: state.look === look.id ? "preset-chip is-active" : "preset-chip",
          onClick: () => {
            pushHistory();
            state.look = look.id;
            state.adj = cloneState({ ...DEFAULT_ADJ, ...look.vals });
            filteredDirty = true;
            syncInspectorUI();
            scheduleRender();
          }
        }, [
          el("span", { class: "preset-swatch", style: { background: look.chip } }),
          el("span", { text: look.name })
        ]));
      });
      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("div", { class: "section-head" }, [
          el("h3", { class: "section-title", text: "Color looks" }),
          el("button", {
            class: "btn btn-ghost btn-sm", text: "Reset",
            onClick: () => { pushHistory(); state.look = "original"; state.adj = cloneState(DEFAULT_ADJ); filteredDirty = true; syncInspectorUI(); scheduleRender(); }
          })
        ]),
        lookGrid
      ]));

      if (isSimple) {
        const quickSec = el("div", { class: "inspector-section" }, [
          el("h3", { class: "section-title", text: "Quick adjust" })
        ]);
        [
          ["exposure", "Exposure", -100, 100],
          ["contrast", "Contrast", -100, 100],
          ["saturation", "Saturation", -100, 100],
          ["warmth", "Warmth", -100, 100]
        ].forEach(([key, label, min, max]) => {
          quickSec.appendChild(createSliderRow({
            label, min, max, value: state.adj[key] || 0, defaultValue: 0,
            onInput: (v) => { state.adj[key] = v; state.look = "custom"; filteredDirty = true; scheduleRender(); },
            onChange: () => pushHistory()
          }));
        });
        quickSec.appendChild(el("button", {
          type: "button", class: "btn btn-ghost btn-sm",
          text: "Switch to Advanced for tone curve & pro grading",
          onClick: () => {
            state.complexity = "advanced";
            window.CSStudio.setComplexityMode("advanced");
            modeSwitch.setMode("advanced");
            applyComplexityMode();
          }
        }));
        inspectorBody.appendChild(quickSec);
        return;
      }

      const lightSec = el("div", { class: "inspector-section" }, [
        el("h3", { class: "section-title", text: "Light & tone" }),
        buildCurveEditor()
      ]);
      [
        ["exposure", "Exposure", -100, 100],
        ["brightness", "Brightness", -100, 100],
        ["contrast", "Contrast", -100, 100],
        ["highlights", "Highlights", -100, 100],
        ["shadows", "Shadows", -100, 100],
        ["clarity", "Clarity", -50, 100],
        ["fade", "Matte fade", 0, 100]
      ].forEach(([key, label, min, max]) => {
        lightSec.appendChild(createSliderRow({
          label, min, max, value: state.adj[key] || 0, defaultValue: 0,
          onInput: (v) => { state.adj[key] = v; state.look = "custom"; filteredDirty = true; scheduleRender(); },
          onChange: () => pushHistory()
        }));
      });
      inspectorBody.appendChild(lightSec);

      const colorSec = el("div", { class: "inspector-section" }, [el("h3", { class: "section-title", text: "Color & detail" })]);
      [
        ["saturation", "Saturation", -100, 100, ""],
        ["warmth", "Warmth", -100, 100, ""],
        ["hue", "Hue shift", -180, 180, "°"],
        ["sharpen", "Sharpen", 0, 100, ""],
        ["vignette", "Vignette", 0, 100, ""],
        ["grain", "Film grain", 0, 100, ""],
        ["blur", "Blur", 0, 20, "px"]
      ].forEach(([key, label, min, max, unit]) => {
        colorSec.appendChild(createSliderRow({
          label, min, max, unit, value: state.adj[key] || 0, defaultValue: 0,
          onInput: (v) => { state.adj[key] = v; state.look = "custom"; filteredDirty = true; scheduleRender(); },
          onChange: () => pushHistory()
        }));
      });
      colorSec.appendChild(el("details", { class: "inspector-disclosure" }, [
        el("summary", { text: "Split tone / Duotone" }),
        el("div", { class: "disclosure-body" }, [
          createSliderRow({ label: "Strength", min: 0, max: 100, unit: "%", value: state.adj.splitStrength || 0, defaultValue: 0, onInput: (v) => { state.adj.splitStrength = v; state.look = "custom"; filteredDirty = true; scheduleRender(); } }),
          el("div", { class: "control-inline" }, [
            el("span", { class: "control-label", text: "Shadows / Highlights" }),
            el("div", { class: "topbar-group" }, [
              el("input", { type: "color", value: state.adj.splitShadow || "#0E4F54", onInput: (e) => { state.adj.splitShadow = e.target.value; filteredDirty = true; scheduleRender(); } }),
              el("input", { type: "color", value: state.adj.splitHighlight || "#F0A060", onInput: (e) => { state.adj.splitHighlight = e.target.value; filteredDirty = true; scheduleRender(); } })
            ])
          ])
        ])
      ]));
      inspectorBody.appendChild(colorSec);
    }

    function buildFrameTab() {
      const aspectSelect = el("select", {
        class: "select", "aria-label": "Aspect ratio",
        onChange: (e) => { pushHistory(); state.frame.aspect = e.target.value; scheduleRender(); }
      }, ASPECTS.map((a) => el("option", { value: a.value, text: a.label, selected: state.frame.aspect === a.value })));

      const bgFile = el("input", {
        type: "file", accept: "image/*", style: { display: "none" },
        onChange: (e) => {
          const f = e.target.files[0];
          if (!f) return;
          const img = new Image();
          img.onload = () => {
            customBgImage = img;
            pushHistory();
            state.frame.backdrop = "image";
            if (state.frame.padding === 0) state.frame.padding = 56;
            syncInspectorUI();
            scheduleRender();
            showToast("Custom background loaded");
          };
          img.src = URL.createObjectURL(f);
        }
      });

      const bgGrid = el("div", { class: "backdrop-grid" });
      const modeRow = el("div", { class: "backdrop-mode-row" });
      const modeLabels = { blurred: "Blur", auto: "Auto", gradient: "Grad", solid: "Solid", image: "Upload" };
      STUDIO_BACKDROPS.forEach((b) => {
        if (modeLabels[b.id]) {
          modeRow.appendChild(el("button", {
            type: "button",
            class: state.frame.backdrop === b.id ? "backdrop-mode-btn is-active" : "backdrop-mode-btn",
            text: modeLabels[b.id],
            "data-tip": b.name,
            onClick: () => {
              if (b.id === "image" && !customBgImage) { bgFile.click(); return; }
              pushHistory();
              state.frame.backdrop = b.id;
              if (state.frame.padding === 0) state.frame.padding = 56;
              if (state.frame.radius === 0) state.frame.radius = 12;
              syncInspectorUI();
              scheduleRender();
            }
          }));
        } else {
          bgGrid.appendChild(el("button", {
            type: "button",
            class: state.frame.backdrop === b.id ? "backdrop-swatch is-active" : "backdrop-swatch",
            style: { background: b.css },
            "aria-label": b.name,
            "data-tip": b.name,
            onClick: () => {
              pushHistory();
              state.frame.backdrop = b.id;
              if (b.id !== "none" && state.frame.padding === 0) state.frame.padding = 56;
              if (b.id !== "none" && state.frame.radius === 0) state.frame.radius = 12;
              syncInspectorUI();
              scheduleRender();
            }
          }));
        }
      });

      const customControls = [];
      if (state.frame.backdrop === "solid") {
        customControls.push(el("div", { class: "control-inline" }, [
          el("span", { class: "control-label", text: "Backdrop color" }),
          el("input", { type: "color", value: state.frame.customColor, onInput: (e) => { state.frame.customColor = e.target.value; scheduleRender(); } })
        ]));
      } else if (state.frame.backdrop === "gradient") {
        customControls.push(
          el("div", { class: "control-inline" }, [
            el("span", { class: "control-label", text: "Gradient stops" }),
            el("div", { class: "topbar-group" }, [
              el("input", { type: "color", value: state.frame.gradA, onInput: (e) => { state.frame.gradA = e.target.value; scheduleRender(); } }),
              el("input", { type: "color", value: state.frame.gradB, onInput: (e) => { state.frame.gradB = e.target.value; scheduleRender(); } })
            ])
          ]),
          createSliderRow({ label: "Angle", min: 0, max: 360, unit: "°", value: state.frame.gradAngle, defaultValue: 135, onInput: (v) => { state.frame.gradAngle = v; scheduleRender(); } })
        );
      } else if (state.frame.backdrop === "image") {
        customControls.push(
          el("button", { class: "btn btn-sm btn-block", html: `${Icons.upload}<span>Replace background image</span>`, onClick: () => bgFile.click() }),
          createSliderRow({ label: "BG blur", min: 0, max: 24, unit: "px", value: state.frame.bgBlur, defaultValue: 0, onInput: (v) => { state.frame.bgBlur = v; scheduleRender(); } }),
          createSliderRow({ label: "BG dim", min: 0, max: 70, unit: "%", value: state.frame.bgDim, defaultValue: 0, onInput: (v) => { state.frame.bgDim = v; scheduleRender(); } })
        );
      }

      const isSimple = state.complexity === "simple";
      const chromeOpts = isSimple
        ? [
            { label: "None", value: "none" },
            { label: "Dark", value: "macos" },
            { label: "Light", value: "macos-light" }
          ]
        : [
            { label: "None", value: "none" },
            { label: "macOS", value: "macos" },
            { label: "Light", value: "macos-light" },
            { label: "Browser", value: "browser" },
            { label: "Glass", value: "glass" }
          ];
      const chromeInput = !isSimple && state.frame.chrome === "browser"
        ? el("div", { class: "control-row" }, [
            el("span", { class: "control-label", text: "Address bar URL" }),
            el("input", { class: "input", value: state.frame.chromeURL || "", placeholder: "example.com", onInput: (e) => { state.frame.chromeURL = e.target.value; scheduleRender(); } })
          ])
        : (!isSimple && (state.frame.chrome === "macos" || state.frame.chrome === "macos-light")
            ? el("div", { class: "control-row" }, [
                el("span", { class: "control-label", text: "Window title" }),
                el("input", { class: "input", value: state.frame.chromeTitle || "", placeholder: "Window title…", onInput: (e) => { state.frame.chromeTitle = e.target.value; scheduleRender(); } })
              ])
            : null);

      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("h3", { class: "section-title", text: "Canvas & frame" }),
        el("div", { class: "control-row" }, [el("span", { class: "control-label", text: "Aspect ratio" }), aspectSelect]),
        el("span", { class: "control-label", text: "Backdrop" }),
        bgGrid,
        isSimple ? null : modeRow,
        bgFile,
        ...(isSimple ? [] : customControls),
        createSliderRow({ label: "Padding", min: 0, max: 160, unit: "px", value: state.frame.padding, defaultValue: 0, onInput: (v) => { state.frame.padding = v; scheduleRender(); }, onChange: () => pushHistory() }),
        createSliderRow({ label: "Corner radius", min: 0, max: 36, unit: "px", value: state.frame.radius, defaultValue: 0, onInput: (v) => { state.frame.radius = v; scheduleRender(); }, onChange: () => pushHistory() }),
        createSliderRow({ label: "Shadow", min: 0, max: 100, unit: "%", value: state.frame.shadow, defaultValue: 42, onInput: (v) => { state.frame.shadow = v; scheduleRender(); }, onChange: () => pushHistory() }),
        el("div", { class: "control-row" }, [
          el("span", { class: "control-label", text: "Window frame" }),
          createSegments(chromeOpts, state.frame.chrome, (v) => { pushHistory(); state.frame.chrome = v; syncInspectorUI(); scheduleRender(); })
        ]),
        chromeInput,
        isSimple ? null : createSliderRow({ label: "3D Tilt X", min: -16, max: 16, unit: "°", value: state.frame.tiltX, defaultValue: 0, onInput: (v) => { state.frame.tiltX = v; scheduleRender(); } }),
        isSimple ? null : createSliderRow({ label: "3D Tilt Y", min: -16, max: 16, unit: "°", value: state.frame.tiltY, defaultValue: 0, onInput: (v) => { state.frame.tiltY = v; scheduleRender(); } })
      ]));

      if (!isSimple) {
        inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
          el("h3", { class: "section-title", text: "Transform" }),
          createSliderRow({ label: "Straighten", min: -15, max: 15, step: 0.5, unit: "°", value: state.transform.straighten || 0, defaultValue: 0, onInput: (v) => { state.transform.straighten = v; filteredDirty = true; scheduleRender(); }, onChange: () => pushHistory() }),
          el("div", { class: "share-row" }, [
            el("button", { class: "btn", style: { flex: "1" }, html: `${Icons.rotate}<span>90°</span>`, onClick: () => { pushHistory(); state.transform.rotation = (state.transform.rotation + 90) % 360; filteredDirty = true; scheduleRender(); } }),
            el("button", { class: "btn", style: { flex: "1" }, html: `${Icons.flipH}<span>Flip H</span>`, onClick: () => { pushHistory(); state.transform.flipH = !state.transform.flipH; filteredDirty = true; scheduleRender(); } }),
            el("button", { class: "btn", style: { flex: "1" }, html: `${Icons.flipV}<span>Flip V</span>`, onClick: () => { pushHistory(); state.transform.flipV = !state.transform.flipV; filteredDirty = true; scheduleRender(); } })
          ]),
          el("button", { class: "btn btn-block", html: `${Icons.crop}<span>Open crop tool</span>`, onClick: () => setTool("crop") })
        ]));
      }
    }

    function buildLayersTab() {
      const list = el("div", { class: "layer-list" });
      const reversed = [...state.layers].reverse();
      reversed.forEach((layer) => {
        const isSel = state.selectedLayerId === layer.id;
        list.appendChild(el("div", {
          class: `layer-row${isSel ? " is-active" : ""}`,
          style: layer.visible === false ? { opacity: "0.5" } : null,
          onClick: () => { state.selectedLayerId = layer.id; syncInspectorUI(); scheduleRender(); }
        }, [
          el("button", {
            class: "btn btn-ghost btn-icon btn-sm",
            "aria-label": layer.visible === false ? "Show layer" : "Hide layer",
            html: layer.visible === false ? Icons.eyeOff : Icons.eye,
            onClick: (e) => { e.stopPropagation(); pushHistory(); layer.visible = layer.visible === false; syncInspectorUI(); scheduleRender(); }
          }),
          el("span", { class: "layer-name", text: layer.name || layer.type }),
          el("button", {
            class: "btn btn-ghost btn-icon btn-sm",
            "aria-label": layer.locked ? "Unlock layer" : "Lock layer",
            "data-tip": layer.locked ? "Unlock" : "Lock",
            html: layer.locked ? Icons.lock : Icons.unlock,
            onClick: (e) => { e.stopPropagation(); pushHistory(); layer.locked = !layer.locked; syncInspectorUI(); }
          }),
          el("button", { class: "btn btn-ghost btn-icon btn-sm", "aria-label": "Move up", html: Icons.up, onClick: (e) => { e.stopPropagation(); moveLayer(layer.id, 1); } }),
          el("button", { class: "btn btn-ghost btn-icon btn-sm", "aria-label": "Move down", html: Icons.down, onClick: (e) => { e.stopPropagation(); moveLayer(layer.id, -1); } }),
          el("button", { class: "btn btn-ghost btn-icon btn-sm", "aria-label": "Delete layer", html: Icons.trash, onClick: (e) => { e.stopPropagation(); deleteLayer(layer.id); } })
        ]));
      });
      list.appendChild(el("div", {
        class: `layer-row${state.selectedLayerId === "base" ? " is-active" : ""}`,
        style: !state.baseVisible ? { opacity: "0.5" } : null,
        onClick: () => { state.selectedLayerId = "base"; syncInspectorUI(); }
      }, [
        el("button", {
          class: "btn btn-ghost btn-icon btn-sm",
          "aria-label": "Toggle base image",
          html: state.baseVisible ? Icons.eye : Icons.eyeOff,
          onClick: (e) => { e.stopPropagation(); pushHistory(); state.baseVisible = !state.baseVisible; syncInspectorUI(); scheduleRender(); }
        }),
        el("span", { class: "layer-name", text: "Base Screenshot" })
      ]));

      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("div", { class: "section-head" }, [
          el("h3", { class: "section-title", text: `Layers (${state.layers.length + 1})` }),
          el("button", { class: "btn btn-sm btn-ghost", text: "Clear added", disabled: !state.layers.length, onClick: () => { pushHistory(); state.layers = []; state.selectedLayerId = "base"; syncInspectorUI(); scheduleRender(); } })
        ]),
        list
      ]));

      const sel = state.layers.find((l) => l.id === state.selectedLayerId);
      if (sel) {
        const blendSel = el("select", {
          class: "select", "aria-label": "Blend mode",
          onChange: (e) => { pushHistory(); sel.blend = e.target.value; scheduleRender(); }
        }, ["source-over", "multiply", "screen", "overlay", "soft-light", "darken", "lighten"].map((m) =>
          el("option", { value: m, text: m === "source-over" ? "Normal" : m[0].toUpperCase() + m.slice(1), selected: (sel.blend || "source-over") === m })
        ));
        inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
          el("h3", { class: "section-title", text: sel.name || "Selected layer" }),
          createSliderRow({ label: "Opacity", min: 5, max: 100, unit: "%", value: Math.round((sel.opacity ?? 1) * 100), defaultValue: 100, onInput: (v) => { sel.opacity = v / 100; scheduleRender(); } }),
          el("div", { class: "control-row" }, [el("span", { class: "control-label", text: "Blend mode" }), blendSel]),
          el("div", { class: "share-row" }, [
            el("button", { class: "btn btn-sm", style: { flex: "1" }, html: `${Icons.duplicate}<span>Duplicate</span>`, onClick: () => duplicateLayer(sel.id) }),
            el("button", { class: "btn btn-sm btn-danger", style: { flex: "1" }, html: `${Icons.trash}<span>Delete</span>`, onClick: () => deleteLayer(sel.id) })
          ])
        ]));
      } else {
        inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
          el("h3", { class: "section-title", text: "Base Screenshot" }),
          createSliderRow({ label: "Opacity", min: 0, max: 100, unit: "%", value: Math.round(state.baseOpacity * 100), defaultValue: 100, onInput: (v) => { state.baseOpacity = v / 100; scheduleRender(); } })
        ]));
      }

      if (undoStack.length > 0) {
        const histRows = el("div", { class: "layer-list" });
        const recent = Math.min(8, undoStack.length);
        for (let i = 0; i < recent; i++) {
          const targetIdx = undoStack.length - 1 - i;
          histRows.appendChild(el("button", {
            type: "button", class: "layer-row",
            text: `Step ${targetIdx + 1}`,
            onClick: () => {
              while (undoStack.length > targetIdx + 1) redoStack.push(undoStack.pop());
              restoreSnapshot(undoStack.pop());
            }
          }));
        }
        inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
          el("details", { class: "inspector-disclosure" }, [
            el("summary", { text: `History (${undoStack.length} steps)` }),
            el("div", { class: "disclosure-body" }, [histRows])
          ])
        ]));
      }
    }

    function buildExportTab() {
      const folderName = session.saveFolderName || "Desktop";
      const m = sourceImg.complete && sourceImg.naturalWidth ? computeOutputMetrics(state.exportScale) : null;
      const outDims = m ? `${Math.round(m.outW)} × ${Math.round(m.outH)} px` : "";

      const isSimple = state.complexity === "simple";
      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("div", { class: "section-head" }, [
          el("h3", { class: "section-title", text: "Export image" }),
          outDims ? el("span", { class: "meta-readout", text: outDims }) : null
        ]),
        el("div", { class: "control-row" }, [
          el("span", { class: "control-label", text: "Format" }),
          createSegments(
            isSimple
              ? [{ label: "JPEG", value: "jpg" }, { label: "PNG", value: "png" }]
              : [{ label: "JPEG", value: "jpg" }, { label: "PNG", value: "png" }, { label: "WebP", value: "webp" }],
            state.exportFormat,
            (v) => { state.exportFormat = v; syncInspectorUI(); }
          )
        ]),
        state.exportFormat !== "png" ? createSliderRow({
          label: "Quality", min: 40, max: 100, unit: "%", value: Math.round(state.exportQuality * 100), defaultValue: 85,
          onInput: (v) => { state.exportQuality = v / 100; }
        }) : null,
        !isSimple ? el("div", { class: "control-row" }, [
          el("span", { class: "control-label", text: "Scale" }),
          createSegments([
            { label: "1×", value: 1 },
            { label: "2×", value: 2 },
            { label: "3×", value: 3 }
          ], state.exportScale, (v) => { state.exportScale = v; syncInspectorUI(); })
        ]) : null
      ]));

      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("button", {
          class: "btn btn-primary btn-block",
          html: `${Icons.save}<span>Save to ${folderName}</span>`,
          onClick: async () => {
            try {
              const blob = await renderExportBlob();
              const res = await API.saveExport(session.id, blob, state.exportFormat);
              showToast(`Saved ${res.filename} to ${res.folder}`);
            } catch (err) { showToast(err.message, true); }
          }
        }),
        el("div", { class: "action-pair" }, [
          el("button", {
            class: "btn btn-sm",
            html: `${Icons.download}<span>File</span>`,
            "data-tip": "Download edited image",
            onClick: async () => {
              const blob = await renderExportBlob();
              triggerDownload(blob, `${(session.title || "choxieshoot").replace(/[^\w\-]+/g, "-")}.${state.exportFormat}`);
              showToast("Download started");
            }
          }),
          el("button", {
            class: "btn btn-sm",
            html: `${Icons.copy}<span>Copy</span>`,
            "data-tip": "Copy image to clipboard",
            onClick: async () => {
              try {
                const blob = await renderExportBlob("png");
                await navigator.clipboard.write([new ClipboardItem({ "image/png": blob })]);
                showToast("Image copied to clipboard");
              } catch { showToast("Clipboard copy blocked — use Save instead.", true); }
            }
          }),
          el("button", {
            class: "btn btn-sm",
            html: `${Icons.link}<span>Share</span>`,
            "data-tip": "Create shareable link",
            onClick: openShare
          })
        ])
      ]));
    }

    function moveLayer(id, dir) {
      const idx = state.layers.findIndex((l) => l.id === id);
      const next = idx + dir;
      if (idx < 0 || next < 0 || next >= state.layers.length) return;
      pushHistory();
      const [item] = state.layers.splice(idx, 1);
      state.layers.splice(next, 0, item);
      syncInspectorUI();
      scheduleRender();
    }
    function duplicateLayer(id) {
      const src = state.layers.find((l) => l.id === id);
      if (!src) return;
      pushHistory();
      const copy = cloneState(src);
      copy.id = makeId();
      copy.name = `${src.name || src.type} copy`;
      shiftLayer(copy, 18, 18);
      state.layers.push(copy);
      state.selectedLayerId = copy.id;
      syncInspectorUI();
      scheduleRender();
    }
    function deleteLayer(id) {
      const idx = state.layers.findIndex((l) => l.id === id);
      if (idx < 0) return;
      pushHistory();
      state.layers.splice(idx, 1);
      state.selectedLayerId = "base";
      syncInspectorUI();
      scheduleRender();
    }
    function shiftLayer(layer, dx, dy) {
      if (layer.points) layer.points.forEach((p) => { p.x += dx; p.y += dy; });
      if (layer.x != null) { layer.x += dx; layer.y += dy; }
      if (layer.x1 != null) { layer.x1 += dx; layer.y1 += dy; layer.x2 += dx; layer.y2 += dy; }
    }

    async function openShare() {
      openShareModal({
        session,
        exportExt: state.exportFormat === "webp" ? "png" : state.exportFormat,
        getExportBlob: () => renderExportBlob(state.exportFormat === "webp" ? "png" : state.exportFormat),
        standaloneHTMLBuilder: async () => {
          const blob = await renderExportBlob("png");
          const dataURL = await new Promise((resolve) => {
            const r = new FileReader();
            r.onload = () => resolve(r.result);
            r.readAsDataURL(blob);
          });
          const safeTitle = (session.title || "Screenshot").replace(/[<>]/g, "");
          return `<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${safeTitle}</title><style>body{margin:0;min-height:100vh;display:grid;place-items:center;background:#0F1413;color:#F1F6F5;font-family:-apple-system,system-ui,sans-serif;padding:24px;box-sizing:border-box}figure{margin:0;max-width:94vw;text-align:center}img{max-width:100%;max-height:86vh;border-radius:10px;box-shadow:0 20px 60px rgba(0,0,0,.55)}figcaption{margin-top:12px;font-size:13px;color:#A9B8B4}</style></head><body><figure><img src="${dataURL}" alt="${safeTitle}"><figcaption>${safeTitle}</figcaption></figure></body></html>`;
        }
      });
    }

    // Mount Shell
    const workspace = el("div", { class: "workspace has-rail" }, [rail, stageCol, inspector]);
    root.appendChild(topbar);
    root.appendChild(workspace);
    renderToolOptions();
    applyComplexityMode();

    /* ======================================================================
       Canvas Filtering, Composition & High-Speed Rendering
       ====================================================================== */

    function getTransformedDimensions() {
      const iw = sourceImg.naturalWidth || 1;
      const ih = sourceImg.naturalHeight || 1;
      const crop = state.transform.crop || { x: 0, y: 0, w: iw, h: ih };
      const sideways = state.transform.rotation % 180 !== 0;
      return {
        sx: crop.x, sy: crop.y, sw: crop.w, sh: crop.h,
        w: sideways ? crop.h : crop.w,
        h: sideways ? crop.w : crop.h
      };
    }

    function computeFilteredCache() {
      const t = getTransformedDimensions();
      filteredCanvas.width = Math.max(1, Math.round(t.w));
      filteredCanvas.height = Math.max(1, Math.round(t.h));
      const fctx = filteredCanvas.getContext("2d", { willReadFrequently: true });
      fctx.save();
      fctx.clearRect(0, 0, t.w, t.h);

      const bright = 1 + (state.adj.brightness + state.adj.exposure * 0.7) / 100;
      const cont = 1 + state.adj.contrast / 100;
      const sat = Math.max(0, 1 + state.adj.saturation / 100);
      const blur = state.adj.blur > 0 ? ` blur(${state.adj.blur}px)` : "";
      const hue = state.adj.hue !== 0 ? ` hue-rotate(${state.adj.hue}deg)` : "";
      fctx.filter = `brightness(${Math.max(0.05, bright)}) contrast(${Math.max(0.05, cont)}) saturate(${sat})${hue}${blur}`;

      fctx.translate(t.w / 2, t.h / 2);
      const totalRad = ((state.transform.rotation + (state.transform.straighten || 0)) * Math.PI) / 180;
      fctx.rotate(totalRad);
      if (state.transform.straighten) {
        const sBoost = 1 + Math.abs(Math.sin(((state.transform.straighten || 0) * Math.PI) / 180)) * 0.6;
        fctx.scale(sBoost, sBoost);
      }
      fctx.scale(state.transform.flipH ? -1 : 1, state.transform.flipV ? -1 : 1);
      fctx.drawImage(sourceImg, t.sx, t.sy, t.sw, t.sh, -t.sw / 2, -t.sh / 2, t.sw, t.sh);
      fctx.restore();
      fctx.filter = "none";

      // Pixel pass for tone curve, warmth, highlights, shadows, clarity, fade, split tone, grain, sharpen
      const hasCurve = Array.isArray(state.adj.curve) && state.adj.curve.some((v, i) => Math.abs(v - i / 4) > 0.006);
      const needPixels = hasCurve || state.adj.warmth !== 0 || state.adj.highlights !== 0 || state.adj.shadows !== 0 ||
                         (state.adj.clarity || 0) !== 0 || (state.adj.fade || 0) > 0 || (state.adj.splitStrength || 0) > 0 ||
                         state.adj.grain > 0 || state.adj.sharpen > 0;
      if (needPixels && filteredCanvas.width * filteredCanvas.height <= 12000000) {
        const imgData = fctx.getImageData(0, 0, filteredCanvas.width, filteredCanvas.height);
        const d = imgData.data;
        const w = filteredCanvas.width, h = filteredCanvas.height;
        const warm = state.adj.warmth * 0.45;
        const hi = state.adj.highlights * 0.4;
        const sh = state.adj.shadows * 0.4;
        const clarity = (state.adj.clarity || 0) / 100;
        const fade = (state.adj.fade || 0) * 0.48;
        const splitAmt = (state.adj.splitStrength || 0) / 100;
        const hexRGB = (hx) => [parseInt(hx.slice(1, 3), 16) || 0, parseInt(hx.slice(3, 5), 16) || 0, parseInt(hx.slice(5, 7), 16) || 0];
        const sRGB = hexRGB(state.adj.splitShadow || "#0E4F54");
        const hRGB = hexRGB(state.adj.splitHighlight || "#F0A060");
        const curveLUT = hasCurve ? buildCurveLUT(state.adj.curve) : null;
        const grain = state.adj.grain * 0.5;

        for (let i = 0; i < d.length; i += 4) {
          let r = d[i], g = d[i + 1], b = d[i + 2];
          if (curveLUT) { r = curveLUT[r]; g = curveLUT[g]; b = curveLUT[b]; }
          if (warm !== 0) { r += warm; b -= warm; }
          const lum = (r * 0.299 + g * 0.587 + b * 0.114) / 255;
          if (hi !== 0 || sh !== 0) {
            const adj = hi * Math.max(0, (lum - 0.5) * 2) + sh * Math.max(0, (0.5 - lum) * 2);
            r += adj; g += adj; b += adj;
          }
          if (clarity !== 0) {
            const mid = Math.sin(lum * Math.PI);
            const boost = (lum - 0.5) * 90 * clarity * mid;
            r += boost; g += boost; b += boost;
          }
          if (splitAmt > 0) {
            const wSh = (1 - lum) * splitAmt * 0.55;
            const wHi = lum * splitAmt * 0.55;
            r = r * (1 - wSh) + sRGB[0] * wSh;
            g = g * (1 - wSh) + sRGB[1] * wSh;
            b = b * (1 - wSh) + sRGB[2] * wSh;
            r = r * (1 - wHi) + hRGB[0] * wHi;
            g = g * (1 - wHi) + hRGB[1] * wHi;
            b = b * (1 - wHi) + hRGB[2] * wHi;
          }
          if (fade > 0) {
            r = fade + r * (1 - fade / 255);
            g = fade + g * (1 - fade / 255);
            b = fade + b * (1 - fade / 255);
          }
          if (grain > 0) {
            const n = (Math.random() - 0.5) * grain;
            r += n; g += n; b += n;
          }
          d[i] = r < 0 ? 0 : (r > 255 ? 255 : r);
          d[i + 1] = g < 0 ? 0 : (g > 255 ? 255 : g);
          d[i + 2] = b < 0 ? 0 : (b > 255 ? 255 : b);
        }
        if (state.adj.sharpen > 0) {
          const amount = (state.adj.sharpen / 100) * 0.85;
          const src = new Uint8ClampedArray(d);
          const stride = w * 4;
          for (let y = 1; y < h - 1; y++) {
            for (let x = 1; x < w - 1; x++) {
              const i = y * stride + x * 4;
              for (let c = 0; c < 3; c++) {
                const center = src[i + c] * 5;
                const around = src[i + c - 4] + src[i + c + 4] + src[i + c - stride] + src[i + c + stride];
                const sharp = center - around;
                const v = src[i + c] * (1 - amount) + sharp * amount;
                d[i + c] = v < 0 ? 0 : (v > 255 ? 255 : v);
              }
            }
          }
        }
        fctx.putImageData(imgData, 0, 0);
      }

      if (state.adj.vignette > 0) {
        const g = fctx.createRadialGradient(t.w / 2, t.h / 2, Math.min(t.w, t.h) * 0.28, t.w / 2, t.h / 2, Math.max(t.w, t.h) * 0.72);
        g.addColorStop(0, "rgba(0,0,0,0)");
        g.addColorStop(1, `rgba(0,0,0,${(state.adj.vignette / 100) * 0.72})`);
        fctx.fillStyle = g;
        fctx.fillRect(0, 0, t.w, t.h);
      }
      filteredDirty = false;
    }

    function computeOutputMetrics(scaleOverride) {
      const t = getTransformedDimensions();
      const hasBackdrop = state.frame.backdrop !== "none" && state.frame.backdrop !== "transparent";
      const pad = (!hasBackdrop && state.frame.padding === 0) ? 0 : state.frame.padding;
      const chromeScale = Math.max(1, t.w / 1000);
      const bezel = state.frame.chrome === "glass" ? Math.round(12 * chromeScale) : 0;
      const chromeH = (state.frame.chrome === "macos" || state.frame.chrome === "macos-light")
        ? Math.round(38 * chromeScale)
        : (state.frame.chrome === "browser" ? Math.round(48 * chromeScale) : 0);
      let innerW = t.w + bezel * 2, innerH = t.h + chromeH + bezel * 2;
      let outW = innerW + pad * 2, outH = innerH + pad * 2;
      const aspect = state.frame.aspect;
      if (aspect && aspect !== "auto") {
        let ratio = outW / outH;
        if (aspect === "16:9") ratio = 16 / 9;
        else if (aspect === "4:3") ratio = 4 / 3;
        else if (aspect === "1:1") ratio = 1;
        else if (aspect === "4:5") ratio = 4 / 5;
        else if (aspect === "9:16") ratio = 9 / 16;
        else if (aspect === "og") ratio = 1200 / 630;
        if (outW / outH < ratio) outW = Math.round(outH * ratio);
        else outH = Math.round(outW / ratio);
      }
      const imgX = Math.round((outW - innerW) / 2) + bezel;
      const imgY = Math.round((outH - innerH) / 2) + chromeH + bezel;
      const s = scaleOverride || 1;
      return { outW: outW * s, outH: outH * s, rawW: outW, rawH: outH, imgX, imgY, imgW: t.w, imgH: t.h, chromeH, bezel, scale: s };
    }

    function drawBackdrop(c, w, h) {
      if (state.frame.backdrop === "none" || state.frame.backdrop === "transparent") return;
      drawStudioBackdrop(c, w, h, state.frame.backdrop, {
        customColor: state.frame.customColor,
        gradA: state.frame.gradA,
        gradB: state.frame.gradB,
        gradAngle: state.frame.gradAngle,
        autoColors,
        sourceMedia: sourceImg,
        customBgImage,
        bgBlur: state.frame.bgBlur,
        bgDim: state.frame.bgDim
      });
    }

    function roundedRectPath(c, x, y, w, h, r) {
      const rr = Math.max(0, Math.min(r, w / 2, h / 2));
      c.beginPath();
      c.moveTo(x + rr, y);
      c.arcTo(x + w, y, x + w, y + h, rr);
      c.arcTo(x + w, y + h, x, y + h, rr);
      c.arcTo(x, y + h, x, y, rr);
      c.arcTo(x, y, x + w, y, rr);
      c.closePath();
    }

    function drawLayer(c, layer, baseSource) {
      if (layer.visible === false) return;
      c.save();
      c.globalAlpha = layer.opacity ?? 1;
      c.globalCompositeOperation = layer.blend || "source-over";

      if (layer.type === "brush" || layer.type === "highlighter") {
        if (!layer.points || layer.points.length < 1) { c.restore(); return; }
        c.strokeStyle = layer.color;
        c.lineWidth = layer.width;
        c.lineCap = "round";
        c.lineJoin = "round";
        if (layer.type === "highlighter") c.globalAlpha *= 0.36;
        c.beginPath();
        c.moveTo(layer.points[0].x, layer.points[0].y);
        for (let i = 1; i < layer.points.length; i++) c.lineTo(layer.points[i].x, layer.points[i].y);
        if (layer.points.length === 1) c.lineTo(layer.points[0].x + 0.1, layer.points[0].y);
        c.stroke();
      } else if (layer.type === "rect" || layer.type === "ellipse") {
        const x = Math.min(layer.x1, layer.x2), y = Math.min(layer.y1, layer.y2);
        const w = Math.abs(layer.x2 - layer.x1), h = Math.abs(layer.y2 - layer.y1);
        c.beginPath();
        if (layer.type === "rect") roundedRectPath(c, x, y, w, h, 4);
        else c.ellipse(x + w / 2, y + h / 2, Math.max(1, w / 2), Math.max(1, h / 2), 0, 0, Math.PI * 2);
        if (layer.filled) { c.fillStyle = layer.color; c.fill(); }
        else { c.strokeStyle = layer.color; c.lineWidth = layer.width; c.stroke(); }
      } else if (layer.type === "arrow") {
        const dx = layer.x2 - layer.x1, dy = layer.y2 - layer.y1;
        const ang = Math.atan2(dy, dx);
        const head = Math.max(12, layer.width * 3.6);
        c.strokeStyle = layer.color;
        c.fillStyle = layer.color;
        c.lineWidth = layer.width;
        c.lineCap = "round";
        c.beginPath();
        c.moveTo(layer.x1, layer.y1);
        c.lineTo(layer.x2 - head * 0.65 * Math.cos(ang), layer.y2 - head * 0.65 * Math.sin(ang));
        c.stroke();
        c.beginPath();
        c.moveTo(layer.x2, layer.y2);
        c.lineTo(layer.x2 - head * Math.cos(ang - 0.45), layer.y2 - head * Math.sin(ang - 0.45));
        c.lineTo(layer.x2 - head * Math.cos(ang + 0.45), layer.y2 - head * Math.sin(ang + 0.45));
        c.closePath();
        c.fill();
      } else if (layer.type === "text") {
        const font = `${layer.bold ? "700" : "500"} ${layer.fontSize}px -apple-system, BlinkMacSystemFont, sans-serif`;
        c.font = font;
        c.textBaseline = "top";
        const lines = String(layer.text || "").split("\n");
        const lh = layer.fontSize * 1.25;
        let maxW = 0;
        lines.forEach((ln) => { maxW = Math.max(maxW, c.measureText(ln).width); });
        if (layer.pill) {
          c.fillStyle = layer.color;
          roundedRectPath(c, layer.x - 10, layer.y - 6, maxW + 20, lines.length * lh + 10, 8);
          c.fill();
          c.fillStyle = "#0F1413";
        } else {
          c.fillStyle = layer.color;
        }
        lines.forEach((ln, i) => c.fillText(ln, layer.x, layer.y + i * lh));
      } else if (layer.type === "step") {
        const r = 16;
        c.fillStyle = layer.color;
        c.beginPath(); c.arc(layer.x, layer.y, r, 0, Math.PI * 2); c.fill();
        c.strokeStyle = "#FFFFFF"; c.lineWidth = 2; c.stroke();
        c.fillStyle = "#04211C"; c.font = "700 16px -apple-system, sans-serif";
        c.textAlign = "center"; c.textBaseline = "middle";
        c.fillText(String(layer.number || 1), layer.x, layer.y + 0.5);
      } else if (layer.type === "redact") {
        const x = Math.round(Math.min(layer.x1, layer.x2)), y = Math.round(Math.min(layer.y1, layer.y2));
        const w = Math.max(4, Math.round(Math.abs(layer.x2 - layer.x1)));
        const h = Math.max(4, Math.round(Math.abs(layer.y2 - layer.y1)));
        if (layer.mode === "blur") {
          c.save();
          c.beginPath(); c.rect(x, y, w, h); c.clip();
          c.filter = `blur(${Math.max(4, layer.width)}px)`;
          c.drawImage(baseSource, 0, 0);
          c.restore();
        } else {
          const blk = Math.max(6, Math.round(layer.width * 1.4));
          const sw = Math.max(1, Math.ceil(w / blk));
          const sh = Math.max(1, Math.ceil(h / blk));
          const tmp = document.createElement("canvas");
          tmp.width = sw; tmp.height = sh;
          const tc = tmp.getContext("2d");
          tc.drawImage(baseSource, x, y, w, h, 0, 0, sw, sh);
          c.imageSmoothingEnabled = false;
          c.drawImage(tmp, 0, 0, sw, sh, x, y, w, h);
        }
      } else if (layer.type === "callout") {
        const font = `650 ${layer.fontSize || 22}px -apple-system, BlinkMacSystemFont, sans-serif`;
        c.font = font;
        c.textBaseline = "top";
        const lines = String(layer.text || "Note").split("\n");
        const lh = (layer.fontSize || 22) * 1.25;
        let maxW = 0;
        lines.forEach((ln) => { maxW = Math.max(maxW, c.measureText(ln).width); });
        const bw = maxW + 28, bh = lines.length * lh + 16;
        c.fillStyle = layer.color || "#20CBB3";
        roundedRectPath(c, layer.x, layer.y, bw, bh, 12);
        c.fill();
        c.beginPath();
        c.moveTo(layer.x + 18, layer.y + bh - 1);
        c.lineTo(layer.x + 8, layer.y + bh + 14);
        c.lineTo(layer.x + 36, layer.y + bh - 1);
        c.closePath();
        c.fill();
        c.fillStyle = "#031D19";
        lines.forEach((ln, i) => c.fillText(ln, layer.x + 14, layer.y + 8 + i * lh));
      } else if (layer.type === "loupe") {
        const cx = (layer.x1 + layer.x2) / 2;
        const cy = (layer.y1 + layer.y2) / 2;
        const rad = Math.max(36, Math.hypot(layer.x2 - layer.x1, layer.y2 - layer.y1) / 2);
        const z = layer.zoom || 2.5;
        c.save();
        c.shadowColor = "rgba(0,0,0,0.55)";
        c.shadowBlur = 22;
        c.shadowOffsetY = 8;
        c.beginPath(); c.arc(cx, cy, rad, 0, Math.PI * 2);
        c.fillStyle = "#0B0E0E"; c.fill();
        c.restore();
        c.save();
        c.beginPath(); c.arc(cx, cy, rad, 0, Math.PI * 2); c.clip();
        c.drawImage(baseSource, cx - rad / z, cy - rad / z, (rad * 2) / z, (rad * 2) / z, cx - rad, cy - rad, rad * 2, rad * 2);
        c.restore();
        c.strokeStyle = layer.color || "#FFFFFF";
        c.lineWidth = Math.max(3, rad * 0.055);
        c.beginPath(); c.arc(cx, cy, rad, 0, Math.PI * 2); c.stroke();
      } else if (layer.type === "spotlight") {
        const x = Math.min(layer.x1, layer.x2), y = Math.min(layer.y1, layer.y2);
        const w = Math.abs(layer.x2 - layer.x1), h = Math.abs(layer.y2 - layer.y1);
        c.fillStyle = "rgba(0,0,0,0.58)";
        c.beginPath();
        c.rect(0, 0, baseSource.width, baseSource.height);
        c.rect(x, y, w, h);
        c.fill("evenodd");
        c.strokeStyle = "#20CBB3";
        c.lineWidth = 2;
        c.strokeRect(x, y, w, h);
      }
      c.restore();
    }

    function renderComposite(targetCanvas, scaleOverride, showBeforeOnly) {
      if (!sourceImg.complete || !sourceImg.naturalWidth) return null;
      if (filteredDirty) computeFilteredCache();
      const m = computeOutputMetrics(scaleOverride);
      targetCanvas.width = Math.max(1, Math.round(m.outW));
      targetCanvas.height = Math.max(1, Math.round(m.outH));
      const c = targetCanvas.getContext("2d");
      c.clearRect(0, 0, targetCanvas.width, targetCanvas.height);
      c.save();
      c.scale(m.scale, m.scale);

      drawBackdrop(c, m.rawW, m.rawH);

      const frameX = m.imgX - (m.bezel || 0);
      const frameY = m.imgY - m.chromeH - (m.bezel || 0);
      const frameW = m.imgW + (m.bezel || 0) * 2;
      const frameH = m.imgH + m.chromeH + (m.bezel || 0) * 2;
      const r = state.frame.radius;

      // Drop shadow
      if (state.frame.shadow > 0 && state.frame.backdrop !== "none" && state.frame.backdrop !== "transparent") {
        c.save();
        c.shadowColor = `rgba(0,0,0,${(state.frame.shadow / 100) * 0.58})`;
        c.shadowBlur = 16 + state.frame.shadow * 0.65;
        c.shadowOffsetY = 6 + state.frame.shadow * 0.28;
        c.fillStyle = "#0B0E0E";
        roundedRectPath(c, frameX, frameY, frameW, frameH, r);
        c.fill();
        c.restore();
      }

      if (state.frame.chrome === "glass") {
        roundedRectPath(c, frameX, frameY, frameW, frameH, r);
        c.fillStyle = "rgba(255,255,255,0.16)";
        c.fill();
        c.strokeStyle = "rgba(255,255,255,0.32)";
        c.lineWidth = 1.5;
        c.stroke();
      }

      // Clipped inner frame
      c.save();
      roundedRectPath(c, frameX, frameY, frameW, frameH, r);
      c.clip();

      if (m.chromeH > 0) {
        const isLight = state.frame.chrome === "macos-light";
        const cs = m.chromeH / 38;
        c.fillStyle = isLight ? "#ECEFEF" : "#181D1D";
        c.fillRect(frameX, frameY, frameW, m.chromeH);
        ["#FF5F57", "#FEBC2E", "#28C840"].forEach((col, idx) => {
          c.fillStyle = col;
          c.beginPath();
          c.arc(frameX + 22 * cs + idx * 20 * cs, frameY + m.chromeH / 2, 6 * cs, 0, Math.PI * 2);
          c.fill();
        });
        if (state.frame.chrome === "browser") {
          const pillW = Math.min(460 * cs, Math.max(160 * cs, frameW * 0.48));
          const pillH = m.chromeH * 0.6;
          const px = frameX + (frameW - pillW) / 2, py = frameY + (m.chromeH - pillH) / 2;
          c.fillStyle = "rgba(255,255,255,0.09)";
          roundedRectPath(c, px, py, pillW, pillH, Math.max(5, 7 * cs));
          c.fill();
          c.fillStyle = "rgba(242,246,245,0.78)";
          c.font = `500 ${Math.round(13.5 * cs)}px -apple-system, BlinkMacSystemFont, sans-serif`;
          c.textAlign = "center"; c.textBaseline = "middle";
          c.fillText(state.frame.chromeURL || "choxieshoot.local", frameX + frameW / 2, frameY + m.chromeH / 2);
        } else {
          c.fillStyle = isLight ? "rgba(14,20,19,0.68)" : "rgba(242,246,245,0.74)";
          c.font = `550 ${Math.round(13.5 * cs)}px -apple-system, BlinkMacSystemFont, sans-serif`;
          c.textAlign = "center"; c.textBaseline = "middle";
          c.fillText(state.frame.chromeTitle || session.title || "Screenshot", frameX + frameW / 2, frameY + m.chromeH / 2);
        }
      }

      if (state.baseVisible) {
        c.save();
        c.globalAlpha = state.baseOpacity;
        if (showBeforeOnly) {
          const t = getTransformedDimensions();
          c.translate(m.imgX + t.w / 2, m.imgY + t.h / 2);
          c.rotate((state.transform.rotation * Math.PI) / 180);
          c.scale(state.transform.flipH ? -1 : 1, state.transform.flipV ? -1 : 1);
          c.drawImage(sourceImg, t.sx, t.sy, t.sw, t.sh, -t.sw / 2, -t.sh / 2, t.sw, t.sh);
        } else {
          c.drawImage(filteredCanvas, m.imgX, m.imgY);
        }
        c.restore();
      }

      if (!showBeforeOnly) {
        c.save();
        c.translate(m.imgX, m.imgY);
        state.layers.forEach((layer) => drawLayer(c, layer, filteredCanvas));
        // Selection outline when using Select tool on a drawn layer
        if (state.tool === "select" && state.selectedLayerId !== "base" && !scaleOverride) {
          const sel = state.layers.find((l) => l.id === state.selectedLayerId);
          const bb = sel ? layerBounds(sel) : null;
          if (bb) {
            c.save();
            c.strokeStyle = "#2BC4AE";
            c.lineWidth = Math.max(1.5, 2 / Math.max(0.2, stageScale));
            c.setLineDash([6 / Math.max(0.2, stageScale), 4 / Math.max(0.2, stageScale)]);
            c.strokeRect(bb.x - 6, bb.y - 6, bb.w + 12, bb.h + 12);
            c.restore();
          }
        }
        c.restore();
      }
      c.restore();

      if (state.frame.chrome !== "none" && state.frame.chrome !== "glass") {
        c.strokeStyle = "rgba(255,255,255,0.14)";
        c.lineWidth = 1;
        roundedRectPath(c, frameX + 0.5, frameY + 0.5, frameW - 1, frameH - 1, r);
        c.stroke();
      }

      // Smart center alignment snap guides during drag
      if (!showBeforeOnly && (activeSnapGuides.x || activeSnapGuides.y)) {
        c.save();
        c.translate(m.imgX, m.imgY);
        c.strokeStyle = "#20CBB3";
        c.lineWidth = Math.max(1, 1.2 / Math.max(0.2, stageScale));
        c.setLineDash([4 / Math.max(0.2, stageScale), 4 / Math.max(0.2, stageScale)]);
        if (activeSnapGuides.x) {
          c.beginPath(); c.moveTo(m.imgW / 2, 0); c.lineTo(m.imgW / 2, m.imgH); c.stroke();
        }
        if (activeSnapGuides.y) {
          c.beginPath(); c.moveTo(0, m.imgH / 2); c.lineTo(m.imgW, m.imgH / 2); c.stroke();
        }
        c.restore();
      }

      // Active crop preview overlay
      if (activeCropDraft) {
        c.save();
        c.translate(m.imgX, m.imgY);
        c.fillStyle = "rgba(0,0,0,0.55)";
        const x = Math.min(activeCropDraft.x1, activeCropDraft.x2);
        const y = Math.min(activeCropDraft.y1, activeCropDraft.y2);
        const w = Math.abs(activeCropDraft.x2 - activeCropDraft.x1);
        const h = Math.abs(activeCropDraft.y2 - activeCropDraft.y1);
        c.beginPath();
        c.rect(0, 0, m.imgW, m.imgH);
        c.rect(x, y, w, h);
        c.fill("evenodd");
        c.strokeStyle = "#2BC4AE";
        c.lineWidth = 2 / Math.max(0.2, stageScale);
        c.strokeRect(x, y, w, h);
        c.restore();
      }

      c.restore();
      return m;
    }

    function renderFrame() {
      rafId = 0;
      if (!sourceImg.complete || !sourceImg.naturalWidth) return;
      const m = renderComposite(canvas, 1, false);
      if (!m) return;

      if (state.compare) {
        const beforeC = document.createElement("canvas");
        renderComposite(beforeC, 1, true);
        const splitX = Math.round(canvas.width * state.comparePos);
        ctx.save();
        ctx.beginPath();
        ctx.rect(0, 0, splitX, canvas.height);
        ctx.clip();
        ctx.clearRect(0, 0, splitX, canvas.height);
        ctx.drawImage(beforeC, 0, 0);
        ctx.restore();
      }

      if (state.fitMode) {
        const maxW = Math.max(120, viewport.clientWidth - 132);
        const maxH = Math.max(120, viewport.clientHeight - 108);
        stageScale = Math.min(1, maxW / m.rawW, maxH / m.rawH);
        state.zoom = stageScale;
      } else {
        stageScale = state.zoom;
      }
      viewport.classList.toggle("is-fit", state.fitMode);
      canvas.style.width = `${Math.floor(m.rawW * stageScale)}px`;
      canvas.style.height = `${Math.floor(m.rawH * stageScale)}px`;
      canvasShell.style.transform = (state.frame.tiltX || state.frame.tiltY)
        ? `perspective(1200px) rotateX(${state.frame.tiltX}deg) rotateY(${state.frame.tiltY}deg)`
        : "";
      zoomReadout.textContent = `${Math.round(stageScale * 100)}%`;
      dimReadout.textContent = `${Math.round(m.rawW)} × ${Math.round(m.rawH)}`;
      updateLayerQuickBar(m);
    }

    let activeSnapGuides = { x: false, y: false };
    let spaceHeld = false;
    let panState = null;

    function cloneLayerWithNewId(src) {
      const copy = JSON.parse(JSON.stringify(src));
      copy.id = makeId();
      if (!String(copy.name || "").endsWith(" copy")) copy.name = `${copy.name || copy.type} copy`;
      return copy;
    }

    function updateLayerQuickBar(metrics) {
      const sel = state.layers.find((l) => l.id === state.selectedLayerId);
      if (!sel || state.tool !== "select" || dragState || activeTextEditor || sel.visible === false) {
        layerQuickBar.style.display = "none";
        return;
      }
      const b = layerBounds(sel);
      if (!b) { layerQuickBar.style.display = "none"; return; }
      const m = metrics || computeOutputMetrics(1);
      const cx = (m.imgX + b.x + b.w / 2) * stageScale;
      const topY = (m.imgY + b.y) * stageScale;
      const shellW = Math.max(200, m.rawW * stageScale);
      const left = Math.max(8, Math.min(shellW - 180, cx));
      const top = topY > 44 ? topY - 38 : Math.min(m.rawH * stageScale - 36, (m.imgY + b.y + b.h) * stageScale + 10);
      layerQuickBar.innerHTML = "";
      if (sel.type === "text" || sel.type === "callout") {
        layerQuickBar.appendChild(el("button", {
          type: "button", class: "quick-bar-btn", text: "Edit",
          onPointerDown: (ev) => ev.stopPropagation(),
          onClick: (ev) => {
            ev.stopPropagation();
            openInlineTextEditor({ x: sel.x, y: sel.y }, ev, sel.type === "callout", sel);
          }
        }));
      }
      layerQuickBar.appendChild(el("button", {
        type: "button", class: "quick-bar-btn", "data-tip": "Duplicate (⌥+Drag)", html: Icons.duplicate,
        "aria-label": "Duplicate layer",
        onPointerDown: (ev) => ev.stopPropagation(),
        onClick: (ev) => {
          ev.stopPropagation();
          pushHistory();
          const dup = cloneLayerWithNewId(sel);
          shiftLayer(dup, 18, 18);
          state.layers.push(dup);
          state.selectedLayerId = dup.id;
          if (state.activeTab === "layers") syncInspectorUI();
          scheduleRender();
          showToast("Layer duplicated");
        }
      }));
      layerQuickBar.appendChild(el("button", {
        type: "button", class: "quick-bar-btn", "data-tip": "Bring forward", html: Icons.up,
        "aria-label": "Bring forward",
        onPointerDown: (ev) => ev.stopPropagation(),
        onClick: (ev) => {
          ev.stopPropagation();
          const idx = state.layers.findIndex((l) => l.id === sel.id);
          if (idx >= 0 && idx < state.layers.length - 1) {
            pushHistory();
            const tmp = state.layers[idx];
            state.layers[idx] = state.layers[idx + 1];
            state.layers[idx + 1] = tmp;
            if (state.activeTab === "layers") syncInspectorUI();
            scheduleRender();
          }
        }
      }));
      layerQuickBar.appendChild(el("button", {
        type: "button", class: "quick-bar-btn is-danger", "data-tip": "Delete (⌫)", html: Icons.trash,
        "aria-label": "Delete layer",
        onPointerDown: (ev) => ev.stopPropagation(),
        onClick: (ev) => { ev.stopPropagation(); deleteLayer(sel.id); }
      }));
      layerQuickBar.style.left = `${left}px`;
      layerQuickBar.style.top = `${top}px`;
      layerQuickBar.style.display = "inline-flex";
    }

    function scheduleRender() {
      if (!rafId) rafId = requestAnimationFrame(renderFrame);
    }

    async function renderExportBlob(formatOverride) {
      const fmt = formatOverride || state.exportFormat;
      const out = document.createElement("canvas");
      const prevCrop = activeCropDraft;
      activeCropDraft = null;
      renderComposite(out, state.exportScale, false);
      activeCropDraft = prevCrop;
      const mime = fmt === "jpg" ? "image/jpeg" : (fmt === "webp" ? "image/webp" : "image/png");
      return new Promise((resolve, reject) => {
        out.toBlob((blob) => blob ? resolve(blob) : reject(new Error("Export failed")), mime, state.exportQuality);
      });
    }

    /* ======================================================================
       Pointer Interactions on Canvas
       ====================================================================== */

    function pointerToImage(e) {
      const r = canvas.getBoundingClientRect();
      const m = computeOutputMetrics(1);
      return {
        x: ((e.clientX - r.left) / Math.max(1, r.width)) * m.rawW - m.imgX,
        y: ((e.clientY - r.top) / Math.max(1, r.height)) * m.rawH - m.imgY
      };
    }

    function hitTestLayer(pt) {
      for (let i = state.layers.length - 1; i >= 0; i--) {
        const l = state.layers[i];
        if (l.visible === false || l.locked) continue;
        if (l.type === "rect" || l.type === "ellipse" || l.type === "redact" || l.type === "spotlight" || l.type === "arrow" || l.type === "loupe") {
          const minX = Math.min(l.x1, l.x2) - 10, maxX = Math.max(l.x1, l.x2) + 10;
          const minY = Math.min(l.y1, l.y2) - 10, maxY = Math.max(l.y1, l.y2) + 10;
          if (pt.x >= minX && pt.x <= maxX && pt.y >= minY && pt.y <= maxY) return l;
        } else if (l.type === "text" || l.type === "callout") {
          if (pt.x >= l.x - 12 && pt.x <= l.x + 260 && pt.y >= l.y - 10 && pt.y <= l.y + l.fontSize * 2) return l;
        } else if (l.type === "step") {
          if (Math.hypot(pt.x - l.x, pt.y - l.y) <= 20) return l;
        } else if (l.points && l.points.some((p) => Math.hypot(pt.x - p.x, pt.y - p.y) <= Math.max(12, l.width + 6))) {
          return l;
        }
      }
      return null;
    }

    function layerBounds(l) {
      if (l.type === "rect" || l.type === "ellipse" || l.type === "redact" || l.type === "spotlight" || l.type === "arrow" || l.type === "loupe") {
        const x = Math.min(l.x1, l.x2), y = Math.min(l.y1, l.y2);
        return { x, y, w: Math.max(12, Math.abs(l.x2 - l.x1)), h: Math.max(12, Math.abs(l.y2 - l.y1)) };
      }
      if (l.type === "step") return { x: l.x - 16, y: l.y - 16, w: 32, h: 32 };
      if (l.type === "text" || l.type === "callout") {
        const lines = String(l.text || "").split("\n");
        const maxLen = Math.max(1, ...lines.map((s) => s.length));
        return { x: l.x - 8, y: l.y - 6, w: maxLen * l.fontSize * 0.62 + 16, h: lines.length * l.fontSize * 1.25 + 12 };
      }
      if (l.points && l.points.length) {
        let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
        l.points.forEach((p) => { minX = Math.min(minX, p.x); minY = Math.min(minY, p.y); maxX = Math.max(maxX, p.x); maxY = Math.max(maxY, p.y); });
        return { x: minX - l.width, y: minY - l.width, w: Math.max(12, maxX - minX + l.width * 2), h: Math.max(12, maxY - minY + l.width * 2) };
      }
      return null;
    }

    let activeTextEditor = null;
    function openInlineTextEditor(pt, clientEvent, asCallout, existingLayer) {
      if (activeTextEditor) { activeTextEditor.remove(); activeTextEditor = null; }
      const shellRect = canvasShell.getBoundingClientRect();
      let left, top;
      if (existingLayer) {
        const m = computeOutputMetrics(1);
        left = Math.max(8, Math.min(shellRect.width - 170, (m.imgX + existingLayer.x) * stageScale));
        top = Math.max(8, Math.min(shellRect.height - 48, (m.imgY + existingLayer.y) * stageScale));
      } else {
        left = Math.max(8, Math.min(shellRect.width - 170, clientEvent.clientX - shellRect.left));
        top = Math.max(8, Math.min(shellRect.height - 48, clientEvent.clientY - shellRect.top));
      }
      const fontSizePx = existingLayer ? existingLayer.fontSize : state.textSize;
      const isBold = existingLayer ? existingLayer.bold : state.textBold;
      const ed = el("textarea", {
        class: "inline-text-editor",
        placeholder: asCallout ? "Callout note… (Enter)" : "Type text… (Enter)",
        value: existingLayer ? (existingLayer.text || "") : "",
        style: {
          left: `${left}px`,
          top: `${top}px`,
          fontSize: `${Math.max(14, Math.round(fontSizePx * Math.max(0.5, stageScale)))}px`,
          fontWeight: isBold ? "700" : "500"
        }
      });
      canvasShell.appendChild(ed);
      activeTextEditor = ed;
      const openedAt = performance.now();
      let done = false;
      const finish = (commit) => {
        if (done) return;
        done = true;
        const val = ed.value.trim();
        ed.remove();
        if (activeTextEditor === ed) activeTextEditor = null;
        if (!commit) return;
        if (existingLayer) {
          if (val !== (existingLayer.text || "")) {
            pushHistory();
            if (val) {
              existingLayer.text = val;
              existingLayer.name = `${existingLayer.type === "callout" ? "Callout" : "Text"}: ${val.slice(0, 28)}`;
              state.selectedLayerId = existingLayer.id;
            } else {
              state.layers = state.layers.filter((l) => l.id !== existingLayer.id);
              state.selectedLayerId = "base";
            }
            if (state.activeTab === "layers") syncInspectorUI();
            scheduleRender();
          }
          return;
        }
        if (val) {
          pushHistory();
          const layer = {
            id: makeId(), type: asCallout ? "callout" : "text", name: `${asCallout ? "Callout" : "Text"}: ${val.slice(0, 28)}`,
            text: val, x: pt.x, y: pt.y,
            color: state.color, fontSize: state.textSize, bold: state.textBold, pill: state.textPill,
            opacity: 1, blend: "source-over", visible: true
          };
          state.layers.push(layer);
          state.selectedLayerId = layer.id;
          if (state.activeTab === "layers") syncInspectorUI();
          scheduleRender();
        }
      };
      ["pointerdown", "mousedown", "click"].forEach((evt) => {
        ed.addEventListener(evt, (ev) => ev.stopPropagation());
      });
      ed.addEventListener("keydown", (ev) => {
        ev.stopPropagation();
        if (ev.key === "Escape") { ev.preventDefault(); finish(false); }
        else if (ev.key === "Enter" && !ev.shiftKey) { ev.preventDefault(); finish(true); }
      });
      ed.addEventListener("blur", () => {
        if (done) return;
        // Ignore immediate synthetic blur emitted by browser focus transition right after canvas pointerdown.
        if (performance.now() - openedAt < 220) {
          requestAnimationFrame(() => { if (!done && ed.isConnected) ed.focus({ preventScroll: true }); });
          return;
        }
        finish(true);
      });
      ed.focus({ preventScroll: true });
      if (existingLayer) ed.select();
      requestAnimationFrame(() => { if (!done && ed.isConnected) ed.focus({ preventScroll: true }); });
    }

    function applyCrop() {
      if (!activeCropDraft) return;
      const t = getTransformedDimensions();
      const x = Math.max(0, Math.min(activeCropDraft.x1, activeCropDraft.x2));
      const y = Math.max(0, Math.min(activeCropDraft.y1, activeCropDraft.y2));
      const w = Math.max(16, Math.min(t.w - x, Math.abs(activeCropDraft.x2 - activeCropDraft.x1)));
      const h = Math.max(16, Math.min(t.h - y, Math.abs(activeCropDraft.y2 - activeCropDraft.y1)));
      pushHistory();
      state.transform.crop = { x: Math.round(t.sx + x), y: Math.round(t.sy + y), w: Math.round(w), h: Math.round(h) };
      activeCropDraft = null;
      filteredDirty = true;
      setTool("select");
      showToast(`Cropped to ${Math.round(w)} × ${Math.round(h)}`);
    }

    canvas.addEventListener("pointerdown", (e) => {
      if (e.button !== 0) return;
      const pt = pointerToImage(e);

      if (state.tool === "dropper") {
        const px = ctx.getImageData(
          Math.max(0, Math.min(canvas.width - 1, Math.round(((e.clientX - canvas.getBoundingClientRect().left) / Math.max(1, canvas.getBoundingClientRect().width)) * canvas.width))),
          Math.max(0, Math.min(canvas.height - 1, Math.round(((e.clientY - canvas.getBoundingClientRect().top) / Math.max(1, canvas.getBoundingClientRect().height)) * canvas.height))),
          1, 1
        ).data;
        const hex = "#" + [px[0], px[1], px[2]].map((n) => n.toString(16).padStart(2, "0")).join("").toUpperCase();
        state.color = hex;
        navigator.clipboard?.writeText(hex).catch(() => {});
        showToast(`Picked ${hex} (copied)`);
        renderToolOptions();
        return;
      }

      if (state.tool === "eraser") {
        const hit = hitTestLayer(pt);
        if (hit) deleteLayer(hit.id);
        return;
      }

      if (state.tool === "select") {
        const hit = hitTestLayer(pt);
        if (hit) {
          pushHistory();
          let target = hit;
          if (e.altKey) {
            target = cloneLayerWithNewId(hit);
            state.layers.push(target);
            showToast("Duplicated layer");
          }
          state.selectedLayerId = target.id;
          dragState = {
            mode: "move",
            layer: target,
            startPt: pt,
            originSnapshot: JSON.parse(JSON.stringify(target))
          };
          layerQuickBar.style.display = "none";
          canvas.setPointerCapture(e.pointerId);
          if (state.activeTab === "layers") syncInspectorUI();
          scheduleRender();
        } else {
          state.selectedLayerId = "base";
          if (state.activeTab === "layers") syncInspectorUI();
          scheduleRender();
        }
        return;
      }

      if (state.tool === "text" || state.tool === "callout") {
        e.preventDefault();
        e.stopPropagation();
        const hit = hitTestLayer(pt);
        if (hit && (hit.type === "text" || hit.type === "callout")) {
          openInlineTextEditor(pt, e, hit.type === "callout", hit);
          return;
        }
        const asCallout = state.tool === "callout";
        openInlineTextEditor(pt, e, asCallout, null);
        return;
      }

      if (state.tool === "step") {
        pushHistory();
        const num = state.layers.filter((l) => l.type === "step").length + 1;
        const layer = {
          id: makeId(), type: "step", name: `Step ${num}`, number: num,
          x: pt.x, y: pt.y, color: state.color, opacity: 1, blend: "source-over", visible: true
        };
        state.layers.push(layer);
        state.selectedLayerId = layer.id;
        if (state.activeTab === "layers") syncInspectorUI();
        scheduleRender();
        return;
      }

      if (state.tool === "crop") {
        activeCropDraft = { x1: pt.x, y1: pt.y, x2: pt.x, y2: pt.y };
        dragState = { mode: "crop" };
        canvas.setPointerCapture(e.pointerId);
        return;
      }

      pushHistory();
      let layer;
      if (state.tool === "brush" || state.tool === "highlighter") {
        layer = {
          id: makeId(), type: state.tool,
          name: state.tool === "brush" ? "Brush stroke" : "Highlight",
          color: state.color, width: state.tool === "highlighter" ? Math.max(14, state.strokeWidth * 2) : state.strokeWidth,
          points: [pt], opacity: 1, blend: "source-over", visible: true
        };
      } else {
        const names = { arrow: "Arrow", rect: "Rectangle", ellipse: "Ellipse", redact: "Redaction", spotlight: "Spotlight", loupe: "Magnifier Loupe" };
        layer = {
          id: makeId(), type: state.tool, name: names[state.tool] || state.tool,
          x1: pt.x, y1: pt.y, x2: pt.x, y2: pt.y,
          color: state.color, width: state.strokeWidth, filled: state.fillShape, mode: state.redactMode, zoom: state.loupeZoom,
          opacity: 1, blend: "source-over", visible: true
        };
      }
      state.layers.push(layer);
      state.selectedLayerId = layer.id;
      dragState = { mode: "draw", layer };
      canvas.setPointerCapture(e.pointerId);
      scheduleRender();
    });

    canvas.addEventListener("pointermove", (e) => {
      if (!dragState) return;
      const pt = pointerToImage(e);
      if (dragState.mode === "move") {
        const l = dragState.layer;
        const orig = dragState.originSnapshot;
        let dx = pt.x - dragState.startPt.x;
        let dy = pt.y - dragState.startPt.y;
        // Reset geometry from snapshot before applying delta so snapping never drifts.
        if (orig.points) l.points = orig.points.map((p) => ({ x: p.x + dx, y: p.y + dy }));
        if (orig.x != null) { l.x = orig.x + dx; l.y = orig.y + dy; }
        if (orig.x1 != null) { l.x1 = orig.x1 + dx; l.y1 = orig.y1 + dy; l.x2 = orig.x2 + dx; l.y2 = orig.y2 + dy; }

        activeSnapGuides = { x: false, y: false };
        if (!e.shiftKey && !e.metaKey) {
          const m = computeOutputMetrics(1);
          const b = layerBounds(l);
          if (b) {
            const thresh = 6 / Math.max(0.25, stageScale);
            const cx = b.x + b.w / 2;
            const cy = b.y + b.h / 2;
            if (Math.abs(cx - m.imgW / 2) <= thresh) {
              shiftLayer(l, m.imgW / 2 - cx, 0);
              activeSnapGuides.x = true;
            }
            if (Math.abs(cy - m.imgH / 2) <= thresh) {
              shiftLayer(l, 0, m.imgH / 2 - cy);
              activeSnapGuides.y = true;
            }
          }
        }
      } else if (dragState.mode === "crop" && activeCropDraft) {
        activeCropDraft.x2 = pt.x;
        activeCropDraft.y2 = pt.y;
      } else if (dragState.mode === "draw") {
        if (dragState.layer.points) dragState.layer.points.push(pt);
        else { dragState.layer.x2 = pt.x; dragState.layer.y2 = pt.y; }
      }
      scheduleRender();
    });

    canvas.addEventListener("dblclick", (e) => {
      if (!["select", "text", "callout"].includes(state.tool)) return;
      const pt = pointerToImage(e);
      const hit = hitTestLayer(pt);
      if (hit && (hit.type === "text" || hit.type === "callout")) {
        e.preventDefault();
        e.stopPropagation();
        openInlineTextEditor(pt, e, hit.type === "callout", hit);
      }
    });

    canvas.addEventListener("pointerup", () => {
      if (!dragState) return;
      const finished = dragState;
      dragState = null;
      activeSnapGuides = { x: false, y: false };
      if (finished.mode === "draw" && state.activeTab === "layers") syncInspectorUI();
      scheduleRender();
    });

    // Space + Drag smooth canvas panning
    viewport.addEventListener("pointerdown", (e) => {
      if (!spaceHeld || e.button !== 0) return;
      e.preventDefault();
      e.stopPropagation();
      panState = { x: e.clientX, y: e.clientY, sl: viewport.scrollLeft, st: viewport.scrollTop };
      canvasShell.classList.add("cursor-grabbing");
      viewport.setPointerCapture(e.pointerId);
    }, true);
    viewport.addEventListener("pointermove", (e) => {
      if (!panState) return;
      viewport.scrollLeft = panState.sl - (e.clientX - panState.x);
      viewport.scrollTop = panState.st - (e.clientY - panState.y);
    });
    viewport.addEventListener("pointerup", () => {
      if (!panState) return;
      panState = null;
      canvasShell.classList.remove("cursor-grabbing");
    });

    viewport.addEventListener("wheel", (e) => {
      if (e.metaKey || e.ctrlKey) {
        e.preventDefault();
        setZoom(state.zoom * (e.deltaY < 0 ? 1.12 : 0.89));
      }
    }, { passive: false });
    window.addEventListener("resize", () => { if (state.fitMode) scheduleRender(); });
    window.addEventListener("keyup", (e) => {
      if (e.key === " ") {
        spaceHeld = false;
        panState = null;
        canvasShell.classList.remove("cursor-grab", "cursor-grabbing");
      }
    });
    window.addEventListener("keydown", (e) => {
      if (e.target.matches("input, textarea, select")) return;
      if (e.key === " " && !e.metaKey && !e.ctrlKey) {
        e.preventDefault();
        if (!spaceHeld) { spaceHeld = true; canvasShell.classList.add("cursor-grab"); }
        return;
      }
      const mod = e.metaKey || e.ctrlKey;
      if (e.key === "?") { openShortcutsModal("photo"); return; }
      if (mod && e.key.toLowerCase() === "z") { e.preventDefault(); e.shiftKey ? redo() : undo(); return; }
      if (mod && e.key.toLowerCase() === "s") { e.preventDefault(); exportBtn.click(); return; }
      if (mod && e.key.toLowerCase() === "c" && !(window.getSelection && window.getSelection().toString())) { e.preventDefault(); copyTopBtn.click(); return; }
      if (e.key === "\\") { state.compare = !state.compare; compareBtn.classList.toggle("is-active", state.compare); syncCompareUI(); scheduleRender(); return; }
      if (e.key === "Enter" && state.tool === "crop" && activeCropDraft) { applyCrop(); return; }
      if (e.key === "Escape" && state.tool === "crop") { activeCropDraft = null; setTool("select"); return; }
      if ((e.key === "Backspace" || e.key === "Delete") && state.selectedLayerId !== "base") { deleteLayer(state.selectedLayerId); return; }
      if (state.selectedLayerId !== "base" && ["ArrowLeft", "ArrowRight", "ArrowUp", "ArrowDown"].includes(e.key)) {
        e.preventDefault();
        const sel = state.layers.find((l) => l.id === state.selectedLayerId);
        if (sel) {
          const step = e.shiftKey ? 10 : 1;
          shiftLayer(sel, e.key === "ArrowLeft" ? -step : (e.key === "ArrowRight" ? step : 0),
                     e.key === "ArrowUp" ? -step : (e.key === "ArrowDown" ? step : 0));
          scheduleRender();
        }
        return;
      }
      if (e.key === "0") { state.fitMode = true; scheduleRender(); return; }
      if (e.key === "1") { state.fitMode = false; state.zoom = 1; scheduleRender(); return; }
      const map = { v: "select", b: "brush", h: "highlighter", a: "arrow", r: "rect", e: "ellipse", t: "text", c: "callout", m: "loupe", n: "step", p: "redact", s: "spotlight", k: "crop", i: "dropper", x: "eraser" };
      if (!mod && map[e.key.toLowerCase()]) setTool(map[e.key.toLowerCase()]);
    });

    installCommandPalette(() => [
      { group: "Actions", label: "Save / Export image", shortcut: "⌘S", icon: Icons.save, run: () => exportBtn.click() },
      { group: "Actions", label: "Copy PNG to clipboard", shortcut: "⌘C", icon: Icons.copy, run: () => copyTopBtn.click() },
      { group: "Actions", label: "Share or create public link", icon: Icons.share, run: () => openShare() },
      { group: "Actions", label: "Undo", shortcut: "⌘Z", icon: Icons.undo, run: undo },
      { group: "Actions", label: "Redo", shortcut: "⇧⌘Z", icon: Icons.redo, run: redo },
      { group: "Actions", label: "Toggle before / after compare", shortcut: "\\", icon: Icons.split, run: () => compareBtn.click() },
      { group: "Actions", label: "Reset color adjustments", icon: Icons.rotate, run: () => {
        pushHistory();
        Object.assign(state.adj, { exposure: 0, brightness: 0, contrast: 0, saturation: 0, vibrance: 0, warmth: 0, tint: 0, highlights: 0, shadows: 0, sharpen: 0, clarity: 0, fade: 0, vignette: 0, grain: 0, splitStrength: 0, curve: [0, 0.25, 0.5, 0.75, 1] });
        filteredDirty = true; syncInspectorUI(); scheduleRender(); showToast("Adjustments reset");
      } },
      ...TOOLS.map((t) => ({ group: "Tools", label: `Tool: ${t.label}`, icon: Icons[t.icon], run: () => setTool(t.id) })),
      ...COLOR_LOOKS.map((lk) => ({ group: "Color looks", label: `Look: ${lk.name}`, run: () => {
        pushHistory();
        Object.assign(state.adj, { exposure: 0, brightness: 0, contrast: 0, saturation: 0, vibrance: 0, warmth: 0, tint: 0, highlights: 0, shadows: 0, sharpen: 0, clarity: 0, fade: 0, vignette: 0, grain: 0, splitStrength: 0 }, lk.vals);
        state.look = lk.id;
        filteredDirty = true; syncInspectorUI(); scheduleRender(); showToast(`Applied ${lk.name}`);
      } })),
      { group: "View", label: "Zoom to Fit", shortcut: "0", run: () => { state.fitMode = true; scheduleRender(); } },
      { group: "View", label: "Zoom to 100%", shortcut: "1", run: () => { state.fitMode = false; state.zoom = 1; scheduleRender(); } },
      { group: "View", label: `Switch to ${state.complexity === "simple" ? "Advanced" : "Simple"} mode`, run: () => {
        state.complexity = state.complexity === "simple" ? "advanced" : "simple";
        modeSwitch.setMode(state.complexity);
        applyComplexityMode();
      } },
      { group: "View", label: "Toggle light / dark theme", icon: Icons.sun, run: () => { toggleTheme(); syncThemeIcon(); syncInspectorUI(); } },
      { group: "View", label: "Keyboard shortcuts", shortcut: "?", icon: Icons.help, run: () => openShortcutsModal("photo") },
      { group: "Navigate", label: "Back to Library", icon: Icons.arrowLeft, run: () => { location.href = "/"; } }
    ]);

    sourceImg.onload = () => {
      autoColors = extractDominantColors(sourceImg);
      dimReadout.textContent = `${sourceImg.naturalWidth} × ${sourceImg.naturalHeight}`;
      filteredDirty = true;
      scheduleRender();
    };
    sourceImg.src = session.mediaURL;
  };
})();
