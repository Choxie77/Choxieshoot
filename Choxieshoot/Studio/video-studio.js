/* Choxieshoot Browser Studio — Video Studio (Loom-style Pro Editor) */
(function () {
  "use strict";

  const {
    Icons, el, formatTime, formatClock, showToast, toggleTheme, API,
    openShareModal, openShortcutsModal, triggerDownload, createSliderRow, createSwitchRow, createSegments
  } = window.CSStudio;

  const BACKDROPS = [
    { id: "none", name: "None", css: "repeating-conic-gradient(#2a3331 0% 25%, #1d2422 0% 50%) 50% / 12px 12px" },
    { id: "slate", name: "Slate Ink", css: "#141A19" },
    { id: "coral", name: "Coral Studio", css: "linear-gradient(135deg, #3A160E 0%, #CF4526 100%)" },
    { id: "mint", name: "Choxie Mint", css: "linear-gradient(135deg, #0D2D28 0%, #178272 100%)" },
    { id: "paper", name: "Warm Paper", css: "#F2EFE9" },
    { id: "obsidian", name: "Obsidian", css: "#080B0A" }
  ];

  const VIDEO_LOOKS = [
    { id: "original", name: "Original", chip: "linear-gradient(135deg,#2a3130,#7d8986)", vals: { brightness: 0, contrast: 0, saturation: 0, warmth: 0, vignette: 0 } },
    { id: "studio", name: "Clean Studio", chip: "linear-gradient(135deg,#261c19,#ff7a59)", vals: { brightness: 6, contrast: 12, saturation: 8, warmth: 4, vignette: 0 } },
    { id: "warm", name: "Warm Creator", chip: "linear-gradient(135deg,#5a3a26,#f2b880)", vals: { brightness: 3, contrast: 8, saturation: 10, warmth: 18, vignette: 15 } },
    { id: "noir", name: "Mono", chip: "linear-gradient(135deg,#111,#a8a8a8)", vals: { brightness: 0, contrast: 24, saturation: -100, warmth: 0, vignette: 20 } }
  ];

  function clone(v) { return JSON.parse(JSON.stringify(v)); }

  function formatSRTTime(sec) {
    const ms = Math.max(0, Math.round(sec * 1000));
    const h = Math.floor(ms / 3600000);
    const m = Math.floor((ms % 3600000) / 60000);
    const s = Math.floor((ms % 60000) / 1000);
    return `${String(h).padStart(2, "0")}:${String(m).padStart(2, "0")}:${String(s).padStart(2, "0")},${String(ms % 1000).padStart(3, "0")}`;
  }

  function parseSubtitles(text) {
    const blocks = text.replace(/\r/g, "").trim().split(/\n\n+/);
    const segs = [];
    blocks.forEach((blk) => {
      const lines = blk.split("\n").map((l) => l.trim()).filter(Boolean);
      const timeLineIdx = lines.findIndex((l) => l.includes("-->"));
      if (timeLineIdx < 0) return;
      const [a, b] = lines[timeLineIdx].split("-->").map((x) => x.trim().replace(",", "."));
      const toSec = (t) => {
        const p = t.split(":").map(Number);
        if (p.length === 3) return p[0] * 3600 + p[1] * 60 + p[2];
        if (p.length === 2) return p[0] * 60 + p[1];
        return Number(t) || 0;
      };
      const start = toSec(a), end = toSec(b);
      const body = lines.slice(timeLineIdx + 1).join(" ");
      if (body && end > start) segs.push({ start, end, text: body });
    });
    return segs;
  }

  window.mountVideoStudio = function (root, session) {
    const duration = Math.max(0.1, Number(session.duration) || 10);

    // Initialize cuts from session.initialEdit if provided
    function buildInitialSegments() {
      const kept = session.initialEdit && Array.isArray(session.initialEdit.keptRanges) ? session.initialEdit.keptRanges : [];
      if (!kept.length) return [{ start: 0, end: duration, removed: false }];
      const segs = [];
      let cursor = 0;
      kept.forEach((r) => {
        if (r.start > cursor + 0.02) segs.push({ start: cursor, end: r.start, removed: true });
        segs.push({ start: r.start, end: Math.min(duration, r.end), removed: false });
        cursor = Math.min(duration, r.end);
      });
      if (cursor < duration - 0.02) segs.push({ start: cursor, end: duration, removed: true });
      return segs;
    }

    const state = {
      segments: buildInitialSegments(),
      selectedSegIdx: 0,
      speed: (session.initialEdit && session.initialEdit.speed) || 1,
      rotation: (session.initialEdit && session.initialEdit.rotation) || 0,
      muted: Boolean(session.initialEdit && session.initialEdit.muted),
      volume: (session.initialEdit && typeof session.initialEdit.volume === "number") ? session.initialEdit.volume : 1,
      loop: false,
      voiceClarity: false,
      fadeAudio: false,
      frame: { aspect: "original", padding: 24, radius: 12, shadow: 45, backdrop: "slate" },
      grade: { look: "original", brightness: 0, contrast: 0, saturation: 0, warmth: 0, vignette: 0 },
      captionsEnabled: true,
      captionStyle: "pill",
      captionSize: 20,
      captionPosition: "bottom",
      transcript: Array.isArray(session.transcript) ? clone(session.transcript) : [],
      chapters: Array.isArray(session.chapters) ? clone(session.chapters) : [],
      overlays: Array.isArray(session.overlays) ? clone(session.overlays) : [],
      zoomKeyframes: [],
      silences: [],
      silenceThreshold: 0.025,
      silenceMinDur: 0.6,
      activeTab: "transcript",
      transcriptQuery: "",
      isRendering: false,
      pickingZoomFocus: false
    };

    const undoStack = [];
    const redoStack = [];
    function pushHistory() {
      undoStack.push(clone({
        segments: state.segments, speed: state.speed, rotation: state.rotation,
        muted: state.muted, frame: state.frame, grade: state.grade,
        zoomKeyframes: state.zoomKeyframes, overlays: state.overlays
      }));
      if (undoStack.length > 40) undoStack.shift();
      redoStack.length = 0;
      syncUndoBtns();
    }
    function restoreSnap(snap) {
      Object.assign(state, clone(snap));
      applyVisualStyle();
      renderTimeline();
      syncInspectorUI();
      syncUndoBtns();
    }
    function undo() { if (undoStack.length) { redoStack.push(clone({ segments: state.segments, speed: state.speed, rotation: state.rotation, muted: state.muted, frame: state.frame, grade: state.grade, zoomKeyframes: state.zoomKeyframes, overlays: state.overlays })); restoreSnap(undoStack.pop()); } }
    function redo() { if (redoStack.length) { undoStack.push(clone({ segments: state.segments, speed: state.speed, rotation: state.rotation, muted: state.muted, frame: state.frame, grade: state.grade, zoomKeyframes: state.zoomKeyframes, overlays: state.overlays })); restoreSnap(redoStack.pop()); } }

    let audioCtx = null, gainNode = null, clarityFilter = null, decodedAudio = null, recordDest = null;
    function ensureWebAudio() {
      if (audioCtx) return;
      try {
        const AC = window.AudioContext || window.webkitAudioContext;
        if (!AC) return;
        audioCtx = new AC();
        const src = audioCtx.createMediaElementSource(video);
        clarityFilter = audioCtx.createBiquadFilter();
        clarityFilter.type = "highpass";
        clarityFilter.frequency.value = state.voiceClarity ? 110 : 10;
        gainNode = audioCtx.createGain();
        gainNode.gain.value = state.muted ? 0 : state.volume;
        recordDest = audioCtx.createMediaStreamDestination();
        src.connect(clarityFilter);
        clarityFilter.connect(gainNode);
        gainNode.connect(audioCtx.destination);
        gainNode.connect(recordDest);
      } catch {}
    }

    async function loadWaveformAsync() {
      if (!session.hasAudio) return;
      try {
        const res = await fetch(session.mediaURL);
        const buf = await res.arrayBuffer();
        const AC = window.OfflineAudioContext || window.webkitOfflineAudioContext;
        const tmp = new (window.AudioContext || window.webkitAudioContext)();
        decodedAudio = await tmp.decodeAudioData(buf);
        tmp.close().catch(() => {});
        drawWaveform();
      } catch {}
    }

    function detectSilences() {
      if (!decodedAudio) { showToast("No audio waveform available for silence detection", true); return; }
      const data = decodedAudio.getChannelData(0);
      const sr = decodedAudio.sampleRate;
      const winSize = Math.floor(sr * 0.05);
      const found = [];
      let silentStart = null;
      for (let i = 0; i < data.length; i += winSize) {
        let peak = 0;
        for (let j = i; j < Math.min(data.length, i + winSize); j++) {
          const a = Math.abs(data[j]);
          if (a > peak) peak = a;
        }
        const t = i / sr;
        if (peak < state.silenceThreshold) {
          if (silentStart === null) silentStart = t;
        } else if (silentStart !== null) {
          if (t - silentStart >= state.silenceMinDur) found.push({ start: silentStart, end: t });
          silentStart = null;
        }
      }
      if (silentStart !== null && duration - silentStart >= state.silenceMinDur) {
        found.push({ start: silentStart, end: duration });
      }
      state.silences = found;
      renderTimeline();
      showToast(found.length ? `Found ${found.length} silent pause${found.length === 1 ? "" : "s"}` : "No silences matched threshold");
    }

    function cutRange(start, end) {
      const next = [];
      state.segments.forEach((seg) => {
        if (end <= seg.start || start >= seg.end) { next.push(seg); return; }
        if (seg.start < start) next.push({ start: seg.start, end: start, removed: seg.removed });
        next.push({ start: Math.max(seg.start, start), end: Math.min(seg.end, end), removed: true });
        if (seg.end > end) next.push({ start: end, end: seg.end, removed: seg.removed });
      });
      if (next.some((s) => !s.removed && s.end - s.start > 0.05)) {
        state.segments = next.filter((s) => s.end - s.start > 0.02);
        return true;
      }
      return false;
    }

    function saveMetaPatch() {
      API.patchSession(session.id, {
        title: session.title,
        chapters: state.chapters,
        transcript: state.transcript,
        overlays: state.overlays
      }).catch(() => {});
    }

    // Build Shell
    root.className = "studio-app is-video";
    root.innerHTML = "";

    const titleInput = el("input", {
      class: "title-input",
      value: session.title || "Recording",
      "aria-label": "Video title",
      onChange: () => {
        session.title = titleInput.value.trim() || "Recording";
        document.title = `${session.title} — Choxieshoot Studio`;
        saveMetaPatch();
      }
    });
    const metaReadout = el("span", { class: "meta-readout", text: `${session.width || 0} × ${session.height || 0}  ${session.fps || 30} fps` });
    const undoBtn = el("button", { class: "btn btn-ghost btn-icon", "aria-label": "Undo", "data-tip": "Undo (⌘Z)", html: Icons.undo, onClick: undo });
    const redoBtn = el("button", { class: "btn btn-ghost btn-icon", "aria-label": "Redo", "data-tip": "Redo (⇧⌘Z)", html: Icons.redo, onClick: redo });
    const helpBtn = el("button", { class: "btn btn-ghost btn-icon", "aria-label": "Keyboard shortcuts", "data-tip": "Shortcuts (?)", html: Icons.help, onClick: () => openShortcutsModal("video") });
    const themeBtn = el("button", { class: "btn btn-ghost btn-icon", "aria-label": "Toggle theme", "data-tip": "Switch light / dark theme", onClick: () => { toggleTheme(); syncThemeIcon(); } });
    const frameShotBtn = el("button", { class: "btn btn-sm", html: `${Icons.frame}<span>Edit frame</span>`, "data-tip": "Open current frame in Photo Studio", onClick: extractFrameToPhotoStudio });
    const shareBtn = el("button", { class: "btn", html: `${Icons.share}<span>Share</span>`, onClick: openShare });
    const exportTopBtn = el("button", { class: "btn btn-primary", html: `${Icons.save}<span>Export</span>`, onClick: () => { state.activeTab = "export"; syncTabs(); } });

    function syncThemeIcon() {
      themeBtn.innerHTML = document.documentElement.getAttribute("data-theme") === "light" ? Icons.moon : Icons.sun;
    }
    syncThemeIcon();
    function syncUndoBtns() { undoBtn.disabled = !undoStack.length; redoBtn.disabled = !redoStack.length; }
    syncUndoBtns();

    const topbar = el("header", { class: "topbar" }, [
      el("div", { class: "topbar-group" }, [
        el("span", { class: "brand-mark", html: `${Icons.aperture}<span>Studio</span>` }),
        el("span", { class: "bar-divider" }),
        titleInput,
        metaReadout
      ]),
      el("div", { class: "topbar-group" }, [
        undoBtn, redoBtn, frameShotBtn,
        el("span", { class: "bar-divider" }),
        helpBtn, themeBtn, shareBtn, exportTopBtn
      ])
    ]);

    // Stage
    const video = el("video", { src: session.mediaURL, preload: "auto", playsinline: true });
    video.crossOrigin = "anonymous";
    const playBadge = el("div", { class: "video-play-badge", html: Icons.play });
    const playBtnOverlay = el("button", { type: "button", class: "video-play-overlay", "aria-label": "Play or pause", onClick: handleStageClick }, [playBadge]);
    const liveCaptionNode = el("div", { class: "live-caption", style: { display: "none" } });
    const overlayLayer = el("div", { class: "video-overlay-layer" }, [liveCaptionNode]);
    const timedOverlayNode = el("div", { class: "live-overlay-badge", style: { display: "none" } });
    const frameInner = el("div", { class: "video-frame-inner" }, [video, playBtnOverlay, overlayLayer, timedOverlayNode]);
    const frameOuter = el("div", { class: "video-frame-outer" }, [frameInner]);
    const stageWrap = el("main", { class: "video-stage-wrap stage-column" }, [frameOuter]);

    function handleStageClick(e) {
      if (state.pickingZoomFocus) {
        const r = frameInner.getBoundingClientRect();
        const fx = Math.max(0.1, Math.min(0.9, (e.clientX - r.left) / Math.max(1, r.width)));
        const fy = Math.max(0.1, Math.min(0.9, (e.clientY - r.top) / Math.max(1, r.height)));
        pushHistory();
        state.zoomKeyframes.push({
          id: Math.random().toString(36).slice(2, 8),
          start: Number(video.currentTime.toFixed(2)),
          duration: 2.5, scale: 1.5, fx, fy
        });
        state.pickingZoomFocus = false;
        showToast("Zoom keyframe added at focus point");
        renderTimeline();
        syncInspectorUI();
        return;
      }
      togglePlay();
    }

    function applyVisualStyle() {
      const bd = BACKDROPS.find((b) => b.id === state.frame.backdrop) || BACKDROPS[0];
      frameOuter.style.background = state.frame.backdrop === "none" ? "transparent" : bd.css;
      frameOuter.style.padding = `${state.frame.backdrop === "none" ? 0 : state.frame.padding}px`;
      frameInner.style.borderRadius = `${state.frame.radius}px`;
      frameOuter.style.boxShadow = state.frame.shadow > 0
        ? `0 ${6 + Math.round(state.frame.shadow * 0.25)}px ${18 + Math.round(state.frame.shadow * 0.6)}px rgba(0,0,0,${(state.frame.shadow / 100) * 0.58})`
        : "none";

      if (state.frame.aspect === "original") {
        frameInner.style.aspectRatio = `${session.width || 16} / ${session.height || 9}`;
        frameOuter.style.width = "auto";
        frameInner.style.width = "auto";
        frameInner.style.height = "min(100%, 540px)";
      } else {
        frameInner.style.aspectRatio = state.frame.aspect.replace(":", " / ");
        frameInner.style.height = "auto";
        frameInner.style.width = "100%";
        frameOuter.style.width = state.frame.aspect === "9:16" ? "min(100%, 320px)" : "min(100%, 760px)";
      }

      const b = 1 + state.grade.brightness / 100;
      const c = 1 + state.grade.contrast / 100;
      const s = Math.max(0, 1 + state.grade.saturation / 100);
      const sepia = state.grade.warmth > 0 ? state.grade.warmth / 250 : 0;
      const hue = state.grade.warmth < 0 ? state.grade.warmth * 0.35 : 0;
      video.style.filter = `brightness(${b}) contrast(${c}) saturate(${s}) sepia(${sepia}) hue-rotate(${hue}deg)`;
      video.playbackRate = state.speed;
      video.muted = state.muted;
      video.loop = state.loop;
      video.volume = Math.min(1, Math.max(0, state.volume));
      if (gainNode) gainNode.gain.value = state.muted ? 0 : state.volume;
      if (clarityFilter) clarityFilter.frequency.value = state.voiceClarity ? 110 : 10;
      if (volSlider) volSlider.value = String(Math.round((state.muted ? 0 : state.volume) * 100));
      if (volVal) volVal.textContent = `${Math.round((state.muted ? 0 : state.volume) * 100)}%`;
      if (muteBtn) muteBtn.innerHTML = (state.muted || state.volume <= 0.01) ? Icons.volumeOff : Icons.volume;
      updateKeptPill();
    }

    function updateStageOverlays() {
      const t = video.currentTime || 0;
      // Zoom keyframe
      const kf = state.zoomKeyframes.find((z) => t >= z.start && t <= z.start + z.duration);
      if (kf) {
        video.style.transformOrigin = `${(kf.fx * 100).toFixed(1)}% ${(kf.fy * 100).toFixed(1)}%`;
        video.style.transform = `scale(${kf.scale}) rotate(${state.rotation}deg)`;
      } else {
        video.style.transformOrigin = "center center";
        video.style.transform = `rotate(${state.rotation}deg)`;
      }

      // Live captions
      if (state.captionsEnabled && state.transcript.length > 0) {
        const active = state.transcript.find((seg) => t >= seg.start && t <= seg.end);
        if (active && active.text) {
          liveCaptionNode.textContent = active.text;
          liveCaptionNode.className = `live-caption style-${state.captionStyle}`;
          liveCaptionNode.style.fontSize = `${state.captionSize}px`;
          liveCaptionNode.style.display = "block";
          overlayLayer.style.justifyContent = state.captionPosition === "top" ? "flex-start" : (state.captionPosition === "center" ? "center" : "flex-end");
        } else {
          liveCaptionNode.style.display = "none";
        }
      } else {
        liveCaptionNode.style.display = "none";
      }

      // Timed callout/title overlay
      const ov = state.overlays.find((o) => t >= o.start && t <= o.end);
      if (ov && ov.text) {
        timedOverlayNode.textContent = ov.text;
        timedOverlayNode.style.display = "block";
        timedOverlayNode.style.left = "20px";
        timedOverlayNode.style.top = ov.position === "top" ? "20px" : "auto";
        timedOverlayNode.style.bottom = ov.position === "top" ? "auto" : "58px";
      } else {
        timedOverlayNode.style.display = "none";
      }

      // Highlight active transcript card
      document.querySelectorAll(".transcript-item").forEach((node) => {
        const s = Number(node.dataset.start), e = Number(node.dataset.end);
        node.classList.toggle("is-active", t >= s && t <= e);
      });
    }

    function togglePlay() {
      ensureWebAudio();
      if (audioCtx && audioCtx.state === "suspended") audioCtx.resume().catch(() => {});
      if (video.paused) video.play().catch(() => {});
      else video.pause();
    }

    video.addEventListener("play", () => {
      frameInner.classList.add("is-playing");
      playBtnDock.innerHTML = Icons.pause;
    });
    video.addEventListener("pause", () => {
      frameInner.classList.remove("is-playing");
      playBtnDock.innerHTML = Icons.play;
    });
    video.addEventListener("timeupdate", () => {
      const t = video.currentTime || 0;
      // Skip removed segments automatically during playback
      if (!video.paused) {
        const seg = state.segments.find((s) => t >= s.start && t < s.end);
        if (seg && seg.removed) {
          const nextKept = state.segments.find((s) => !s.removed && s.start >= seg.end - 0.01);
          if (nextKept) video.currentTime = nextKept.start;
          else { video.pause(); return; }
        }
      }
      timeCode.innerHTML = `${formatTime(t)} <span>/ ${formatTime(duration)}</span>`;
      playhead.style.left = `${Math.min(100, Math.max(0, (t / duration) * 100)).toFixed(3)}%`;
      updateStageOverlays();
    });

    // Inspector Tabs
    const tabDefs = [
      { id: "transcript", label: "Transcript" },
      { id: "style", label: "Style" },
      { id: "effects", label: "Effects" },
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
      if (state.activeTab === "transcript") buildTranscriptTab();
      else if (state.activeTab === "style") buildStyleTab();
      else if (state.activeTab === "effects") buildEffectsTab();
      else buildExportTab();
    }

    function buildTranscriptTab() {
      const transBtn = el("button", {
        class: "btn btn-primary btn-block",
        html: `${Icons.mic}<span>Transcribe audio</span>`,
        onClick: async () => {
          transBtn.disabled = true;
          transBtn.querySelector("span").textContent = "Transcribing…";
          try {
            const res = await API.transcribe(session.id);
            if (!res.ok) {
              showToast(res.reason || "Could not transcribe audio", true);
            } else {
              state.transcript = Array.isArray(res.segments) ? res.segments : [];
              showToast(`Transcribed ${state.transcript.length} segment${state.transcript.length === 1 ? "" : "s"}`);
              syncInspectorUI();
              updateStageOverlays();
            }
          } catch (err) { showToast(err.message, true); }
          finally {
            transBtn.disabled = false;
            const sp = transBtn.querySelector("span");
            if (sp) sp.textContent = "Transcribe audio";
          }
        }
      });

      const fileInput = el("input", {
        type: "file", accept: ".srt,.vtt,.txt", style: { display: "none" },
        onChange: async (e) => {
          const f = e.target.files[0];
          if (!f) return;
          const text = await f.text();
          const parsed = parseSubtitles(text);
          if (parsed.length) {
            state.transcript = parsed;
            saveMetaPatch();
            syncInspectorUI();
            updateStageOverlays();
            showToast(`Imported ${parsed.length} caption lines`);
          } else showToast("No valid SRT/VTT timestamps found", true);
        }
      });

      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        transBtn,
        el("div", { class: "share-row" }, [
          el("button", { class: "btn btn-sm", style: { flex: "1" }, text: "Add caption", onClick: () => {
            const s = Number(video.currentTime.toFixed(1));
            state.transcript.push({ start: s, end: Math.min(duration, Number((s + 3).toFixed(1))), text: "New caption" });
            state.transcript.sort((a, b) => a.start - b.start);
            saveMetaPatch(); syncInspectorUI(); updateStageOverlays();
          } }),
          el("button", { class: "btn btn-sm", style: { flex: "1" }, text: "Import SRT", onClick: () => fileInput.click() }),
          fileInput
        ]),
        state.transcript.length > 0 ? el("div", { class: "share-row" }, [
          el("button", { class: "btn btn-sm", style: { flex: "1" }, text: "Export SRT", onClick: () => {
            const srt = state.transcript.map((seg, i) => `${i + 1}\n${formatSRTTime(seg.start)} --> ${formatSRTTime(seg.end)}\n${seg.text}`).join("\n\n");
            triggerDownload(new Blob([srt], { type: "text/plain" }), `${(session.title || "captions")}.srt`);
          } }),
          el("button", { class: "btn btn-sm", style: { flex: "1" }, text: "Copy text", onClick: () => {
            navigator.clipboard?.writeText(state.transcript.map((s) => s.text).join(" ")).then(() => showToast("Transcript copied"));
          } })
        ]) : null
      ]));

      // Caption style controls inside a sleek collapsible disclosure so transcript lines stay front and center
      const capDetails = el("details", { class: "inspector-disclosure" }, [
        el("summary", { text: "Caption style" }),
        el("div", { class: "disclosure-body" }, [
          createSwitchRow("Burn-in captions", state.captionsEnabled, (v) => { state.captionsEnabled = v; updateStageOverlays(); }),
          createSegments([
            { label: "Minimal", value: "minimal" },
            { label: "Pill", value: "pill" },
            { label: "Bold", value: "bold" },
            { label: "Cinema", value: "cinema" }
          ], state.captionStyle, (v) => { state.captionStyle = v; updateStageOverlays(); }),
          createSliderRow({ label: "Caption size", min: 14, max: 36, unit: "px", value: state.captionSize, defaultValue: 20, onInput: (v) => { state.captionSize = v; updateStageOverlays(); } }),
          createSegments([
            { label: "Top", value: "top" },
            { label: "Center", value: "center" },
            { label: "Bottom", value: "bottom" }
          ], state.captionPosition, (v) => { state.captionPosition = v; updateStageOverlays(); })
        ])
      ]);
      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [capDetails]));

      // Search & editable transcript list
      const searchInput = el("input", {
        class: "input", placeholder: "Search transcript…", value: state.transcriptQuery,
        onInput: (e) => { state.transcriptQuery = e.target.value; renderTranscriptList(); }
      });
      const list = el("div", { class: "transcript-list" });
      function renderTranscriptList() {
        list.innerHTML = "";
        const q = state.transcriptQuery.toLowerCase();
        const items = state.transcript.filter((s) => !q || (s.text || "").toLowerCase().includes(q));
        if (!items.length) {
          list.appendChild(el("p", { class: "helper-note", text: state.transcript.length ? "No matching lines." : "Click Transcribe audio to generate editable, clickable captions." }));
          return;
        }
        items.forEach((seg) => {
          const idx = state.transcript.indexOf(seg);
          const item = el("div", { class: "transcript-item", "data-start": seg.start, "data-end": seg.end }, [
            el("div", { class: "transcript-meta" }, [
              el("button", { type: "button", class: "time-jump", text: `${formatClock(seg.start)}–${formatClock(seg.end)}`, onClick: () => { video.currentTime = seg.start; } }),
              el("div", { class: "topbar-group", style: { gap: "4px" } }, [
                el("button", {
                  type: "button", class: "btn btn-ghost btn-sm", text: "Cut clip",
                  "data-tip": "Remove this spoken moment from the video",
                  onClick: () => {
                    pushHistory();
                    if (cutRange(seg.start, seg.end)) { renderTimeline(); showToast("Removed segment from timeline"); }
                    else showToast("At least one clip must remain", true);
                  }
                }),
                el("button", {
                  type: "button", class: "btn btn-ghost btn-icon btn-sm", "aria-label": "Delete line", html: Icons.trash,
                  onClick: () => { state.transcript.splice(idx, 1); saveMetaPatch(); renderTranscriptList(); updateStageOverlays(); }
                })
              ])
            ]),
            el("textarea", {
              class: "textarea", value: seg.text,
              style: { minHeight: "42px", fontSize: "12px" },
              onInput: (e) => { seg.text = e.target.value; updateStageOverlays(); },
              onChange: () => saveMetaPatch()
            })
          ]);
          list.appendChild(item);
        });
      }
      renderTranscriptList();
      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("h3", { class: "section-title", text: "Lines" }),
        state.transcript.length > 0 ? searchInput : null,
        list
      ]));
    }

    function buildStyleTab() {
      const bdGrid = el("div", { class: "backdrop-grid" });
      BACKDROPS.forEach((b) => {
        bdGrid.appendChild(el("button", {
          type: "button",
          class: state.frame.backdrop === b.id ? "backdrop-btn is-active" : "backdrop-btn",
          style: { background: b.css },
          "aria-label": b.name,
          "data-tip": b.name,
          onClick: () => { pushHistory(); state.frame.backdrop = b.id; applyVisualStyle(); syncInspectorUI(); }
        }));
      });

      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("h3", { class: "section-title", text: "Presentation frame" }),
        createSegments([
          { label: "Orig", value: "original" },
          { label: "16:9", value: "16:9" },
          { label: "9:16", value: "9:16" },
          { label: "1:1", value: "1:1" },
          { label: "4:5", value: "4:5" }
        ], state.frame.aspect, (v) => { pushHistory(); state.frame.aspect = v; applyVisualStyle(); }),
        bdGrid,
        createSliderRow({ label: "Padding", min: 0, max: 96, unit: "px", value: state.frame.padding, defaultValue: 24, onInput: (v) => { state.frame.padding = v; applyVisualStyle(); } }),
        createSliderRow({ label: "Corner radius", min: 0, max: 32, unit: "px", value: state.frame.radius, defaultValue: 12, onInput: (v) => { state.frame.radius = v; applyVisualStyle(); } }),
        createSliderRow({ label: "Shadow", min: 0, max: 100, unit: "%", value: state.frame.shadow, defaultValue: 45, onInput: (v) => { state.frame.shadow = v; applyVisualStyle(); } })
      ]));

      const lookGrid = el("div", { class: "preset-grid" });
      VIDEO_LOOKS.forEach((lk) => {
        lookGrid.appendChild(el("button", {
          type: "button",
          class: state.grade.look === lk.id ? "preset-btn is-active" : "preset-btn",
          onClick: () => { pushHistory(); state.grade = { look: lk.id, ...lk.vals }; applyVisualStyle(); syncInspectorUI(); }
        }, [el("span", { class: "preset-chip", style: { background: lk.chip } }), el("span", { text: lk.name })]));
      });
      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("h3", { class: "section-title", text: "Color grade" }),
        lookGrid,
        createSliderRow({ label: "Brightness", min: -50, max: 50, value: state.grade.brightness, defaultValue: 0, onInput: (v) => { state.grade.brightness = v; applyVisualStyle(); } }),
        createSliderRow({ label: "Contrast", min: -50, max: 50, value: state.grade.contrast, defaultValue: 0, onInput: (v) => { state.grade.contrast = v; applyVisualStyle(); } }),
        createSliderRow({ label: "Saturation", min: -100, max: 100, value: state.grade.saturation, defaultValue: 0, onInput: (v) => { state.grade.saturation = v; applyVisualStyle(); } }),
        createSliderRow({ label: "Warmth", min: -50, max: 50, value: state.grade.warmth, defaultValue: 0, onInput: (v) => { state.grade.warmth = v; applyVisualStyle(); } })
      ]));

      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("h3", { class: "section-title", text: "Audio polish" }),
        createSliderRow({ label: "Volume", min: 0, max: 200, unit: "%", value: Math.round(state.volume * 100), defaultValue: 100, onInput: (v) => { ensureWebAudio(); state.volume = v / 100; applyVisualStyle(); } }),
        createSwitchRow("Voice clarity EQ", state.voiceClarity, (v) => { ensureWebAudio(); state.voiceClarity = v; applyVisualStyle(); }),
        createSwitchRow("Fade in / out", state.fadeAudio, (v) => { state.fadeAudio = v; })
      ]));
    }

    function buildEffectsTab() {
      // Chapters
      const chInput = el("input", { class: "input", placeholder: "Chapter title…" });
      const chList = el("div", { class: "chapter-list" });
      state.chapters.forEach((ch, i) => {
        chList.appendChild(el("div", { class: "chapter-row" }, [
          el("button", { class: "time-jump", text: formatClock(ch.time), onClick: () => { video.currentTime = ch.time; } }),
          el("span", { class: "chapter-title", text: ch.title }),
          el("button", { class: "btn btn-ghost btn-icon btn-sm", html: Icons.trash, "aria-label": "Delete chapter", onClick: () => { state.chapters.splice(i, 1); saveMetaPatch(); renderTimeline(); syncInspectorUI(); } })
        ]));
      });
      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("h3", { class: "section-title", text: "Chapters" }),
        el("div", { class: "share-row" }, [
          chInput,
          el("button", { class: "btn btn-sm", text: "Add", onClick: () => {
            const title = chInput.value.trim() || `Chapter ${state.chapters.length + 1}`;
            state.chapters.push({ time: Number(video.currentTime.toFixed(1)), title });
            state.chapters.sort((a, b) => a.time - b.time);
            chInput.value = "";
            saveMetaPatch(); renderTimeline(); syncInspectorUI();
          } })
        ]),
        chList.children.length ? chList : el("p", { class: "helper-note", text: "Chapters appear as clickable timestamps on the Share watch page." })
      ]));

      // Zoom keyframes
      const zList = el("div", { class: "keyframe-list" });
      state.zoomKeyframes.forEach((kf, i) => {
        zList.appendChild(el("div", { class: "chapter-row" }, [
          el("button", { class: "time-jump", text: formatClock(kf.start), onClick: () => { video.currentTime = kf.start; } }),
          el("span", { class: "chapter-title", text: `${kf.scale.toFixed(1)}× for ${kf.duration}s` }),
          el("button", { class: "btn btn-ghost btn-icon btn-sm", html: Icons.trash, "aria-label": "Remove zoom", onClick: () => { pushHistory(); state.zoomKeyframes.splice(i, 1); renderTimeline(); syncInspectorUI(); updateStageOverlays(); } })
        ]));
      });
      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("h3", { class: "section-title", text: "Zoom keyframes" }),
        el("button", {
          class: state.pickingZoomFocus ? "btn btn-primary btn-block" : "btn btn-block",
          text: state.pickingZoomFocus ? "Click a spot on the video…" : "Add zoom at playhead",
          onClick: () => { state.pickingZoomFocus = !state.pickingZoomFocus; syncInspectorUI(); }
        }),
        zList
      ]));

      // Timed callouts
      const ovInput = el("input", { class: "input", placeholder: "Callout or title text…" });
      const ovList = el("div", { class: "chapter-list" });
      state.overlays.forEach((ov, i) => {
        ovList.appendChild(el("div", { class: "chapter-row" }, [
          el("button", { class: "time-jump", text: formatClock(ov.start), onClick: () => { video.currentTime = ov.start; } }),
          el("span", { class: "chapter-title", text: ov.text }),
          el("button", { class: "btn btn-ghost btn-icon btn-sm", html: Icons.trash, "aria-label": "Delete overlay", onClick: () => { state.overlays.splice(i, 1); saveMetaPatch(); syncInspectorUI(); updateStageOverlays(); } })
        ]));
      });
      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("h3", { class: "section-title", text: "Timed callouts" }),
        el("div", { class: "share-row" }, [
          ovInput,
          el("button", { class: "btn btn-sm", text: "Add", onClick: () => {
            if (!ovInput.value.trim()) return;
            const s = Number(video.currentTime.toFixed(1));
            state.overlays.push({ start: s, end: Math.min(duration, Number((s + 3.5).toFixed(1))), text: ovInput.value.trim(), position: "bottom" });
            ovInput.value = "";
            saveMetaPatch(); syncInspectorUI(); updateStageOverlays();
          } })
        ]),
        ovList
      ]));

      // Silence Detection
      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("h3", { class: "section-title", text: "Silence cutter" }),
        createSliderRow({ label: "Threshold", min: 1, max: 12, unit: "%", value: Math.round(state.silenceThreshold * 100), defaultValue: 3, onInput: (v) => { state.silenceThreshold = v / 100; } }),
        createSliderRow({ label: "Min pause", min: 0.3, max: 2.0, step: 0.1, unit: "s", value: state.silenceMinDur, defaultValue: 0.6, onInput: (v) => { state.silenceMinDur = v; } }),
        el("div", { class: "share-row" }, [
          el("button", { class: "btn btn-sm", style: { flex: "1" }, text: "Detect pauses", onClick: detectSilences }),
          el("button", {
            class: "btn btn-sm btn-primary", style: { flex: "1" }, disabled: !state.silences.length,
            text: `Cut all (${state.silences.length})`,
            onClick: () => {
              pushHistory();
              state.silences.forEach((p) => cutRange(p.start, p.end));
              state.silences = [];
              renderTimeline();
              syncInspectorUI();
              showToast("Cut detected silent pauses");
            }
          })
        ])
      ]));
    }

    function buildExportTab() {
      const folderName = session.saveFolderName || "Desktop";
      const progFill = el("div", { class: "progress-fill" });
      const progWrap = el("div", { class: "control-row", style: { display: "none" } }, [
        el("span", { class: "control-label", text: "Rendering studio composition…" }),
        el("div", { class: "progress-track" }, [progFill])
      ]);

      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("h3", { class: "section-title", text: "Fast hardware export" }),
        el("p", { class: "helper-note", text: "Exports cuts, rotation, speed, and mute directly using macOS hardware encoding." }),
        el("button", {
          class: "btn btn-primary btn-block",
          html: `${Icons.save}<span>Save MP4 to ${folderName}</span>`,
          onClick: async (e) => {
            const btn = e.currentTarget;
            btn.disabled = true;
            try {
              const keptRanges = state.segments.filter((s) => !s.removed).map((s) => ({ start: s.start, end: s.end }));
              const res = await API.exportNativeVideo(session.id, { keptRanges, rotation: state.rotation, speed: state.speed, volume: Math.min(1, Math.max(0, state.volume)), muted: state.muted });
              showToast(`Saved ${res.filename} to ${res.folder}`);
            } catch (err) { showToast(err.message, true); }
            finally { btn.disabled = false; }
          }
        })
      ]));

      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("h3", { class: "section-title", text: "Full studio render (WebM)" }),
        el("p", { class: "helper-note", text: "Renders backdrop framing, color grading, zoom keyframes, callouts, and burned-in captions inside the browser." }),
        progWrap,
        el("button", {
          class: "btn btn-block",
          disabled: state.isRendering,
          html: `${Icons.download}<span>Render & save WebM</span>`,
          onClick: async () => {
            if (state.isRendering) return;
            state.isRendering = true;
            progWrap.style.display = "flex";
            try {
              const blob = await renderStudioWebM((p) => { progFill.style.transform = `scaleX(${p.toFixed(3)})`; });
              const res = await API.saveExport(session.id, blob, "webm");
              showToast(`Rendered ${res.filename} to ${res.folder}`);
            } catch (err) { showToast(err.message || "Render failed", true); }
            finally {
              state.isRendering = false;
              progWrap.style.display = "none";
              progFill.style.transform = "scaleX(0)";
            }
          }
        })
      ]));

      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("h3", { class: "section-title", text: "Share & repurpose" }),
        el("button", { class: "btn btn-block", html: `${Icons.frame}<span>Open frame in Photo Studio</span>`, onClick: extractFrameToPhotoStudio }),
        el("button", { class: "btn btn-block", html: `${Icons.link}<span>Generate share link</span>`, onClick: openShare })
      ]));
    }

    async function renderStudioWebM(onProgress) {
      if (!window.MediaRecorder) throw new Error("MediaRecorder unavailable in this browser.");
      ensureWebAudio();
      if (audioCtx && audioCtx.state === "suspended") await audioCtx.resume().catch(() => {});
      const w = 1280, h = state.frame.aspect === "9:16" ? 1280 : (state.frame.aspect === "1:1" ? 1080 : 720);
      const off = document.createElement("canvas");
      off.width = w; off.height = h;
      const oc = off.getContext("2d");
      const canvasStream = off.captureStream(30);
      if (recordDest && session.hasAudio) {
        recordDest.stream.getAudioTracks().forEach((tr) => canvasStream.addTrack(tr));
      }
      const mime = MediaRecorder.isTypeSupported("video/webm;codecs=vp9,opus")
        ? "video/webm;codecs=vp9,opus"
        : (MediaRecorder.isTypeSupported("video/webm;codecs=vp9") ? "video/webm;codecs=vp9" : "video/webm");
      const rec = new MediaRecorder(canvasStream, { mimeType: mime, videoBitsPerSecond: 4000000 });
      const chunks = [];
      rec.ondataavailable = (e) => { if (e.data.size > 0) chunks.push(e.data); };
      const done = new Promise((resolve) => { rec.onstop = () => resolve(new Blob(chunks, { type: "video/webm" })); });

      const prevTime = video.currentTime;
      const prevLoop = video.loop;
      video.loop = false;
      video.pause();
      video.currentTime = 0;
      await new Promise((r) => { video.onseeked = r; });

      rec.start(100);
      await video.play();
      await new Promise((resolve) => {
        const tick = () => {
          const t = video.currentTime;
          // Skip removed segments during render
          const segObj = state.segments.find((s) => t >= s.start && t < s.end);
          if (segObj && segObj.removed) {
            const nextKept = state.segments.find((s) => !s.removed && s.start >= segObj.end - 0.01);
            if (nextKept) { video.currentTime = nextKept.start; requestAnimationFrame(tick); return; }
            resolve(); return;
          }
          if (onProgress) onProgress(Math.min(1, t / duration));
          if (gainNode && state.fadeAudio && !state.muted) {
            const fadeLen = Math.min(0.6, duration * 0.15);
            const env = t < fadeLen ? (t / fadeLen) : (t > duration - fadeLen ? Math.max(0, (duration - t) / fadeLen) : 1);
            gainNode.gain.value = state.volume * env;
          }
          const bd = BACKDROPS.find((b) => b.id === state.frame.backdrop) || BACKDROPS[0];
          if (bd.css.startsWith("linear-gradient")) {
            const g = oc.createLinearGradient(0, 0, w, h);
            if (bd.id === "coral") { g.addColorStop(0, "#3A160E"); g.addColorStop(1, "#CF4526"); }
            else { g.addColorStop(0, "#0D2D28"); g.addColorStop(1, "#178272"); }
            oc.fillStyle = g;
          } else {
            oc.fillStyle = bd.css.startsWith("#") ? bd.css : "#0F1413";
          }
          oc.fillRect(0, 0, w, h);

          const pad = state.frame.backdrop === "none" ? 0 : state.frame.padding;
          const dw = w - pad * 2, dh = h - pad * 2;
          const rad = state.frame.radius;
          oc.save();
          oc.beginPath();
          oc.roundRect ? oc.roundRect(pad, pad, dw, dh, rad) : oc.rect(pad, pad, dw, dh);
          oc.clip();
          const b = 1 + state.grade.brightness / 100;
          const c = 1 + state.grade.contrast / 100;
          const s = Math.max(0, 1 + state.grade.saturation / 100);
          oc.filter = `brightness(${b}) contrast(${c}) saturate(${s})`;
          const kf = state.zoomKeyframes.find((z) => t >= z.start && t <= z.start + z.duration);
          if (kf) {
            oc.translate(pad + dw * kf.fx, pad + dh * kf.fy);
            oc.scale(kf.scale, kf.scale);
            oc.translate(-(pad + dw * kf.fx), -(pad + dh * kf.fy));
          }
          oc.drawImage(video, pad, pad, dw, dh);
          oc.restore();
          oc.filter = "none";

          // Timed callouts
          const ov = state.overlays.find((o) => t >= o.start && t <= o.end);
          if (ov && ov.text) {
            oc.font = "600 24px -apple-system, sans-serif";
            const ow = oc.measureText(ov.text).width;
            const oy = ov.position === "top" ? pad + 24 : h - pad - 108;
            oc.fillStyle = "rgba(20, 26, 25, 0.9)";
            oc.fillRect(pad + 20, oy, ow + 24, 40);
            oc.fillStyle = "#F1F6F5";
            oc.textAlign = "left";
            oc.fillText(ov.text, pad + 32, oy + 28);
          }

          if (state.captionsEnabled) {
            const seg = state.transcript.find((s) => t >= s.start && t <= s.end);
            if (seg) {
              oc.font = `600 ${state.captionSize + 4}px -apple-system, sans-serif`;
              oc.textAlign = "center";
              const tw = oc.measureText(seg.text).width;
              const cy = state.captionPosition === "top" ? pad + 56 : (state.captionPosition === "center" ? h / 2 : h - pad - 32);
              if (state.captionStyle === "bold") {
                oc.fillStyle = "#FF7A59";
                oc.fillRect(w / 2 - tw / 2 - 14, cy - 26, tw + 28, 38);
                oc.fillStyle = "#2B0D04";
              } else if (state.captionStyle === "minimal") {
                oc.fillStyle = "#F1F6F5";
              } else {
                oc.fillStyle = "rgba(11, 15, 14, 0.84)";
                oc.fillRect(w / 2 - tw / 2 - 14, cy - 26, tw + 28, 38);
                oc.fillStyle = "#F1F6F5";
              }
              oc.fillText(seg.text, w / 2, cy);
            }
          }
          if (video.paused || video.ended || t >= duration - 0.05) { resolve(); return; }
          requestAnimationFrame(tick);
        };
        requestAnimationFrame(tick);
      });
      rec.stop();
      video.pause();
      video.loop = prevLoop;
      video.currentTime = prevTime;
      if (gainNode) gainNode.gain.value = state.muted ? 0 : state.volume;
      return done;
    }

    async function extractFrameToPhotoStudio() {
      const c = document.createElement("canvas");
      c.width = video.videoWidth || session.width || 1280;
      c.height = video.videoHeight || session.height || 720;
      c.getContext("2d").drawImage(video, 0, 0, c.width, c.height);
      const blob = await new Promise((r) => c.toBlob(r, "image/png"));
      if (!blob) return;
      try {
        const res = await API.createPhotoFromFrame(session.id, blob, `${session.title || "Video"} Frame`);
        window.open(res.studioURL, "_blank");
        showToast("Opened frame in Photo Studio");
      } catch (err) { showToast(err.message, true); }
    }

    function openShare() {
      openShareModal({ session, exportExt: "mp4" });
    }

    // Timeline Dock
    const playBtnDock = el("button", { class: "btn btn-sm btn-icon", "aria-label": "Play or pause", html: Icons.play, onClick: togglePlay });
    const timeCode = el("span", { class: "time-code", html: `0:00.0 <span>/ ${formatTime(duration)}</span>` });
    const keptPill = el("span", { class: "kept-pill", style: { display: "none" } });
    function updateKeptPill() {
      const keptSec = state.segments.filter((s) => !s.removed).reduce((acc, s) => acc + (s.end - s.start), 0) / state.speed;
      const changed = Math.abs(keptSec - duration) > 0.05;
      keptPill.style.display = changed ? "inline-flex" : "none";
      if (changed) keptPill.textContent = `Out ${formatTime(keptSec)}`;
    }
    const loopBtn = el("button", {
      class: "btn btn-sm btn-icon", "aria-label": "Loop playback", "data-tip": "Loop playback", html: Icons.repeat,
      onClick: () => { state.loop = !state.loop; loopBtn.classList.toggle("is-active", state.loop); applyVisualStyle(); }
    });
    const speedSel = el("select", {
      class: "select", style: { width: "74px", height: "26px", fontSize: "12px" }, "aria-label": "Playback speed",
      onChange: (e) => { pushHistory(); state.speed = Number(e.target.value); applyVisualStyle(); }
    }, [0.5, 0.75, 1, 1.25, 1.5, 2, 3].map((v) => el("option", { value: v, text: `${v}×`, selected: Math.abs(state.speed - v) < 0.01 })));
    const muteBtn = el("button", {
      class: "btn btn-sm btn-icon", "aria-label": "Mute audio", html: state.muted ? Icons.volumeOff : Icons.volume,
      onClick: () => { pushHistory(); state.muted = !state.muted; applyVisualStyle(); }
    });
    const volVal = el("span", { class: "control-value", text: `${Math.round(state.volume * 100)}%` });
    const volSlider = el("input", {
      class: "slider", type: "range", min: 0, max: 200, value: Math.round(state.volume * 100),
      "aria-label": "Volume", "data-tip": "Volume (0–200%)",
      onInput: (e) => {
        ensureWebAudio();
        const pct = Number(e.target.value);
        state.volume = pct / 100;
        if (pct > 0 && state.muted) state.muted = false;
        applyVisualStyle();
      },
      onChange: () => pushHistory()
    });
    const volGroup = el("div", { class: "toolbar-volume" }, [muteBtn, volSlider, volVal]);

    function splitAtPlayhead() {
      const t = video.currentTime;
      const idx = state.segments.findIndex((s) => t > s.start + 0.05 && t < s.end - 0.05);
      if (idx < 0) { showToast("Move playhead inside a clip to split"); return; }
      pushHistory();
      const seg = state.segments[idx];
      state.segments.splice(idx, 1, { start: seg.start, end: t, removed: seg.removed }, { start: t, end: seg.end, removed: seg.removed });
      state.selectedSegIdx = idx + 1;
      renderTimeline();
    }
    function toggleRemoveSelected() {
      const seg = state.segments[state.selectedSegIdx];
      if (!seg) return;
      if (!seg.removed && state.segments.filter((s) => !s.removed).length <= 1) {
        showToast("At least one clip must stay"); return;
      }
      pushHistory();
      seg.removed = !seg.removed;
      renderTimeline();
    }

    const timelineToolbar = el("div", { class: "timeline-toolbar" }, [
      el("div", { class: "topbar-group" }, [playBtnDock, timeCode, keptPill, loopBtn, volGroup, speedSel]),
      el("div", { class: "topbar-group" }, [
        el("button", { class: "btn btn-sm", html: `${Icons.scissors}<span>Split</span>`, "data-tip": "Split at playhead (S)", onClick: splitAtPlayhead }),
        el("button", { class: "btn btn-sm", html: `${Icons.trash}<span>Remove / Restore</span>`, "data-tip": "Remove or restore selected clip (Delete)", onClick: toggleRemoveSelected }),
        el("button", { class: "btn btn-sm", text: "Trim In", onClick: () => { pushHistory(); cutRange(0, video.currentTime); renderTimeline(); } }),
        el("button", { class: "btn btn-sm", text: "Trim Out", onClick: () => { pushHistory(); cutRange(video.currentTime, duration); renderTimeline(); } }),
        el("button", { class: "btn btn-sm btn-icon", html: `${Icons.rotate}`, "aria-label": "Rotate 90°", "data-tip": "Rotate 90°", onClick: () => { pushHistory(); state.rotation = (state.rotation + 90) % 360; applyVisualStyle(); } })
      ])
    ]);

    const ruler = el("div", { class: "timeline-ruler" });
    const tickCount = 6;
    for (let i = 0; i <= tickCount; i++) {
      ruler.appendChild(el("span", { text: formatTime((duration * i) / tickCount) }));
    }

    const filmCanvas = el("canvas", { class: "filmstrip-canvas" });
    const waveCanvas = el("canvas", { class: "waveform-canvas" });
    const segsLayer = el("div", { class: "timeline-segments" });
    const playhead = el("div", { class: "timeline-playhead", style: { left: "0%" } });
    const hoverTip = el("div", { class: "timeline-hover-tip", style: { display: "none" } });
    const trackArea = el("div", { class: "timeline-track-area" }, [filmCanvas, waveCanvas, segsLayer, playhead, hoverTip]);
    trackArea.addEventListener("pointermove", (e) => {
      const r = trackArea.getBoundingClientRect();
      const ratio = Math.max(0, Math.min(1, (e.clientX - r.left) / Math.max(1, r.width)));
      hoverTip.style.display = "block";
      hoverTip.style.left = `${(ratio * 100).toFixed(2)}%`;
      hoverTip.textContent = formatTime(ratio * duration);
    });
    trackArea.addEventListener("pointerleave", () => { hoverTip.style.display = "none"; });

    let filmFrames = [];
    function generateFilmstripAsync() {
      const thumbCount = 10;
      const probe = document.createElement("video");
      probe.crossOrigin = "anonymous";
      probe.muted = true;
      probe.preload = "auto";
      probe.src = session.mediaURL;
      const tw = 160, th = 90;
      const frames = [];
      let idx = 0;
      probe.addEventListener("loadeddata", () => {
        const grabNext = () => {
          if (idx >= thumbCount) {
            filmFrames = frames;
            drawFilmstrip();
            probe.src = "";
            return;
          }
          probe.currentTime = Math.min(duration - 0.05, (idx + 0.5) * (duration / thumbCount));
        };
        probe.addEventListener("seeked", () => {
          const c = document.createElement("canvas");
          c.width = tw; c.height = th;
          c.getContext("2d").drawImage(probe, 0, 0, tw, th);
          frames.push(c);
          idx++;
          if (idx === 2 || idx === thumbCount) { filmFrames = frames.slice(); drawFilmstrip(); }
          grabNext();
        });
        grabNext();
      }, { once: true });
    }

    function drawFilmstrip() {
      const r = trackArea.getBoundingClientRect();
      if (r.width < 10 || !filmFrames.length) return;
      filmCanvas.width = Math.round(r.width * (window.devicePixelRatio || 1));
      filmCanvas.height = Math.round(r.height * (window.devicePixelRatio || 1));
      const fc = filmCanvas.getContext("2d");
      fc.clearRect(0, 0, filmCanvas.width, filmCanvas.height);
      const segW = filmCanvas.width / filmFrames.length;
      filmFrames.forEach((f, i) => {
        fc.drawImage(f, Math.floor(i * segW), 0, Math.ceil(segW) + 1, filmCanvas.height);
      });
    }

    function drawWaveform() {
      const r = trackArea.getBoundingClientRect();
      if (r.width < 10) return;
      waveCanvas.width = Math.round(r.width * (window.devicePixelRatio || 1));
      waveCanvas.height = Math.round(r.height * (window.devicePixelRatio || 1));
      const wc = waveCanvas.getContext("2d");
      wc.clearRect(0, 0, waveCanvas.width, waveCanvas.height);
      if (!decodedAudio) return;
      const data = decodedAudio.getChannelData(0);
      const step = Math.ceil(data.length / waveCanvas.width);
      const mid = waveCanvas.height / 2;
      wc.fillStyle = "rgba(255,122,89,0.55)";
      for (let x = 0; x < waveCanvas.width; x += 2) {
        let peak = 0;
        for (let i = 0; i < step; i++) {
          const v = Math.abs(data[x * step + i] || 0);
          if (v > peak) peak = v;
        }
        const h = Math.max(2, peak * waveCanvas.height * 0.85);
        wc.fillRect(x, mid - h / 2, 1.5, h);
      }
    }

    function renderTimeline() {
      segsLayer.innerHTML = "";
      state.silences.forEach((p) => {
        segsLayer.appendChild(el("div", {
          class: "timeline-silence",
          style: { left: `${(p.start / duration) * 100}%`, width: `${((p.end - p.start) / duration) * 100}%` }
        }));
      });
      state.segments.forEach((seg, i) => {
        const durText = `${(seg.end - seg.start).toFixed(1)}s`;
        const children = (seg.end - seg.start) / duration > 0.09
          ? [el("span", { class: "timeline-seg-label", text: seg.removed ? `Cut ${durText}` : `Clip ${i + 1} (${durText})` })]
          : [];
        segsLayer.appendChild(el("div", {
          class: `timeline-seg${seg.removed ? " is-removed" : ""}${i === state.selectedSegIdx ? " is-selected" : ""}`,
          style: { left: `${(seg.start / duration) * 100}%`, width: `${((seg.end - seg.start) / duration) * 100}%` },
          onClick: () => { state.selectedSegIdx = i; renderTimeline(); }
        }, children));
      });
      state.zoomKeyframes.forEach((kf) => {
        segsLayer.appendChild(el("div", {
          class: "timeline-zoom-bar",
          style: { left: `${(kf.start / duration) * 100}%`, width: `${Math.min(100, (kf.duration / duration) * 100)}%` }
        }));
      });
      state.chapters.forEach((ch) => {
        segsLayer.appendChild(el("div", {
          class: "timeline-chapter-pin",
          style: { left: `${(ch.time / duration) * 100}%` },
          title: ch.title
        }));
      });
      drawWaveform();
      updateKeptPill();
    }

    function seekFromEvent(e) {
      const r = trackArea.getBoundingClientRect();
      const ratio = Math.max(0, Math.min(1, (e.clientX - r.left) / Math.max(1, r.width)));
      video.currentTime = ratio * duration;
    }
    trackArea.addEventListener("pointerdown", (e) => {
      seekFromEvent(e);
      trackArea.setPointerCapture(e.pointerId);
      const move = (ev) => seekFromEvent(ev);
      const up = () => { trackArea.removeEventListener("pointermove", move); trackArea.removeEventListener("pointerup", up); };
      trackArea.addEventListener("pointermove", move);
      trackArea.addEventListener("pointerup", up);
    });

    const timelineDock = el("footer", { class: "timeline-dock" }, [timelineToolbar, ruler, trackArea]);
    const workspace = el("div", { class: "workspace" }, [stageWrap, inspector]);
    root.appendChild(topbar);
    root.appendChild(workspace);
    root.appendChild(timelineDock);

    applyVisualStyle();
    syncInspectorUI();
    renderTimeline();
    generateFilmstripAsync();
    loadWaveformAsync();
    window.addEventListener("resize", () => { drawFilmstrip(); drawWaveform(); });
    window.addEventListener("keydown", (e) => {
      if (e.target.matches("input, textarea, select")) return;
      const mod = e.metaKey || e.ctrlKey;
      const k = e.key.toLowerCase();
      if (e.key === "?") { openShortcutsModal("video"); return; }
      if (mod && k === "z") { e.preventDefault(); e.shiftKey ? redo() : undo(); return; }
      if (e.key === " ") { e.preventDefault(); togglePlay(); return; }
      if (k === "j") { video.currentTime = Math.max(0, video.currentTime - 2); return; }
      if (k === "k") { video.pause(); return; }
      if (k === "l") { video.currentTime = Math.min(duration, video.currentTime + 2); return; }
      if (k === "s") splitAtPlayhead();
      if (e.key === "Backspace" || e.key === "Delete") toggleRemoveSelected();
      if (e.key === "ArrowLeft") video.currentTime = Math.max(0, video.currentTime - (e.shiftKey ? 0.5 : 1 / 30));
      if (e.key === "ArrowRight") video.currentTime = Math.min(duration, video.currentTime + (e.shiftKey ? 0.5 : 1 / 30));
      if (k === "i") { pushHistory(); cutRange(0, video.currentTime); renderTimeline(); updateKeptPill(); }
      if (k === "o") { pushHistory(); cutRange(video.currentTime, duration); renderTimeline(); updateKeptPill(); }
    });
  };
})();
