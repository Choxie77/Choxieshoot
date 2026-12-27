/* Choxieshoot Browser Studio — Photo Studio (Mini-Photoshop engine) */
(function () {
  "use strict";

  const {
    Icons, el, showToast, toggleTheme, API, openShareModal, openShortcutsModal,
    triggerDownload, createSliderRow, createSwitchRow, createSegments
  } = window.CSStudio;

  const COLOR_LOOKS = [
    { id: "original", name: "Original", chip: "linear-gradient(135deg,#2d3836,#6d857f)", vals: {} },
    { id: "crisp", name: "Crisp UI", chip: "linear-gradient(135deg,#1d2d2a,#2bc4ae)", vals: { contrast: 16, sharpen: 38, saturation: 8, exposure: 4 } },
    { id: "matte", name: "Editorial Matte", chip: "linear-gradient(135deg,#3f3d39,#b8afa2)", vals: { contrast: -10, shadows: 22, saturation: -18, warmth: 12, grain: 14 } },
    { id: "noir", name: "Noir Mono", chip: "linear-gradient(135deg,#141414,#a8a8a8)", vals: { saturation: -100, contrast: 28, shadows: -12, vignette: 24 } },
    { id: "warm", name: "Warm Film", chip: "linear-gradient(135deg,#5a3a26,#f2b880)", vals: { warmth: 26, contrast: 8, saturation: 6, vignette: 18, grain: 16 } },
    { id: "cool", name: "Cool Studio", chip: "linear-gradient(135deg,#1d2e38,#6ea8c9)", vals: { warmth: -22, contrast: 14, highlights: 10, sharpen: 20 } },
    { id: "high", name: "High Contrast", chip: "linear-gradient(135deg,#0f1413,#eef4f2)", vals: { contrast: 42, exposure: 6, saturation: 10, sharpen: 24 } },
    { id: "vivid", name: "Vivid", chip: "linear-gradient(135deg,#1c4d44,#ff7a59)", vals: { saturation: 34, contrast: 14, brightness: 4, sharpen: 16 } }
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
    { id: "step", icon: "step", label: "Numbered Step (N)" },
    { id: "redact", icon: "redact", label: "Redact Pixelate / Blur (P)" },
    { id: "spotlight", icon: "spotlight", label: "Spotlight Focus (S)" },
    { id: "crop", icon: "crop", label: "Crop (K)" },
    { id: "dropper", icon: "dropper", label: "Eyedropper (I)" },
    { id: "eraser", icon: "eraser", label: "Eraser (X)" }
  ];

  const SWATCHES = ["#FF5E57", "#FF9F43", "#FECA57", "#2BC4AE", "#48DBFB", "#FFFFFF", "#101615"];

  const DEFAULT_ADJ = {
    exposure: 0, brightness: 0, contrast: 0, highlights: 0, shadows: 0,
    saturation: 0, warmth: 0, hue: 0, sharpen: 0, vignette: 0, grain: 0, blur: 0
  };

  function cloneState(s) {
    return JSON.parse(JSON.stringify(s));
  }

  function makeId() {
    return Math.random().toString(36).slice(2, 10);
  }

  window.mountPhotoStudio = function (root, session) {
    const state = {
      adj: { ...DEFAULT_ADJ },
      look: "original",
      frame: {
        aspect: "auto", padding: 0, radius: 0, shadow: 36,
        chrome: "none", tiltX: 0, tiltY: 0, backdrop: "transparent", customColor: "#2BC4AE"
      },
      transform: { rotation: 0, straighten: 0, flipH: false, flipV: false, crop: null },
      layers: [],
      baseVisible: true,
      baseOpacity: 1,
      tool: "select",
      color: "#2BC4AE",
      strokeWidth: 4,
      fillShape: false,
      redactMode: "pixelate",
      textSize: 28,
      textBold: true,
      textPill: true,
      selectedLayerId: "base",
      activeTab: "adjust",
      zoom: 1,
      fitMode: true,
      compare: false,
      comparePos: 0.5,
      exportFormat: "png",
      exportQuality: 0.92,
      exportScale: 1
    };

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
    const compareBtn = el("button", { class: "btn btn-sm", text: "Compare", "data-tip": "Before / After slider (\\)", onClick: () => { state.compare = !state.compare; compareBtn.classList.toggle("is-active", state.compare); syncCompareUI(); scheduleRender(); } });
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
    const themeBtn = el("button", { class: "btn btn-ghost btn-icon", "aria-label": "Toggle theme", "data-tip": "Switch light / dark theme", onClick: () => { toggleTheme(); syncThemeIcon(); } });
    const shareBtn = el("button", { class: "btn", html: `${Icons.share}<span>Share</span>`, onClick: openShare });
    const exportBtn = el("button", { class: "btn btn-primary", html: `${Icons.save}<span>Save</span>`, onClick: () => { state.activeTab = "export"; syncTabs(); } });

    function syncThemeIcon() {
      themeBtn.innerHTML = document.documentElement.getAttribute("data-theme") === "light" ? Icons.moon : Icons.sun;
    }
    syncThemeIcon();
    function syncUndoBtns() {
      undoBtn.disabled = !undoStack.length;
      redoBtn.disabled = !redoStack.length;
    }
    syncUndoBtns();

    const topbar = el("header", { class: "topbar" }, [
      el("div", { class: "topbar-group" }, [
        el("span", { class: "brand-mark", html: `${Icons.aperture}<span>Studio</span>` }),
        el("span", { class: "bar-divider" }),
        titleInput,
        dimReadout
      ]),
      el("div", { class: "topbar-group" }, [
        undoBtn, redoBtn, compareBtn,
        el("span", { class: "bar-divider" }),
        helpBtn, themeBtn, copyTopBtn, shareBtn, exportBtn
      ])
    ]);

    // Tool Rail
    const railBtns = {};
    const rail = el("nav", { class: "tool-rail", "aria-label": "Editing tools" });
    TOOLS.forEach((t, idx) => {
      if (idx === 10) rail.appendChild(el("span", { class: "rail-sep" }));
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
    });

    function setTool(id) {
      if (state.tool === "crop" && id !== "crop") activeCropDraft = null;
      state.tool = id;
      Object.keys(railBtns).forEach((k) => railBtns[k].classList.toggle("is-active", k === id));
      canvasShell.className = "photo-canvas-shell" + (id === "select" ? " cursor-default" : (id === "text" ? " cursor-text" : ""));
      renderToolOptions();
      scheduleRender();
    }

    // Tool Options Strip
    const optStrip = el("div", { class: "tool-options-strip" });
    function renderToolOptions() {
      optStrip.innerHTML = "";
      if (["brush", "highlighter", "arrow", "rect", "ellipse", "text", "step"].includes(state.tool)) {
        const sw = el("div", { class: "swatch-row" });
        SWATCHES.forEach((c) => {
          sw.appendChild(el("button", {
            type: "button",
            class: state.color.toLowerCase() === c.toLowerCase() ? "swatch is-active" : "swatch",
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
      if (state.tool === "text") {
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
      }
      if (state.tool === "crop") {
        optStrip.appendChild(el("span", { class: "control-label", text: "Drag a crop box on the image" }));
        optStrip.appendChild(el("button", { class: "btn btn-sm btn-primary", text: "Apply crop", onClick: applyCrop }));
        if (state.transform.crop) {
          optStrip.appendChild(el("button", { class: "btn btn-sm", text: "Reset crop", onClick: () => { pushHistory(); state.transform.crop = null; activeCropDraft = null; filteredDirty = true; scheduleRender(); renderToolOptions(); } }));
        }
      }
      if (state.tool === "dropper") {
        const hex = state.color.toUpperCase();
        const r = parseInt(hex.slice(1, 3), 16) || 0;
        const g = parseInt(hex.slice(3, 5), 16) || 0;
        const b = parseInt(hex.slice(5, 7), 16) || 0;
        optStrip.appendChild(el("div", { class: "eyedropper-readout" }, [
          el("span", { class: "preset-chip", style: { background: hex } }),
          el("span", { text: `${hex}   rgb(${r}, ${g}, ${b})` })
        ]));
        optStrip.appendChild(el("span", { class: "bar-divider" }));
        optStrip.appendChild(el("span", { class: "helper-note", text: "Click any pixel to copy its HEX color." }));
      }
      if (optStrip.children.length === 0) {
        const tipMap = {
          select: "Drag layers to move. Use Arrow keys to nudge (Shift = 10px), Delete to remove.",
          spotlight: "Drag to highlight a focus area while dimming the rest of the screenshot.",
          eraser: "Click or drag across drawn layers to remove them."
        };
        optStrip.appendChild(el("span", { class: "helper-note", text: tipMap[state.tool] || "Pick a tool from the left rail to edit." }));
      }
    }

    // Canvas Stage
    const canvas = el("canvas");
    const ctx = canvas.getContext("2d");
    const compareHandle = el("button", { type: "button", class: "compare-handle", "aria-label": "Drag to compare before and after", html: Icons.split });
    const compareDivider = el("div", { class: "compare-divider", style: { display: "none" } }, [compareHandle]);
    const beforeTag = el("span", { class: "compare-tag before", text: "Before", style: { display: "none" } });
    const afterTag = el("span", { class: "compare-tag after", text: "After", style: { display: "none" } });
    const canvasShell = el("div", { class: "photo-canvas-shell cursor-default" }, [canvas, compareDivider, beforeTag, afterTag]);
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

    const zoomReadout = el("span", { class: "hud-readout", text: "Fit" });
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
      syncInspectorUI();
    }

    function syncInspectorUI() {
      inspectorBody.innerHTML = "";
      if (state.activeTab === "adjust") buildAdjustTab();
      else if (state.activeTab === "frame") buildFrameTab();
      else if (state.activeTab === "layers") buildLayersTab();
      else buildExportTab();
    }

    function buildAdjustTab() {
      const lookGrid = el("div", { class: "preset-grid" });
      COLOR_LOOKS.forEach((look) => {
        lookGrid.appendChild(el("button", {
          type: "button",
          class: state.look === look.id ? "preset-btn is-active" : "preset-btn",
          onClick: () => {
            pushHistory();
            state.look = look.id;
            state.adj = { ...DEFAULT_ADJ, ...look.vals };
            filteredDirty = true;
            syncInspectorUI();
            scheduleRender();
          }
        }, [
          el("span", { class: "preset-chip", style: { background: look.chip } }),
          el("span", { text: look.name })
        ]));
      });
      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("div", { class: "section-head" }, [
          el("h3", { class: "section-title", text: "Color looks" }),
          el("button", {
            class: "btn btn-ghost btn-sm", text: "Reset all",
            onClick: () => { pushHistory(); state.look = "original"; state.adj = { ...DEFAULT_ADJ }; filteredDirty = true; syncInspectorUI(); scheduleRender(); }
          })
        ]),
        lookGrid
      ]));

      const lightSec = el("div", { class: "inspector-section" }, [el("h3", { class: "section-title", text: "Light & tone" })]);
      [
        ["exposure", "Exposure", -100, 100],
        ["brightness", "Brightness", -100, 100],
        ["contrast", "Contrast", -100, 100],
        ["highlights", "Highlights", -100, 100],
        ["shadows", "Shadows", -100, 100]
      ].forEach(([key, label, min, max]) => {
        lightSec.appendChild(createSliderRow({
          label, min, max, value: state.adj[key], defaultValue: 0,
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
          label, min, max, unit, value: state.adj[key], defaultValue: 0,
          onInput: (v) => { state.adj[key] = v; state.look = "custom"; filteredDirty = true; scheduleRender(); },
          onChange: () => pushHistory()
        }));
      });
      inspectorBody.appendChild(colorSec);
    }

    function buildFrameTab() {
      const aspectSelect = el("select", {
        class: "select", "aria-label": "Aspect ratio",
        onChange: (e) => { pushHistory(); state.frame.aspect = e.target.value; scheduleRender(); }
      }, ASPECTS.map((a) => el("option", { value: a.value, text: a.label, selected: state.frame.aspect === a.value })));

      const bgGrid = el("div", { class: "backdrop-grid" });
      BACKDROPS.forEach((b) => {
        bgGrid.appendChild(el("button", {
          type: "button",
          class: state.frame.backdrop === b.id ? "backdrop-btn is-active" : "backdrop-btn",
          style: { background: b.id === "solid" ? state.frame.customColor : b.css },
          "aria-label": b.name,
          "data-tip": b.name,
          onClick: () => {
            pushHistory();
            state.frame.backdrop = b.id;
            if (b.id !== "transparent" && state.frame.padding === 0) state.frame.padding = 48;
            syncInspectorUI();
            scheduleRender();
          }
        }));
      });

      const customRow = state.frame.backdrop === "solid" ? el("div", { class: "control-inline" }, [
        el("span", { class: "control-label", text: "Backdrop color" }),
        el("input", {
          type: "color", value: state.frame.customColor,
          style: { width: "44px", height: "24px", border: "0", background: "transparent", cursor: "pointer" },
          onInput: (e) => { state.frame.customColor = e.target.value; scheduleRender(); }
        })
      ]) : null;

      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("h3", { class: "section-title", text: "Canvas & mockup" }),
        el("div", { class: "control-row" }, [el("span", { class: "control-label", text: "Aspect ratio" }), aspectSelect]),
        el("span", { class: "control-label", text: "Backdrop" }),
        bgGrid,
        customRow,
        createSliderRow({ label: "Padding", min: 0, max: 160, unit: "px", value: state.frame.padding, defaultValue: 0, onInput: (v) => { state.frame.padding = v; scheduleRender(); }, onChange: () => pushHistory() }),
        createSliderRow({ label: "Corner radius", min: 0, max: 36, unit: "px", value: state.frame.radius, defaultValue: 0, onInput: (v) => { state.frame.radius = v; scheduleRender(); }, onChange: () => pushHistory() }),
        createSliderRow({ label: "Shadow", min: 0, max: 100, unit: "%", value: state.frame.shadow, defaultValue: 36, onInput: (v) => { state.frame.shadow = v; scheduleRender(); }, onChange: () => pushHistory() }),
        el("div", { class: "control-row" }, [
          el("span", { class: "control-label", text: "Window frame" }),
          createSegments([
            { label: "None", value: "none" },
            { label: "Hairline", value: "minimal" },
            { label: "macOS", value: "macos" }
          ], state.frame.chrome, (v) => { pushHistory(); state.frame.chrome = v; scheduleRender(); })
        ]),
        createSliderRow({ label: "3D Tilt X", min: -16, max: 16, unit: "°", value: state.frame.tiltX, defaultValue: 0, onInput: (v) => { state.frame.tiltX = v; scheduleRender(); } }),
        createSliderRow({ label: "3D Tilt Y", min: -16, max: 16, unit: "°", value: state.frame.tiltY, defaultValue: 0, onInput: (v) => { state.frame.tiltY = v; scheduleRender(); } })
      ]));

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

    function buildLayersTab() {
      const list = el("div", { class: "layer-list" });
      const reversed = [...state.layers].reverse();
      reversed.forEach((layer) => {
        const isSel = state.selectedLayerId === layer.id;
        list.appendChild(el("div", {
          class: `layer-item${isSel ? " is-active" : ""}${layer.visible === false ? " is-hidden" : ""}`,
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
            "aria-label": "Move up",
            html: Icons.up,
            onClick: (e) => { e.stopPropagation(); moveLayer(layer.id, 1); }
          }),
          el("button", {
            class: "btn btn-ghost btn-icon btn-sm",
            "aria-label": "Move down",
            html: Icons.down,
            onClick: (e) => { e.stopPropagation(); moveLayer(layer.id, -1); }
          }),
          el("button", {
            class: "btn btn-ghost btn-icon btn-sm",
            "aria-label": "Delete layer",
            html: Icons.trash,
            onClick: (e) => { e.stopPropagation(); deleteLayer(layer.id); }
          })
        ]));
      });
      // Base layer always at bottom
      list.appendChild(el("div", {
        class: `layer-item${state.selectedLayerId === "base" ? " is-active" : ""}${!state.baseVisible ? " is-hidden" : ""}`,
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
        }, ["source-over", "multiply", "screen", "overlay", "darken", "lighten"].map((m) =>
          el("option", { value: m, text: m === "source-over" ? "Normal" : m[0].toUpperCase() + m.slice(1), selected: (sel.blend || "source-over") === m })
        ));
        inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
          el("h3", { class: "section-title", text: sel.name || "Selected layer" }),
          createSliderRow({ label: "Opacity", min: 5, max: 100, unit: "%", value: Math.round((sel.opacity ?? 1) * 100), defaultValue: 100, onInput: (v) => { sel.opacity = v / 100; scheduleRender(); } }),
          el("div", { class: "control-row" }, [el("span", { class: "control-label", text: "Blend mode" }), blendSel]),
          el("div", { class: "share-row" }, [
            el("button", { class: "btn btn-sm", style: { flex: "1" }, text: "Duplicate", onClick: () => duplicateLayer(sel.id) }),
            el("button", { class: "btn btn-sm btn-danger", style: { flex: "1" }, text: "Delete", onClick: () => deleteLayer(sel.id) })
          ])
        ]));
      } else {
        inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
          el("h3", { class: "section-title", text: "Base Screenshot" }),
          createSliderRow({ label: "Opacity", min: 0, max: 100, unit: "%", value: Math.round(state.baseOpacity * 100), defaultValue: 100, onInput: (v) => { state.baseOpacity = v / 100; scheduleRender(); } })
        ]));
      }
    }

    function buildExportTab() {
      const folderName = session.saveFolderName || "Desktop";
      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("h3", { class: "section-title", text: "Export image" }),
        el("div", { class: "control-row" }, [
          el("span", { class: "control-label", text: "Format" }),
          createSegments([
            { label: "PNG", value: "png" },
            { label: "JPEG", value: "jpg" },
            { label: "WebP", value: "webp" }
          ], state.exportFormat, (v) => { state.exportFormat = v; syncInspectorUI(); })
        ]),
        state.exportFormat !== "png" ? createSliderRow({
          label: "Quality", min: 40, max: 100, unit: "%", value: Math.round(state.exportQuality * 100), defaultValue: 92,
          onInput: (v) => { state.exportQuality = v / 100; }
        }) : null,
        el("div", { class: "control-row" }, [
          el("span", { class: "control-label", text: "Scale" }),
          createSegments([
            { label: "1×", value: 1 },
            { label: "2×", value: 2 }
          ], state.exportScale, (v) => { state.exportScale = v; })
        ])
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
        el("button", {
          class: "btn btn-block",
          html: `${Icons.download}<span>Download file</span>`,
          onClick: async () => {
            const blob = await renderExportBlob();
            triggerDownload(blob, `${(session.title || "choxieshoot").replace(/[^\w\-]+/g, "-")}.${state.exportFormat}`);
            showToast("Download started");
          }
        }),
        el("button", {
          class: "btn btn-block",
          html: `${Icons.copy}<span>Copy to clipboard</span>`,
          onClick: async () => {
            try {
              const blob = await renderExportBlob("png");
              await navigator.clipboard.write([new ClipboardItem({ "image/png": blob })]);
              showToast("Image copied to clipboard");
            } catch { showToast("Clipboard copy blocked by browser — use Save instead.", true); }
          }
        }),
        el("button", {
          class: "btn btn-block",
          html: `${Icons.link}<span>Generate share link</span>`,
          onClick: openShare
        })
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
    syncInspectorUI();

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

      // Pixel pass only when warmth / highlights / shadows / grain / sharpen are active
      const needPixels = state.adj.warmth !== 0 || state.adj.highlights !== 0 || state.adj.shadows !== 0 || state.adj.grain > 0 || state.adj.sharpen > 0;
      if (needPixels && filteredCanvas.width * filteredCanvas.height <= 12000000) {
        const imgData = fctx.getImageData(0, 0, filteredCanvas.width, filteredCanvas.height);
        const d = imgData.data;
        const w = filteredCanvas.width, h = filteredCanvas.height;
        const warm = state.adj.warmth * 0.45;
        const hi = state.adj.highlights * 0.4;
        const sh = state.adj.shadows * 0.4;
        const grain = state.adj.grain * 0.5;

        if (warm !== 0 || hi !== 0 || sh !== 0 || grain > 0) {
          for (let i = 0; i < d.length; i += 4) {
            let r = d[i], g = d[i + 1], b = d[i + 2];
            if (warm !== 0) { r += warm; b -= warm; }
            if (hi !== 0 || sh !== 0) {
              const lum = (r * 0.299 + g * 0.587 + b * 0.114) / 255;
              const adj = hi * Math.max(0, (lum - 0.5) * 2) + sh * Math.max(0, (0.5 - lum) * 2);
              r += adj; g += adj; b += adj;
            }
            if (grain > 0) {
              const n = (Math.random() - 0.5) * grain;
              r += n; g += n; b += n;
            }
            d[i] = r < 0 ? 0 : (r > 255 ? 255 : r);
            d[i + 1] = g < 0 ? 0 : (g > 255 ? 255 : g);
            d[i + 2] = b < 0 ? 0 : (b > 255 ? 255 : b);
          }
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
      const pad = state.frame.backdrop === "transparent" && state.frame.padding === 0 ? 0 : state.frame.padding;
      const chromeH = state.frame.chrome === "macos" ? 32 : 0;
      let innerW = t.w, innerH = t.h + chromeH;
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
      const imgX = Math.round((outW - innerW) / 2);
      const imgY = Math.round((outH - innerH) / 2) + chromeH;
      const s = scaleOverride || 1;
      return { outW: outW * s, outH: outH * s, rawW: outW, rawH: outH, imgX, imgY, imgW: t.w, imgH: t.h, chromeH, scale: s };
    }

    function drawBackdrop(c, w, h) {
      const id = state.frame.backdrop;
      if (id === "transparent") return;
      if (id === "slate") { c.fillStyle = "#141A19"; c.fillRect(0, 0, w, h); }
      else if (id === "paper") { c.fillStyle = "#F2EFE9"; c.fillRect(0, 0, w, h); }
      else if (id === "obsidian") { c.fillStyle = "#080B0A"; c.fillRect(0, 0, w, h); }
      else if (id === "solid") { c.fillStyle = state.frame.customColor; c.fillRect(0, 0, w, h); }
      else if (id === "mint") {
        const g = c.createLinearGradient(0, 0, w, h);
        g.addColorStop(0, "#0D2D28"); g.addColorStop(1, "#178272");
        c.fillStyle = g; c.fillRect(0, 0, w, h);
      } else if (id === "coral") {
        const g = c.createLinearGradient(0, 0, w, h);
        g.addColorStop(0, "#3A160E"); g.addColorStop(1, "#CF4526");
        c.fillStyle = g; c.fillRect(0, 0, w, h);
      } else if (id === "grid") {
        c.fillStyle = "#0F1413"; c.fillRect(0, 0, w, h);
        c.strokeStyle = "rgba(255,255,255,0.06)"; c.lineWidth = 1;
        for (let x = 0; x < w; x += 28) { c.beginPath(); c.moveTo(x, 0); c.lineTo(x, h); c.stroke(); }
        for (let y = 0; y < h; y += 28) { c.beginPath(); c.moveTo(0, y); c.lineTo(w, y); c.stroke(); }
      }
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
      } else if (layer.type === "spotlight") {
        const x = Math.min(layer.x1, layer.x2), y = Math.min(layer.y1, layer.y2);
        const w = Math.abs(layer.x2 - layer.x1), h = Math.abs(layer.y2 - layer.y1);
        c.fillStyle = "rgba(0,0,0,0.58)";
        c.beginPath();
        c.rect(0, 0, baseSource.width, baseSource.height);
        c.rect(x, y, w, h);
        c.fill("evenodd");
        c.strokeStyle = "#2BC4AE";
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

      const frameX = m.imgX;
      const frameY = m.imgY - m.chromeH;
      const frameW = m.imgW;
      const frameH = m.imgH + m.chromeH;
      const r = state.frame.radius;

      // Drop shadow
      if (state.frame.shadow > 0) {
        c.save();
        c.shadowColor = `rgba(0,0,0,${(state.frame.shadow / 100) * 0.58})`;
        c.shadowBlur = 12 + state.frame.shadow * 0.55;
        c.shadowOffsetY = 4 + state.frame.shadow * 0.22;
        c.fillStyle = "#0F1413";
        roundedRectPath(c, frameX, frameY, frameW, frameH, r);
        c.fill();
        c.restore();
      }

      // Clipped inner frame
      c.save();
      roundedRectPath(c, frameX, frameY, frameW, frameH, r);
      c.clip();

      if (m.chromeH > 0) {
        c.fillStyle = "#1D2422";
        c.fillRect(frameX, frameY, frameW, m.chromeH);
        ["#FF5F57", "#FEBC2E", "#28C840"].forEach((col, idx) => {
          c.fillStyle = col;
          c.beginPath();
          c.arc(frameX + 18 + idx * 18, frameY + m.chromeH / 2, 5.5, 0, Math.PI * 2);
          c.fill();
        });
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

      if (state.frame.chrome === "minimal" || state.frame.chrome === "macos") {
        c.strokeStyle = "rgba(255,255,255,0.16)";
        c.lineWidth = 1;
        roundedRectPath(c, frameX + 0.5, frameY + 0.5, frameW - 1, frameH - 1, r);
        c.stroke();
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
        const maxW = Math.max(120, viewport.clientWidth - 64);
        const maxH = Math.max(120, viewport.clientHeight - 64);
        stageScale = Math.min(1, maxW / m.rawW, maxH / m.rawH);
        state.zoom = stageScale;
      } else {
        stageScale = state.zoom;
      }
      canvas.style.width = `${Math.round(m.rawW * stageScale)}px`;
      canvas.style.height = `${Math.round(m.rawH * stageScale)}px`;
      canvasShell.style.transform = (state.frame.tiltX || state.frame.tiltY)
        ? `perspective(1200px) rotateX(${state.frame.tiltX}deg) rotateY(${state.frame.tiltY}deg)`
        : "";
      zoomReadout.textContent = `${Math.round(stageScale * 100)}%`;
      dimReadout.textContent = `${Math.round(m.rawW)} × ${Math.round(m.rawH)}`;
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
        if (l.visible === false) continue;
        if (l.type === "rect" || l.type === "ellipse" || l.type === "redact" || l.type === "spotlight" || l.type === "arrow") {
          const minX = Math.min(l.x1, l.x2) - 10, maxX = Math.max(l.x1, l.x2) + 10;
          const minY = Math.min(l.y1, l.y2) - 10, maxY = Math.max(l.y1, l.y2) + 10;
          if (pt.x >= minX && pt.x <= maxX && pt.y >= minY && pt.y <= maxY) return l;
        } else if (l.type === "text") {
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
      if (l.type === "rect" || l.type === "ellipse" || l.type === "redact" || l.type === "spotlight" || l.type === "arrow") {
        const x = Math.min(l.x1, l.x2), y = Math.min(l.y1, l.y2);
        return { x, y, w: Math.max(12, Math.abs(l.x2 - l.x1)), h: Math.max(12, Math.abs(l.y2 - l.y1)) };
      }
      if (l.type === "step") return { x: l.x - 16, y: l.y - 16, w: 32, h: 32 };
      if (l.type === "text") {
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
    function openInlineTextEditor(pt, clientEvent) {
      if (activeTextEditor) { activeTextEditor.remove(); activeTextEditor = null; }
      const shellRect = canvasShell.getBoundingClientRect();
      const left = Math.max(8, Math.min(shellRect.width - 160, clientEvent.clientX - shellRect.left));
      const top = Math.max(8, Math.min(shellRect.height - 48, clientEvent.clientY - shellRect.top));
      const ed = el("textarea", {
        class: "inline-text-editor",
        placeholder: "Type text… (Enter to place)",
        style: { left: `${left}px`, top: `${top}px`, fontSize: `${Math.max(13, Math.round(state.textSize * Math.max(0.5, stageScale)))}px`, fontWeight: state.textBold ? "700" : "500" }
      });
      canvasShell.appendChild(ed);
      activeTextEditor = ed;
      let done = false;
      const finish = (commit) => {
        if (done) return;
        done = true;
        const val = ed.value.trim();
        ed.remove();
        if (activeTextEditor === ed) activeTextEditor = null;
        if (commit && val) {
          pushHistory();
          const layer = {
            id: makeId(), type: "text", name: `Text: ${val.slice(0, 18)}`,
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
      ed.addEventListener("keydown", (ev) => {
        ev.stopPropagation();
        if (ev.key === "Escape") finish(false);
        else if (ev.key === "Enter" && !ev.shiftKey) { ev.preventDefault(); finish(true); }
      });
      ed.addEventListener("blur", () => finish(true));
      requestAnimationFrame(() => ed.focus());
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
          state.selectedLayerId = hit.id;
          dragState = { mode: "move", layer: hit, last: pt };
          canvas.setPointerCapture(e.pointerId);
          if (state.activeTab === "layers") syncInspectorUI();
        } else {
          state.selectedLayerId = "base";
          if (state.activeTab === "layers") syncInspectorUI();
        }
        return;
      }

      if (state.tool === "text") {
        openInlineTextEditor(pt, e);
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
        const names = { arrow: "Arrow", rect: "Rectangle", ellipse: "Ellipse", redact: "Redaction", spotlight: "Spotlight" };
        layer = {
          id: makeId(), type: state.tool, name: names[state.tool] || state.tool,
          x1: pt.x, y1: pt.y, x2: pt.x, y2: pt.y,
          color: state.color, width: state.strokeWidth, filled: state.fillShape, mode: state.redactMode,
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
        shiftLayer(dragState.layer, pt.x - dragState.last.x, pt.y - dragState.last.y);
        dragState.last = pt;
      } else if (dragState.mode === "crop" && activeCropDraft) {
        activeCropDraft.x2 = pt.x;
        activeCropDraft.y2 = pt.y;
      } else if (dragState.mode === "draw") {
        if (dragState.layer.points) dragState.layer.points.push(pt);
        else { dragState.layer.x2 = pt.x; dragState.layer.y2 = pt.y; }
      }
      scheduleRender();
    });

    canvas.addEventListener("pointerup", () => {
      if (!dragState) return;
      const finished = dragState;
      dragState = null;
      if (finished.mode === "draw" && state.activeTab === "layers") syncInspectorUI();
      scheduleRender();
    });

    viewport.addEventListener("wheel", (e) => {
      if (e.metaKey || e.ctrlKey) {
        e.preventDefault();
        setZoom(state.zoom * (e.deltaY < 0 ? 1.12 : 0.89));
      }
    }, { passive: false });
    window.addEventListener("resize", () => { if (state.fitMode) scheduleRender(); });
    window.addEventListener("keydown", (e) => {
      if (e.target.matches("input, textarea, select")) return;
      const mod = e.metaKey || e.ctrlKey;
      if (e.key === "?") { openShortcutsModal("photo"); return; }
      if (mod && e.key.toLowerCase() === "z") { e.preventDefault(); e.shiftKey ? redo() : undo(); return; }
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
      const map = { v: "select", b: "brush", h: "highlighter", a: "arrow", r: "rect", e: "ellipse", t: "text", n: "step", p: "redact", s: "spotlight", k: "crop", i: "dropper", x: "eraser" };
      if (!mod && map[e.key.toLowerCase()]) setTool(map[e.key.toLowerCase()]);
    });

    sourceImg.onload = () => {
      dimReadout.textContent = `${sourceImg.naturalWidth} × ${sourceImg.naturalHeight}`;
      filteredDirty = true;
      scheduleRender();
    };
    sourceImg.src = session.mediaURL;
  };
})();
