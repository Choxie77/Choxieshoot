/* Choxieshoot Browser Studio — Pro Video Studio (motion blur, 12 looks, studio wallpapers, captions, silence cut) */
(function () {
  "use strict";

  const {
    Icons, STUDIO_BACKDROPS, drawStudioBackdrop, extractDominantColors,
    el, formatTime, formatClock, showToast, toggleTheme, API,
    openShareModal, openShortcutsModal, triggerDownload,
    createSliderRow, createSwitchRow, createSegments,
    getComplexityMode, setComplexityMode, createComplexitySwitch,
    syncSlidingIndicator, installCommandPalette, openCommandPalette
  } = window.CSStudio;

  const VIDEO_LOOKS = [
    { id: "original", name: "Original", chip: "linear-gradient(135deg,#252c2b,#71807d)", vals: { brightness: 0, contrast: 0, saturation: 0, warmth: 0, vignette: 0, grain: 0 } },
    { id: "studio", name: "Clean Studio", chip: "linear-gradient(135deg,#221a18,#ff6b4a)", vals: { brightness: 5, contrast: 12, saturation: 8, warmth: 4, vignette: 0, grain: 0 } },
    { id: "warmfilm", name: "Warm Film", chip: "linear-gradient(135deg,#4f3220,#f2b880)", vals: { brightness: 3, contrast: 8, saturation: 10, warmth: 20, vignette: 18, grain: 14 } },
    { id: "tealamber", name: "Teal & Amber", chip: "linear-gradient(135deg,#0f4042,#e88d4f)", vals: { brightness: 2, contrast: 18, saturation: 16, warmth: 10, vignette: 20, grain: 8 } },
    { id: "nordic", name: "Nordic Cool", chip: "linear-gradient(135deg,#17272e,#7bb2c2)", vals: { brightness: 4, contrast: 14, saturation: -14, warmth: -22, vignette: 12, grain: 0 } },
    { id: "matte", name: "Matte Edit", chip: "linear-gradient(135deg,#33322e,#b8afa2)", vals: { brightness: 8, contrast: -12, saturation: -18, warmth: 10, vignette: 10, grain: 16 } },
    { id: "noir", name: "Velvet Noir", chip: "linear-gradient(135deg,#0d0e0e,#9a9f9e)", vals: { brightness: -2, contrast: 30, saturation: -100, warmth: 0, vignette: 28, grain: 18 } },
    { id: "crisp", name: "Crisp Demo", chip: "linear-gradient(135deg,#0e2d29,#20cbb3)", vals: { brightness: 6, contrast: 18, saturation: 12, warmth: -4, vignette: 0, grain: 0 } },
    { id: "golden", name: "Golden Hour", chip: "linear-gradient(135deg,#4f2a14,#f7b754)", vals: { brightness: 6, contrast: 10, saturation: 20, warmth: 32, vignette: 16, grain: 8 } },
    { id: "seafoam", name: "Seafoam", chip: "linear-gradient(135deg,#0a2c2b,#53dec9)", vals: { brightness: 2, contrast: 14, saturation: -6, warmth: -18, vignette: 16, grain: 10 } },
    { id: "kodak", name: "Kodak 2383", chip: "linear-gradient(135deg,#2a1d19,#d99259)", vals: { brightness: 0, contrast: 22, saturation: 14, warmth: 16, vignette: 24, grain: 22 } },
    { id: "highkey", name: "High Key", chip: "linear-gradient(135deg,#99a8a6,#f4f7f6)", vals: { brightness: 18, contrast: 6, saturation: -8, warmth: -2, vignette: 0, grain: 0 } }
  ];

  function clone(v) { return JSON.parse(JSON.stringify(v)); }

  function easeCurve(t, mode) {
    const x = Math.max(0, Math.min(1, t));
    if (mode === "snappy") return 1 - Math.pow(1 - x, 4);
    if (mode === "cinema") return x < 0.5 ? 2 * x * x : 1 - Math.pow(-2 * x + 2, 2) / 2;
    return x < 0.5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2;
  }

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

  function roundedRectPath(ctx, x, y, w, h, r) {
    const rr = Math.min(r, w / 2, h / 2);
    ctx.beginPath();
    if (ctx.roundRect) {
      ctx.roundRect(x, y, w, h, rr);
    } else {
      ctx.moveTo(x + rr, y);
      ctx.arcTo(x + w, y, x + w, y + h, rr);
      ctx.arcTo(x + w, y + h, x, y + h, rr);
      ctx.arcTo(x, y + h, x, y, rr);
      ctx.arcTo(x, y, x + w, y, rr);
      ctx.closePath();
    }
  }

  window.mountVideoStudio = function (root, session) {
    const duration = Math.max(0.1, Number(session.duration) || 10);
    const saved = session.studioState && typeof session.studioState === "object" ? session.studioState : {};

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
      voiceClarity: Boolean(saved.voiceClarity),
      fadeAudio: Boolean(saved.fadeAudio),
      frame: Object.assign({
        aspect: "original", padding: 36, radius: 14, shadow: 52,
        backdrop: "seafoam", chrome: "macos-dark",
        customColor: "#20CBB3", gradA: "#0B3A35", gradB: "#20CBB3", gradAngle: 135,
        bgBlur: 0, bgDim: 0
      }, saved.frame || {}),
      grade: Object.assign({
        look: "original", brightness: 0, contrast: 0, saturation: 0, warmth: 0, vignette: 0, grain: 0
      }, saved.grade || {}),
      motionBlur: Object.assign({ enabled: true, strength: 65, easing: "smooth" }, saved.motionBlur || {}),
      captionsEnabled: saved.captionsEnabled !== false,
      captionStyle: saved.captionStyle || "karaoke",
      captionSize: saved.captionSize || 22,
      captionPosition: saved.captionPosition || "bottom",
      transcript: Array.isArray(session.transcript) ? clone(session.transcript) : [],
      chapters: Array.isArray(session.chapters) ? clone(session.chapters) : [],
      overlays: Array.isArray(session.overlays) ? clone(session.overlays) : [],
      zoomKeyframes: Array.isArray(saved.zoomKeyframes) ? clone(saved.zoomKeyframes) : [],
      focusRings: Array.isArray(saved.focusRings) ? clone(saved.focusRings) : [],
      silences: [],
      silenceThreshold: 0.025,
      silenceMinDur: 0.6,
      exportFPS: 30,
      exportQuality: "high",
      activeTab: "style",
      complexity: getComplexityMode(),
      transcriptQuery: "",
      isRendering: false,
      pickMode: null // null | "zoom" | "ring"
    };

    let customBgImage = null;
    let autoColors = ["#0B3A35", "#20CBB3"];
    let autoColorsSampled = false;
    let grainPattern = null;

    function getGrainCanvas() {
      if (grainPattern) return grainPattern;
      const g = document.createElement("canvas");
      g.width = 96; g.height = 96;
      const gx = g.getContext("2d");
      const img = gx.createImageData(96, 96);
      for (let i = 0; i < img.data.length; i += 4) {
        const v = Math.random() * 255;
        img.data[i] = v; img.data[i + 1] = v; img.data[i + 2] = v; img.data[i + 3] = 28;
      }
      gx.putImageData(img, 0, 0);
      grainPattern = g;
      return g;
    }

    const undoStack = [];
    const redoStack = [];
    function snapshot() {
      return clone({
        segments: state.segments, speed: state.speed, rotation: state.rotation,
        muted: state.muted, volume: state.volume, frame: state.frame, grade: state.grade,
        motionBlur: state.motionBlur, zoomKeyframes: state.zoomKeyframes,
        focusRings: state.focusRings, overlays: state.overlays
      });
    }
    function pushHistory() {
      undoStack.push(snapshot());
      if (undoStack.length > 40) undoStack.shift();
      redoStack.length = 0;
      syncUndoBtns();
      schedulePersistState();
    }
    function restoreSnap(snap) {
      Object.assign(state, clone(snap));
      applyAudioAndSizing();
      renderTimeline();
      syncInspectorUI();
      renderStageFrame(video.currentTime || 0, 3);
      syncUndoBtns();
    }
    function undo() { if (undoStack.length) { redoStack.push(snapshot()); restoreSnap(undoStack.pop()); } }
    function redo() { if (redoStack.length) { undoStack.push(snapshot()); restoreSnap(redoStack.pop()); } }

    let persistTimer = null;
    function schedulePersistState() {
      clearTimeout(persistTimer);
      persistTimer = setTimeout(() => {
        API.patchSession(session.id, {
          title: session.title,
          chapters: state.chapters,
          transcript: state.transcript,
          overlays: state.overlays,
          studioState: {
            frame: state.frame, grade: state.grade, motionBlur: state.motionBlur,
            voiceClarity: state.voiceClarity, fadeAudio: state.fadeAudio,
            captionsEnabled: state.captionsEnabled, captionStyle: state.captionStyle,
            captionSize: state.captionSize, captionPosition: state.captionPosition,
            zoomKeyframes: state.zoomKeyframes, focusRings: state.focusRings
          }
        }).catch(() => {});
      }, 650);
    }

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
        const tmp = new (window.AudioContext || window.webkitAudioContext)();
        decodedAudio = await tmp.decodeAudioData(buf);
        tmp.close().catch(() => {});
        drawWaveform();
      } catch {}
    }

    function autoNormalizeVolume() {
      if (!decodedAudio) { showToast("No audio track to normalize", true); return; }
      const data = decodedAudio.getChannelData(0);
      let peak = 0;
      for (let i = 0; i < data.length; i++) {
        const a = Math.abs(data[i]);
        if (a > peak) peak = a;
      }
      if (peak < 0.01) { showToast("Audio level is near silent", true); return; }
      const target = 0.89;
      const gain = Math.max(0.25, Math.min(2.0, target / peak));
      ensureWebAudio();
      pushHistory();
      state.volume = Number(gain.toFixed(2));
      state.muted = false;
      applyAudioAndSizing();
      syncInspectorUI();
      showToast(`Auto-normalized volume to ${Math.round(state.volume * 100)}%`);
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

    // Smooth camera state for zoom keyframes + motion blur velocity
    function cameraAt(time) {
      let scale = 1, fx = 0.5, fy = 0.5;
      for (const kf of state.zoomKeyframes) {
        const ramp = Math.min(0.45, kf.duration * 0.28);
        if (time >= kf.start && time <= kf.start + kf.duration) {
          let amt = 1;
          if (time < kf.start + ramp) amt = easeCurve((time - kf.start) / Math.max(0.01, ramp), state.motionBlur.easing);
          else if (time > kf.start + kf.duration - ramp) amt = easeCurve((kf.start + kf.duration - time) / Math.max(0.01, ramp), state.motionBlur.easing);
          scale = 1 + (kf.scale - 1) * amt;
          fx = 0.5 + (kf.fx - 0.5) * amt;
          fy = 0.5 + (kf.fy - 0.5) * amt;
          break;
        }
      }
      return { scale, fx, fy };
    }

    function videoFilterString() {
      const b = 1 + state.grade.brightness / 100;
      const c = 1 + state.grade.contrast / 100;
      const s = Math.max(0, 1 + state.grade.saturation / 100);
      const sepia = state.grade.warmth > 0 ? state.grade.warmth / 220 : 0;
      const hue = state.grade.warmth < 0 ? state.grade.warmth * 0.45 : 0;
      return `brightness(${b.toFixed(3)}) contrast(${c.toFixed(3)}) saturate(${s.toFixed(3)}) sepia(${sepia.toFixed(3)}) hue-rotate(${hue.toFixed(1)}deg)`;
    }

    function stageDimensions(targetW) {
      const vw = video.videoWidth || session.width || 1280;
      const vh = video.videoHeight || session.height || 720;
      if (state.frame.aspect === "9:16") return { w: Math.round(targetW * 0.5625), h: targetW };
      if (state.frame.aspect === "1:1") return { w: Math.round(targetW * 0.8), h: Math.round(targetW * 0.8) };
      if (state.frame.aspect === "4:5") return { w: Math.round(targetW * 0.72), h: Math.round(targetW * 0.9) };
      if (state.frame.aspect === "16:9") return { w: targetW, h: Math.round(targetW * 9 / 16) };
      const ratio = vw / Math.max(1, vh);
      return { w: targetW, h: Math.max(360, Math.round(targetW / Math.max(0.5, Math.min(2.4, ratio)))) };
    }

    // Unified renderer used for BOTH live stage preview AND WebM export (so what you see is exact!)
    function drawComposition(ctx, w, h, t, blurTaps, forExport) {
      const vw = video.videoWidth || session.width || 1280;
      const vh = video.videoHeight || session.height || 720;

      if (!autoColorsSampled && vw > 0 && video.readyState >= 2) {
        autoColors = extractDominantColors(video);
        autoColorsSampled = true;
      }

      // 1. Studio backdrop
      ctx.clearRect(0, 0, w, h);
      if (state.frame.backdrop !== "none") {
        drawStudioBackdrop(ctx, w, h, state.frame.backdrop, {
          customColor: state.frame.customColor,
          gradA: state.frame.gradA,
          gradB: state.frame.gradB,
          gradAngle: state.frame.gradAngle,
          autoColors,
          sourceMedia: video,
          customBgImage,
          bgBlur: state.frame.bgBlur,
          bgDim: state.frame.bgDim
        });
      } else {
        ctx.fillStyle = "#000000";
        ctx.fillRect(0, 0, w, h);
      }

      // 2. Frame & Chrome geometry
      const padBase = state.frame.backdrop === "none" ? 0 : Math.round((state.frame.padding / 960) * w * 1.15);
      const chromeMode = state.frame.backdrop === "none" ? "none" : state.frame.chrome;
      const chromeBarH = (chromeMode === "macos-dark" || chromeMode === "macos-light")
        ? Math.max(26, Math.round(h * 0.048))
        : (chromeMode === "browser" ? Math.max(32, Math.round(h * 0.062)) : 0);
      const bezel = chromeMode === "glass" ? Math.max(6, Math.round(Math.min(w, h) * 0.012)) : 0;

      const availW = Math.max(80, w - padBase * 2 - bezel * 2);
      const availH = Math.max(60, h - padBase * 2 - bezel * 2 - chromeBarH);
      const sideways = state.rotation % 180 !== 0;
      const srcRatio = sideways ? (vh / Math.max(1, vw)) : (vw / Math.max(1, vh));
      let dw = availW, dh = availW / srcRatio;
      if (dh > availH) { dh = availH; dw = availH * srcRatio; }
      const dx = (w - dw) / 2;
      const dy = (h - (dh + chromeBarH)) / 2 + chromeBarH;
      const frameX = dx - bezel, frameY = dy - chromeBarH - bezel;
      const frameW = dw + bezel * 2, frameH = dh + chromeBarH + bezel * 2;
      const rad = Math.min(Math.round((state.frame.radius / 720) * Math.min(w, h) * 1.3), Math.min(frameW, frameH) / 4);

      // 3. Soft 3-layer elevation shadow
      if (state.frame.shadow > 0 && state.frame.backdrop !== "none") {
        const s = state.frame.shadow / 100;
        ctx.save();
        ctx.shadowColor = `rgba(0, 0, 0, ${(0.55 * s).toFixed(3)})`;
        ctx.shadowBlur = Math.round(48 * s * (w / 1000));
        ctx.shadowOffsetY = Math.round(18 * s * (w / 1000));
        ctx.fillStyle = "rgba(0,0,0,1)";
        roundedRectPath(ctx, frameX, frameY, frameW, frameH, rad);
        ctx.fill();
        ctx.restore();
      }

      // 4. Glass bezel or macOS window chrome
      if (chromeMode === "glass") {
        ctx.save();
        roundedRectPath(ctx, frameX, frameY, frameW, frameH, rad);
        ctx.fillStyle = "rgba(255, 255, 255, 0.14)";
        ctx.fill();
        ctx.strokeStyle = "rgba(255, 255, 255, 0.28)";
        ctx.lineWidth = Math.max(1, w / 900);
        ctx.stroke();
        ctx.restore();
      } else if (chromeMode === "macos-dark" || chromeMode === "macos-light" || chromeMode === "browser") {
        const isLight = chromeMode === "macos-light";
        ctx.save();
        roundedRectPath(ctx, frameX, frameY, frameW, frameH, rad);
        ctx.clip();
        ctx.fillStyle = isLight ? "#ECEFEF" : "#181D1D";
        ctx.fillRect(frameX, frameY, frameW, chromeBarH);
        const dotR = Math.max(4, chromeBarH * 0.16);
        const dotY = frameY + chromeBarH / 2;
        const dotStart = frameX + chromeBarH * 0.52;
        ["#FF5F57", "#FEBC2E", "#28C840"].forEach((col, i) => {
          ctx.fillStyle = col;
          ctx.beginPath();
          ctx.arc(dotStart + i * dotR * 3.1, dotY, dotR, 0, Math.PI * 2);
          ctx.fill();
        });
        if (chromeMode === "browser") {
          const pillW = Math.min(frameW * 0.5, 360);
          const pillH = chromeBarH * 0.62;
          const px = frameX + (frameW - pillW) / 2, py = frameY + (chromeBarH - pillH) / 2;
          ctx.fillStyle = "rgba(255,255,255,0.08)";
          roundedRectPath(ctx, px, py, pillW, pillH, Math.max(4, pillH * 0.28));
          ctx.fill();
          ctx.fillStyle = "rgba(242,246,245,0.72)";
          ctx.font = `500 ${Math.round(chromeBarH * 0.34)}px -apple-system, sans-serif`;
          ctx.textAlign = "center";
          ctx.textBaseline = "middle";
          ctx.fillText("choxieshoot.local", frameX + frameW / 2, dotY);
        } else {
          ctx.fillStyle = isLight ? "rgba(15,22,21,0.62)" : "rgba(242,246,245,0.68)";
          ctx.font = `500 ${Math.round(chromeBarH * 0.4)}px -apple-system, sans-serif`;
          ctx.textAlign = "center";
          ctx.textBaseline = "middle";
          ctx.fillText(session.title || "Recording", frameX + frameW / 2, dotY);
        }
        ctx.restore();
      }

      // 5. Clipped video with zoom + Motion Blur shutter taps
      ctx.save();
      if (chromeBarH > 0) {
        ctx.beginPath();
        ctx.rect(dx, dy, dw, dh);
        ctx.clip();
        roundedRectPath(ctx, frameX, frameY, frameW, frameH, rad);
        ctx.clip();
      } else {
        roundedRectPath(ctx, dx, dy, dw, dh, Math.max(0, rad - bezel));
        ctx.clip();
      }

      const camNow = cameraAt(t);
      const shutter = (state.motionBlur.enabled && state.motionBlur.strength > 0)
        ? (state.motionBlur.strength / 100) * 0.042
        : 0;
      const camPrev = shutter > 0 ? cameraAt(Math.max(0, t - shutter)) : camNow;
      const motionDelta = Math.abs(camNow.scale - camPrev.scale) + Math.hypot(camNow.fx - camPrev.fx, camNow.fy - camPrev.fy);
      const useBlur = shutter > 0 && motionDelta > 0.008 && blurTaps > 1;
      const taps = useBlur ? blurTaps : 1;

      ctx.filter = videoFilterString();
      for (let i = 0; i < taps; i++) {
        const u = taps === 1 ? 1 : i / (taps - 1);
        const sScale = camPrev.scale + (camNow.scale - camPrev.scale) * u;
        const sFx = camPrev.fx + (camNow.fx - camPrev.fx) * u;
        const sFy = camPrev.fy + (camNow.fy - camPrev.fy) * u;

        ctx.save();
        ctx.globalAlpha = taps === 1 ? 1 : (i === taps - 1 ? 0.55 : 0.45 / (taps - 1));
        ctx.translate(dx + dw * sFx, dy + dh * sFy);
        ctx.scale(sScale, sScale);
        ctx.translate(-(dx + dw * sFx), -(dy + dh * sFy));
        if (state.rotation % 360 !== 0) {
          ctx.translate(dx + dw / 2, dy + dh / 2);
          ctx.rotate((state.rotation * Math.PI) / 180);
          ctx.drawImage(video, sideways ? -dh / 2 : -dw / 2, sideways ? -dw / 2 : -dh / 2, sideways ? dh : dw, sideways ? dw : dh);
        } else {
          ctx.drawImage(video, dx, dy, dw, dh);
        }
        ctx.restore();
      }
      ctx.filter = "none";
      ctx.globalAlpha = 1;

      // 6. Subtle vignette & film grain
      if (state.grade.vignette > 0) {
        const vig = ctx.createRadialGradient(dx + dw / 2, dy + dh / 2, Math.min(dw, dh) * 0.25, dx + dw / 2, dy + dh / 2, Math.max(dw, dh) * 0.72);
        vig.addColorStop(0, "rgba(0,0,0,0)");
        vig.addColorStop(1, `rgba(0,0,0,${(state.grade.vignette / 100) * 0.65})`);
        ctx.fillStyle = vig;
        ctx.fillRect(dx, dy, dw, dh);
      }
      if (state.grade.grain > 0) {
        ctx.save();
        ctx.globalAlpha = (state.grade.grain / 100) * 0.55;
        const pat = ctx.createPattern(getGrainCanvas(), "repeat");
        ctx.fillStyle = pat;
        ctx.fillRect(dx, dy, dw, dh);
        ctx.restore();
      }

      // 7. Focus Spotlight Rings (animated ripple)
      for (const ring of state.focusRings) {
        if (t >= ring.start && t <= ring.start + ring.duration) {
          const p = (t - ring.start) / Math.max(0.01, ring.duration);
          const rx = dx + dw * ring.fx, ry = dy + dh * ring.fy;
          const baseR = Math.min(dw, dh) * 0.06;
          const pulse = baseR * (0.85 + 0.35 * Math.sin(p * Math.PI * 3));
          const fade = Math.min(1, p * 6) * Math.min(1, (1 - p) * 5);
          ctx.save();
          ctx.globalAlpha = fade;
          ctx.strokeStyle = "#FF6B4A";
          ctx.lineWidth = Math.max(3, w / 280);
          ctx.beginPath();
          ctx.arc(rx, ry, pulse, 0, Math.PI * 2);
          ctx.stroke();
          ctx.strokeStyle = "rgba(255,107,74,0.4)";
          ctx.beginPath();
          ctx.arc(rx, ry, pulse * 1.45, 0, Math.PI * 2);
          ctx.stroke();
          ctx.restore();
        }
      }

      // 8. Timed callouts
      const ov = state.overlays.find((o) => t >= o.start && t <= o.end);
      if (ov && ov.text) {
        const fs = Math.max(14, Math.round(dw * 0.024));
        ctx.font = `600 ${fs}px -apple-system, BlinkMacSystemFont, sans-serif`;
        const tw = ctx.measureText(ov.text).width;
        const bh = fs * 1.9, bw = tw + fs * 1.6;
        const bx = dx + Math.round(dw * 0.03);
        const by = ov.position === "top" ? dy + Math.round(dh * 0.04) : dy + dh - bh - Math.round(dh * 0.14);
        ctx.fillStyle = "rgba(10, 14, 14, 0.86)";
        roundedRectPath(ctx, bx, by, bw, bh, fs * 0.45);
        ctx.fill();
        ctx.strokeStyle = "rgba(255,255,255,0.16)";
        ctx.lineWidth = 1;
        ctx.stroke();
        ctx.fillStyle = "#F2F6F5";
        ctx.textAlign = "left";
        ctx.textBaseline = "middle";
        ctx.fillText(ov.text, bx + fs * 0.8, by + bh / 2);
      }

      ctx.restore();

      // 9. Burned-in captions (drawn crisply in export; live DOM handles ultra-sharp karaoke preview!)
      if (forExport && state.captionsEnabled) {
        const seg = state.transcript.find((s) => t >= s.start && t <= s.end);
        if (seg && seg.text) {
          const fs = Math.round((state.captionSize / 720) * h * 1.2);
          ctx.font = `${state.captionStyle === "bold" ? 800 : 650} ${fs}px -apple-system, BlinkMacSystemFont, sans-serif`;
          ctx.textBaseline = "middle";
          const cy = state.captionPosition === "top" ? dy + fs * 2.2 : (state.captionPosition === "center" ? dy + dh / 2 : dy + dh - fs * 2.0);
          const tw = ctx.measureText(seg.text).width;
          if (state.captionStyle === "karaoke") {
            ctx.fillStyle = "rgba(7, 9, 9, 0.84)";
            roundedRectPath(ctx, w / 2 - tw / 2 - 18, cy - fs * 0.85, tw + 36, fs * 1.7, 10);
            ctx.fill();
            const words = seg.text.split(/\s+/);
            const prog = Math.max(0, Math.min(0.999, (t - seg.start) / Math.max(0.05, seg.end - seg.start)));
            const activeIdx = Math.floor(prog * words.length);
            let wx = w / 2 - tw / 2;
            ctx.textAlign = "left";
            words.forEach((wd, idx) => {
              ctx.fillStyle = idx === activeIdx ? "#FF6B4A" : "#F2F6F5";
              ctx.fillText(wd, wx, cy);
              wx += ctx.measureText(wd + " ").width;
            });
          } else {
            if (state.captionStyle === "pill" || state.captionStyle === "cinema") {
              ctx.fillStyle = state.captionStyle === "cinema" ? "rgba(7,9,9,0.9)" : "rgba(7,9,9,0.82)";
              roundedRectPath(ctx, w / 2 - tw / 2 - 16, cy - fs * 0.8, tw + 32, fs * 1.6, state.captionStyle === "cinema" ? 4 : 10);
              ctx.fill();
            }
            ctx.fillStyle = "#F2F6F5";
            ctx.textAlign = "center";
            ctx.fillText(seg.text, w / 2, cy);
          }
        }
      }

      // Chrome subtle outer rim
      if (state.frame.backdrop !== "none" && chromeMode !== "glass") {
        roundedRectPath(ctx, frameX, frameY, frameW, frameH, rad);
        ctx.strokeStyle = "rgba(255,255,255,0.12)";
        ctx.lineWidth = Math.max(1, w / 1100);
        ctx.stroke();
      }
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
        schedulePersistState();
      }
    });
    const metaReadout = el("span", { class: "meta-readout", text: `${session.width || 0}×${session.height || 0}  ${session.fps || 30}fps` });
    const undoBtn = el("button", { class: "btn btn-ghost btn-icon", "aria-label": "Undo", "data-tip": "Undo (⌘Z)", html: Icons.undo, onClick: undo });
    const redoBtn = el("button", { class: "btn btn-ghost btn-icon", "aria-label": "Redo", "data-tip": "Redo (⇧⌘Z)", html: Icons.redo, onClick: redo });
    const helpBtn = el("button", { class: "btn btn-ghost btn-icon", "aria-label": "Keyboard shortcuts", "data-tip": "Shortcuts (?)", html: Icons.help, onClick: () => openShortcutsModal("video") });
    const themeBtn = el("button", { class: "btn btn-ghost btn-icon", "aria-label": "Toggle theme", "data-tip": "Toggle light / dark", onClick: () => { toggleTheme(); syncThemeIcon(); } });
    const frameShotBtn = el("button", { class: "btn btn-sm", html: `${Icons.frame}<span>Snapshot</span>`, "data-tip": "Open current frame in Photo Studio", onClick: extractFrameToPhotoStudio });
    function hasCanvasStyling() {
      const g = state.grade || {};
      const graded = g.look !== "original" || g.brightness || g.contrast || g.saturation || g.warmth || g.vignette || g.grain;
      return state.frame.backdrop !== "none" ||
        Boolean(graded) ||
        state.zoomKeyframes.length > 0 ||
        state.focusRings.length > 0 ||
        state.overlays.length > 0 ||
        (state.captionsEnabled && state.transcript.length > 0);
    }

    async function saveNativeMP4(triggerBtn) {
      if (triggerBtn) {
        triggerBtn.disabled = true;
        const sp = triggerBtn.querySelector("span");
        if (sp) sp.textContent = "Saving…";
      }
      try {
        const keptRanges = state.segments.filter((s) => !s.removed).map((s) => ({ start: s.start, end: s.end }));
        const res = await API.exportNativeVideo(session.id, {
          keptRanges, rotation: state.rotation, speed: state.speed, volume: state.volume, muted: state.muted
        });
        showToast(`Saved ${res.filename} to ${res.folder}`);
        return true;
      } catch (err) {
        showToast(err.message || "Could not save MP4", true);
        return false;
      } finally {
        if (triggerBtn) {
          triggerBtn.disabled = false;
          const sp = triggerBtn.querySelector("span");
          if (sp) sp.textContent = triggerBtn.dataset.idleLabel || "Save";
        }
      }
    }

    const shareBtn = el("button", { class: "btn", html: `${Icons.share}<span>Share</span>`, onClick: openShare });
    const exportTopBtn = el("button", {
      class: "btn btn-primary",
      "data-idle-label": "Save",
      html: `${Icons.save}<span>Save</span>`,
      onClick: async () => {
        if (!hasCanvasStyling()) {
          await saveNativeMP4(exportTopBtn);
          return;
        }
        state.activeTab = "export";
        syncTabs();
        const webmBtn = inspectorBody.querySelector("[data-render-webm]");
        if (webmBtn) webmBtn.click();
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
    function syncUndoBtns() { undoBtn.disabled = !undoStack.length; redoBtn.disabled = !redoStack.length; }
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
        el("span", { class: "brand-mark", html: `${Icons.aperture}<span class="brand-name">Video Studio</span>` }),
        el("span", { class: "bar-divider bar-divider-brand" }),
        titleInput,
        metaReadout
      ]),
      el("div", { class: "topbar-group topbar-right" }, [
        cmdkBtn,
        modeSwitch,
        el("span", { class: "bar-divider" }),
        undoBtn, redoBtn, frameShotBtn,
        helpBtn, themeBtn, shareBtn, exportTopBtn
      ])
    ]);

    // Hidden video decoder + live composed stage canvas
    const video = el("video", { src: session.mediaURL, preload: "auto", playsinline: true, style: { display: "none" } });
    video.crossOrigin = "anonymous";
    const stageCanvas = el("canvas", { width: 960, height: 540 });
    const stageCtx = stageCanvas.getContext("2d");

    const playBadge = el("div", { class: "video-play-badge", html: Icons.play });
    const playBtnOverlay = el("button", { type: "button", class: "video-play-overlay", "aria-label": "Play or pause", onClick: handleStageClick }, [playBadge]);
    const liveCaptionNode = el("div", { class: "live-caption", style: { display: "none" } });
    const overlayLayer = el("div", { class: "video-overlay-layer" }, [liveCaptionNode]);
    const frameInner = el("div", { class: "video-frame-inner" }, [stageCanvas, playBtnOverlay, overlayLayer]);
    const frameOuter = el("div", { class: "video-frame-outer" }, [frameInner]);
    const stageWrap = el("main", { class: "video-stage-wrap stage-column" }, [video, frameOuter]);

    function fitStageCanvas() {
      if (!stageWrap.clientWidth || !stageWrap.clientHeight) return;
      const maxW = Math.max(160, stageWrap.clientWidth - 48);
      const maxH = Math.max(120, stageWrap.clientHeight - 36);
      const ratio = stageCanvas.width / Math.max(1, stageCanvas.height);
      let dw = maxW, dh = dw / ratio;
      if (dh > maxH) { dh = maxH; dw = dh * ratio; }
      stageCanvas.style.width = `${Math.floor(dw)}px`;
      stageCanvas.style.height = `${Math.floor(dh)}px`;
    }

    function renderStageFrame(t, blurTaps) {
      const dims = stageDimensions(960);
      if (stageCanvas.width !== dims.w || stageCanvas.height !== dims.h) {
        stageCanvas.width = dims.w;
        stageCanvas.height = dims.h;
      }
      drawComposition(stageCtx, stageCanvas.width, stageCanvas.height, t, blurTaps || 3, false);
      fitStageCanvas();
      updateLiveCaptions(t);
    }

    let rafId = null;
    function startLoop() {
      if (rafId) return;
      const tick = () => {
        const t = video.currentTime || 0;
        if (!video.paused) {
          const seg = state.segments.find((s) => t >= s.start && t < s.end);
          if (seg && seg.removed) {
            const nextKept = state.segments.find((s) => !s.removed && s.start >= seg.end - 0.01);
            if (nextKept) video.currentTime = nextKept.start;
            else video.pause();
          }
        }
        renderStageFrame(video.currentTime || 0, 3);
        timeCode.innerHTML = `${formatTime(video.currentTime || 0)} <span>/ ${formatTime(duration)}</span>`;
        playhead.style.left = `${Math.min(100, Math.max(0, ((video.currentTime || 0) / duration) * 100)).toFixed(3)}%`;
        if (!video.paused) rafId = requestAnimationFrame(tick);
        else rafId = null;
      };
      rafId = requestAnimationFrame(tick);
    }

    function handleStageClick(e) {
      if (state.pickMode) {
        const r = stageCanvas.getBoundingClientRect();
        const fx = Math.max(0.08, Math.min(0.92, (e.clientX - r.left) / Math.max(1, r.width)));
        const fy = Math.max(0.08, Math.min(0.92, (e.clientY - r.top) / Math.max(1, r.height)));
        pushHistory();
        if (state.pickMode === "zoom") {
          state.zoomKeyframes.push({
            id: Math.random().toString(36).slice(2, 8),
            start: Number(video.currentTime.toFixed(2)),
            duration: 2.6, scale: 1.55, fx, fy
          });
          showToast("Motion-blur zoom keyframe added");
        } else {
          state.focusRings.push({
            id: Math.random().toString(36).slice(2, 8),
            start: Number(video.currentTime.toFixed(2)),
            duration: 2.0, fx, fy
          });
          showToast("Focus spotlight ring added");
        }
        state.pickMode = null;
        renderStageFrame(video.currentTime || 0, 3);
        renderTimeline();
        syncInspectorUI();
        return;
      }
      togglePlay();
    }

    function applyAudioAndSizing() {
      video.playbackRate = state.speed;
      video.muted = state.muted;
      video.loop = state.loop;
      video.volume = Math.min(1, Math.max(0, state.volume));
      if (gainNode) gainNode.gain.value = state.muted ? 0 : state.volume;
      if (clarityFilter) clarityFilter.frequency.value = state.voiceClarity ? 110 : 10;
      if (volSlider) {
        const pct = Math.round((state.muted ? 0 : state.volume) * 100);
        volSlider.value = String(pct);
        volSlider.style.setProperty("--pct", `${Math.min(100, pct / 2)}%`);
      }
      if (volVal) volVal.textContent = `${Math.round((state.muted ? 0 : state.volume) * 100)}%`;
      if (muteBtn) muteBtn.innerHTML = (state.muted || state.volume <= 0.01) ? Icons.volumeOff : Icons.volume;
      updateKeptPill();
      renderStageFrame(video.currentTime || 0, 3);
    }

    function updateLiveCaptions(t) {
      if (state.captionsEnabled && state.transcript.length > 0) {
        const active = state.transcript.find((seg) => t >= seg.start && t <= seg.end);
        if (active && active.text) {
          liveCaptionNode.className = `live-caption style-${state.captionStyle} pos-${state.captionPosition}`;
          liveCaptionNode.style.fontSize = `${state.captionSize}px`;
          liveCaptionNode.style.display = "block";
          if (state.captionStyle === "karaoke") {
            const words = active.text.split(/\s+/);
            const prog = Math.max(0, Math.min(0.999, (t - active.start) / Math.max(0.05, active.end - active.start)));
            const ai = Math.floor(prog * words.length);
            liveCaptionNode.innerHTML = "";
            words.forEach((wd, i) => {
              if (i > 0) liveCaptionNode.appendChild(document.createTextNode(" "));
              liveCaptionNode.appendChild(el("span", { class: i === ai ? "kw-active" : "", text: wd }));
            });
          } else {
            liveCaptionNode.textContent = active.text;
          }
        } else {
          liveCaptionNode.style.display = "none";
        }
      } else {
        liveCaptionNode.style.display = "none";
      }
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

    video.addEventListener("loadeddata", () => {
      autoColors = extractDominantColors(video);
      autoColorsSampled = true;
      renderStageFrame(video.currentTime || 0, 3);
    });
    video.addEventListener("seeked", () => {
      renderStageFrame(video.currentTime || 0, 3);
      timeCode.innerHTML = `${formatTime(video.currentTime || 0)} <span>/ ${formatTime(duration)}</span>`;
      playhead.style.left = `${Math.min(100, Math.max(0, ((video.currentTime || 0) / duration) * 100)).toFixed(3)}%`;
    });
    video.addEventListener("play", () => {
      playBtnOverlay.classList.add("is-playing");
      playBtnDock.innerHTML = Icons.pause;
      startLoop();
    });
    video.addEventListener("pause", () => {
      playBtnOverlay.classList.remove("is-playing");
      playBtnDock.innerHTML = Icons.play;
    });

    // Inspector Tabs
    const tabDefs = [
      { id: "style", label: "Style" },
      { id: "motion", label: "Motion" },
      { id: "transcript", label: "Captions" },
      { id: "export", label: "Save" }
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

    function applyComplexityMode() {
      const isSimple = state.complexity === "simple";
      frameShotBtn.style.display = isSimple ? "none" : "";
      helpBtn.style.display = isSimple ? "none" : "";
      metaReadout.style.display = isSimple ? "none" : "";
      loopBtn.style.display = isSimple ? "none" : "";
      rotateBtnDock.style.display = isSimple ? "none" : "";
      tabBtns.motion.style.display = isSimple ? "none" : "";
      if (isSimple && state.activeTab === "motion") {
        state.activeTab = "style";
      }
      if (isSimple && state.pickMode) {
        state.pickMode = null;
      }
      syncTabs();
    }

    function syncInspectorUI() {
      inspectorBody.innerHTML = "";
      if (state.activeTab === "style") buildStyleTab();
      else if (state.activeTab === "motion") buildMotionTab();
      else if (state.activeTab === "transcript") buildTranscriptTab();
      else buildExportTab();
    }

    function buildStyleTab() {
      // Custom wallpaper uploader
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
            renderStageFrame(video.currentTime || 0, 3);
            syncInspectorUI();
            showToast("Custom background applied");
          };
          img.src = URL.createObjectURL(f);
        }
      });

      const bdGrid = el("div", { class: "backdrop-grid" });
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
              renderStageFrame(video.currentTime || 0, 3);
              syncInspectorUI();
            }
          }));
        } else {
          bdGrid.appendChild(el("button", {
            type: "button",
            class: state.frame.backdrop === b.id ? "backdrop-swatch is-active" : "backdrop-swatch",
            style: { background: b.css },
            "aria-label": b.name,
            "data-tip": b.name,
            onClick: () => {
              pushHistory();
              state.frame.backdrop = b.id;
              renderStageFrame(video.currentTime || 0, 3);
              syncInspectorUI();
            }
          }));
        }
      });

      const customBdControls = [];
      if (state.frame.backdrop === "solid") {
        customBdControls.push(el("div", { class: "control-inline" }, [
          el("span", { class: "control-label", text: "Solid color" }),
          el("input", { type: "color", value: state.frame.customColor, onInput: (e) => { state.frame.customColor = e.target.value; renderStageFrame(video.currentTime || 0, 3); } })
        ]));
      } else if (state.frame.backdrop === "gradient") {
        customBdControls.push(
          el("div", { class: "control-inline" }, [
            el("span", { class: "control-label", text: "Gradient stops" }),
            el("div", { class: "topbar-group" }, [
              el("input", { type: "color", value: state.frame.gradA, onInput: (e) => { state.frame.gradA = e.target.value; renderStageFrame(video.currentTime || 0, 3); } }),
              el("input", { type: "color", value: state.frame.gradB, onInput: (e) => { state.frame.gradB = e.target.value; renderStageFrame(video.currentTime || 0, 3); } })
            ])
          ]),
          createSliderRow({ label: "Angle", min: 0, max: 360, unit: "°", value: state.frame.gradAngle, defaultValue: 135, onInput: (v) => { state.frame.gradAngle = v; renderStageFrame(video.currentTime || 0, 3); } })
        );
      } else if (state.frame.backdrop === "image") {
        customBdControls.push(
          el("button", { class: "btn btn-sm btn-block", html: `${Icons.upload}<span>Replace background image</span>`, onClick: () => bgFile.click() }),
          createSliderRow({ label: "Background blur", min: 0, max: 24, unit: "px", value: state.frame.bgBlur, defaultValue: 0, onInput: (v) => { state.frame.bgBlur = v; renderStageFrame(video.currentTime || 0, 3); } }),
          createSliderRow({ label: "Background dim", min: 0, max: 70, unit: "%", value: state.frame.bgDim, defaultValue: 0, onInput: (v) => { state.frame.bgDim = v; renderStageFrame(video.currentTime || 0, 3); } })
        );
      }

      const isSimple = state.complexity === "simple";
      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("h3", { class: "section-title", text: "Framing & backdrop" }),
        createSegments([
          { label: "Orig", value: "original" },
          { label: "16:9", value: "16:9" },
          { label: "9:16", value: "9:16" },
          { label: "1:1", value: "1:1" },
          { label: "4:5", value: "4:5" }
        ], state.frame.aspect, (v) => { pushHistory(); state.frame.aspect = v; renderStageFrame(video.currentTime || 0, 3); }),
        bdGrid,
        isSimple ? null : modeRow,
        bgFile,
        ...(isSimple ? [] : customBdControls),
        createSegments(
          isSimple
            ? [
                { label: "None", value: "none" },
                { label: "Dark", value: "macos-dark" },
                { label: "Light", value: "macos-light" }
              ]
            : [
                { label: "None", value: "none" },
                { label: "macOS", value: "macos-dark" },
                { label: "Light", value: "macos-light" },
                { label: "Browser", value: "browser" },
                { label: "Glass", value: "glass" }
              ],
          state.frame.chrome,
          (v) => { pushHistory(); state.frame.chrome = v; renderStageFrame(video.currentTime || 0, 3); }
        ),
        createSliderRow({ label: "Padding", min: 0, max: 96, unit: "px", value: state.frame.padding, defaultValue: 36, onInput: (v) => { state.frame.padding = v; renderStageFrame(video.currentTime || 0, 3); }, onChange: pushHistory }),
        createSliderRow({ label: "Radius", min: 0, max: 32, unit: "px", value: state.frame.radius, defaultValue: 14, onInput: (v) => { state.frame.radius = v; renderStageFrame(video.currentTime || 0, 3); }, onChange: pushHistory }),
        isSimple ? null : createSliderRow({ label: "Shadow", min: 0, max: 100, unit: "%", value: state.frame.shadow, defaultValue: 52, onInput: (v) => { state.frame.shadow = v; renderStageFrame(video.currentTime || 0, 3); }, onChange: pushHistory })
      ]));

      // Color Looks (top 6 in Simple, all 12 + Fine Grading in Advanced)
      const looksToShow = isSimple ? VIDEO_LOOKS.slice(0, 6) : VIDEO_LOOKS;
      const lookGrid = el("div", { class: "preset-grid" });
      looksToShow.forEach((lk) => {
        lookGrid.appendChild(el("button", {
          type: "button",
          class: state.grade.look === lk.id ? "preset-chip is-active" : "preset-chip",
          onClick: () => { pushHistory(); state.grade = { look: lk.id, ...lk.vals }; renderStageFrame(video.currentTime || 0, 3); syncInspectorUI(); }
        }, [el("span", { class: "preset-swatch", style: { background: lk.chip } }), el("span", { text: lk.name })]));
      });

      const fineGrade = el("details", { class: "inspector-disclosure" }, [
        el("summary", { text: "Fine color grading" }),
        el("div", { class: "disclosure-body" }, [
          createSliderRow({ label: "Exposure", min: -50, max: 50, value: state.grade.brightness, defaultValue: 0, onInput: (v) => { state.grade.brightness = v; renderStageFrame(video.currentTime || 0, 3); } }),
          createSliderRow({ label: "Contrast", min: -50, max: 50, value: state.grade.contrast, defaultValue: 0, onInput: (v) => { state.grade.contrast = v; renderStageFrame(video.currentTime || 0, 3); } }),
          createSliderRow({ label: "Saturation", min: -100, max: 100, value: state.grade.saturation, defaultValue: 0, onInput: (v) => { state.grade.saturation = v; renderStageFrame(video.currentTime || 0, 3); } }),
          createSliderRow({ label: "Warmth", min: -50, max: 50, value: state.grade.warmth, defaultValue: 0, onInput: (v) => { state.grade.warmth = v; renderStageFrame(video.currentTime || 0, 3); } }),
          createSliderRow({ label: "Vignette", min: 0, max: 100, unit: "%", value: state.grade.vignette, defaultValue: 0, onInput: (v) => { state.grade.vignette = v; renderStageFrame(video.currentTime || 0, 3); } }),
          createSliderRow({ label: "Film grain", min: 0, max: 100, unit: "%", value: state.grade.grain, defaultValue: 0, onInput: (v) => { state.grade.grain = v; renderStageFrame(video.currentTime || 0, 3); } })
        ])
      ]);

      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("h3", { class: "section-title", text: "Color looks" }),
        lookGrid,
        isSimple ? null : fineGrade
      ]));

      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("div", { class: "section-head" }, [
          el("h3", { class: "section-title", text: "Audio" }),
          el("button", { type: "button", class: "btn btn-sm", text: "Auto-normalize", onClick: autoNormalizeVolume })
        ]),
        createSliderRow({ label: "Volume", min: 0, max: 200, unit: "%", value: Math.round(state.volume * 100), defaultValue: 100, onInput: (v) => { ensureWebAudio(); state.volume = v / 100; state.muted = v === 0; applyAudioAndSizing(); } }),
        isSimple ? null : createSwitchRow("Voice clarity EQ", state.voiceClarity, (v) => { ensureWebAudio(); state.voiceClarity = v; applyAudioAndSizing(); }),
        isSimple ? null : createSwitchRow("Fade in / out", state.fadeAudio, (v) => { state.fadeAudio = v; }),
        isSimple ? el("button", {
          type: "button", class: "btn btn-ghost btn-sm",
          text: "Switch to Advanced for motion blur, zooms & silence cut",
          onClick: () => {
            state.complexity = "advanced";
            setComplexityMode("advanced");
            modeSwitch.setMode("advanced");
            applyComplexityMode();
          }
        }) : null
      ]));
    }

    function buildMotionTab() {
      // Motion Blur controls
      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("h3", { class: "section-title", text: "Motion blur" }),
        el("p", { class: "helper-note", text: "Applies smooth directional shutter blur automatically during zoom and pan moves while keeping still frames razor sharp." }),
        createSwitchRow("Enable motion blur", state.motionBlur.enabled, (v) => { pushHistory(); state.motionBlur.enabled = v; renderStageFrame(video.currentTime || 0, 3); }),
        createSliderRow({ label: "Shutter strength", min: 0, max: 100, unit: "%", value: state.motionBlur.strength, defaultValue: 65, onInput: (v) => { state.motionBlur.strength = v; renderStageFrame(video.currentTime || 0, 3); }, onChange: pushHistory }),
        createSegments([
          { label: "Smooth", value: "smooth" },
          { label: "Snappy", value: "snappy" },
          { label: "Cinema", value: "cinema" }
        ], state.motionBlur.easing, (v) => { pushHistory(); state.motionBlur.easing = v; renderStageFrame(video.currentTime || 0, 3); })
      ]));

      // Zoom keyframes
      const zList = el("div", { class: "keyframe-list" });
      state.zoomKeyframes.forEach((kf, i) => {
        zList.appendChild(el("div", { class: "chapter-row" }, [
          el("button", { class: "time-jump", text: formatClock(kf.start), onClick: () => { video.currentTime = kf.start; } }),
          el("span", { class: "chapter-title", text: `${kf.scale.toFixed(1)}× for ${kf.duration}s` }),
          el("button", { class: "btn btn-ghost btn-icon btn-sm", html: Icons.trash, "aria-label": "Remove zoom", onClick: () => { pushHistory(); state.zoomKeyframes.splice(i, 1); renderTimeline(); syncInspectorUI(); renderStageFrame(video.currentTime || 0, 3); } })
        ]));
      });
      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("h3", { class: "section-title", text: "Zoom keyframes" }),
        el("button", {
          class: state.pickMode === "zoom" ? "btn btn-primary btn-block" : "btn btn-block",
          text: state.pickMode === "zoom" ? "Click target on video…" : "Pick zoom target at playhead",
          onClick: () => { state.pickMode = state.pickMode === "zoom" ? null : "zoom"; syncInspectorUI(); }
        }),
        zList.children.length ? zList : null
      ]));

      // Focus spotlight rings
      const rList = el("div", { class: "keyframe-list" });
      state.focusRings.forEach((ring, i) => {
        rList.appendChild(el("div", { class: "chapter-row" }, [
          el("button", { class: "time-jump", text: formatClock(ring.start), onClick: () => { video.currentTime = ring.start; } }),
          el("span", { class: "chapter-title", text: `Spotlight ring (${ring.duration}s)` }),
          el("button", { class: "btn btn-ghost btn-icon btn-sm", html: Icons.trash, "aria-label": "Remove ring", onClick: () => { pushHistory(); state.focusRings.splice(i, 1); syncInspectorUI(); renderStageFrame(video.currentTime || 0, 3); } })
        ]));
      });
      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("h3", { class: "section-title", text: "Focus callouts" }),
        el("button", {
          class: state.pickMode === "ring" ? "btn btn-primary btn-block" : "btn btn-block",
          text: state.pickMode === "ring" ? "Click spot to highlight…" : "Add focus ring at playhead",
          onClick: () => { state.pickMode = state.pickMode === "ring" ? null : "ring"; syncInspectorUI(); }
        }),
        rList.children.length ? rList : null
      ]));

      // Timed lower-thirds / title cards
      const ovInput = el("input", { class: "input", placeholder: "Lower-third or title text…" });
      const ovList = el("div", { class: "chapter-list" });
      state.overlays.forEach((ov, i) => {
        ovList.appendChild(el("div", { class: "chapter-row" }, [
          el("button", { class: "time-jump", text: formatClock(ov.start), onClick: () => { video.currentTime = ov.start; } }),
          el("span", { class: "chapter-title", text: ov.text }),
          el("button", { class: "btn btn-ghost btn-icon btn-sm", html: Icons.trash, "aria-label": "Delete callout", onClick: () => { state.overlays.splice(i, 1); schedulePersistState(); syncInspectorUI(); renderStageFrame(video.currentTime || 0, 3); } })
        ]));
      });
      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("h3", { class: "section-title", text: "Title badges" }),
        el("div", { class: "share-row" }, [
          ovInput,
          el("button", { class: "btn btn-sm", text: "Add", onClick: () => {
            if (!ovInput.value.trim()) return;
            const s = Number(video.currentTime.toFixed(1));
            state.overlays.push({ start: s, end: Math.min(duration, Number((s + 3.5).toFixed(1))), text: ovInput.value.trim(), position: "bottom" });
            ovInput.value = "";
            schedulePersistState(); syncInspectorUI(); renderStageFrame(video.currentTime || 0, 3);
          } })
        ]),
        ovList
      ]));

      // Chapters
      const chInput = el("input", { class: "input", placeholder: "Chapter title…" });
      const chList = el("div", { class: "chapter-list" });
      state.chapters.forEach((ch, i) => {
        chList.appendChild(el("div", { class: "chapter-row" }, [
          el("button", { class: "time-jump", text: formatClock(ch.time), onClick: () => { video.currentTime = ch.time; } }),
          el("span", { class: "chapter-title", text: ch.title }),
          el("button", { class: "btn btn-ghost btn-icon btn-sm", html: Icons.trash, "aria-label": "Delete chapter", onClick: () => { state.chapters.splice(i, 1); schedulePersistState(); renderTimeline(); syncInspectorUI(); } })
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
            schedulePersistState(); renderTimeline(); syncInspectorUI();
          } })
        ]),
        chList
      ]));

      // Silence cutter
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

    function buildTranscriptTab() {
      const transBtn = el("button", {
        class: "btn btn-primary btn-block",
        html: `${Icons.mic}<span>Transcribe audio</span>`,
        onClick: async () => {
          transBtn.disabled = true;
          transBtn.querySelector("span").textContent = "Transcribing…";
          try {
            const res = await API.transcribe(session.id);
            if (!res.ok) showToast(res.reason || "Could not transcribe audio", true);
            else {
              state.transcript = Array.isArray(res.segments) ? res.segments : [];
              showToast(`Transcribed ${state.transcript.length} segment${state.transcript.length === 1 ? "" : "s"}`);
              syncInspectorUI();
              updateLiveCaptions(video.currentTime || 0);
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
            schedulePersistState();
            syncInspectorUI();
            updateLiveCaptions(video.currentTime || 0);
            showToast(`Imported ${parsed.length} caption lines`);
          } else showToast("No valid SRT/VTT timestamps found", true);
        }
      });

      const isSimple = state.complexity === "simple";
      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        transBtn,
        isSimple ? null : el("div", { class: "share-row" }, [
          el("button", { class: "btn btn-sm", style: { flex: "1" }, text: "Add caption", onClick: () => {
            const s = Number(video.currentTime.toFixed(1));
            state.transcript.push({ start: s, end: Math.min(duration, Number((s + 3).toFixed(1))), text: "New caption" });
            state.transcript.sort((a, b) => a.start - b.start);
            schedulePersistState(); syncInspectorUI(); updateLiveCaptions(video.currentTime || 0);
          } }),
          el("button", { class: "btn btn-sm", style: { flex: "1" }, text: "Import SRT", onClick: () => fileInput.click() }),
          fileInput
        ]),
        !isSimple && state.transcript.length > 0 ? el("div", { class: "share-row" }, [
          el("button", { class: "btn btn-sm", style: { flex: "1" }, text: "Export SRT", onClick: () => {
            const srt = state.transcript.map((seg, i) => `${i + 1}\n${formatSRTTime(seg.start)} --> ${formatSRTTime(seg.end)}\n${seg.text}`).join("\n\n");
            triggerDownload(new Blob([srt], { type: "text/plain" }), `${(session.title || "captions")}.srt`);
          } }),
          el("button", { class: "btn btn-sm", style: { flex: "1" }, text: "Copy text", onClick: () => {
            navigator.clipboard?.writeText(state.transcript.map((s) => s.text).join(" ")).then(() => showToast("Transcript copied"));
          } })
        ]) : null
      ]));

      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        createSwitchRow("Burn-in captions", state.captionsEnabled, (v) => { state.captionsEnabled = v; updateLiveCaptions(video.currentTime || 0); }),
        createSegments([
          { label: "Karaoke", value: "karaoke" },
          { label: "Pill", value: "pill" },
          { label: "Bold", value: "bold" },
          { label: "Min", value: "minimal" }
        ], state.captionStyle, (v) => { state.captionStyle = v; updateLiveCaptions(video.currentTime || 0); }),
        isSimple ? null : createSliderRow({ label: "Caption size", min: 14, max: 36, unit: "px", value: state.captionSize, defaultValue: 22, onInput: (v) => { state.captionSize = v; updateLiveCaptions(video.currentTime || 0); } }),
        isSimple ? null : createSegments([
          { label: "Top", value: "top" },
          { label: "Bottom", value: "bottom" }
        ], state.captionPosition, (v) => { state.captionPosition = v; updateLiveCaptions(video.currentTime || 0); })
      ]));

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
          list.appendChild(el("div", { class: "transcript-item", "data-start": seg.start, "data-end": seg.end }, [
            el("div", { class: "transcript-meta" }, [
              el("button", { type: "button", class: "time-jump", text: `${formatClock(seg.start)}–${formatClock(seg.end)}`, onClick: () => { video.currentTime = seg.start; } }),
              el("div", { class: "topbar-group", style: { gap: "4px" } }, [
                el("button", {
                  type: "button", class: "btn btn-ghost btn-sm", text: "Cut clip",
                  onClick: () => {
                    pushHistory();
                    if (cutRange(seg.start, seg.end)) { renderTimeline(); showToast("Removed segment"); }
                    else showToast("At least one clip must remain", true);
                  }
                }),
                el("button", {
                  type: "button", class: "btn btn-ghost btn-icon btn-sm", "aria-label": "Delete line", html: Icons.trash,
                  onClick: () => { state.transcript.splice(idx, 1); schedulePersistState(); renderTranscriptList(); updateLiveCaptions(video.currentTime || 0); }
                })
              ])
            ]),
            el("textarea", {
              class: "textarea", value: seg.text, style: { minHeight: "42px", fontSize: "12px" },
              onInput: (e) => { seg.text = e.target.value; updateLiveCaptions(video.currentTime || 0); },
              onChange: schedulePersistState
            })
          ]));
        });
      }
      renderTranscriptList();
      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("h3", { class: "section-title", text: "Lines" }),
        state.transcript.length > 0 ? searchInput : null,
        list
      ]));
    }

    function buildExportTab() {
      const isSimple = state.complexity === "simple";
      const folderName = session.saveFolderName || "Desktop";
      const progFill = el("div", { class: "progress-fill" });
      const progWrap = el("div", { class: "control-row", style: { display: "none" } }, [
        el("span", { class: "control-label", text: "Rendering studio video…" }),
        el("div", { class: "progress-track" }, [progFill])
      ]);

      const mp4Btn = el("button", {
        class: "btn btn-primary btn-block",
        "data-idle-label": `Save MP4 to ${folderName}`,
        html: `${Icons.save}<span>Save MP4 to ${folderName}</span>`,
        onClick: async () => { await saveNativeMP4(mp4Btn); }
      });

      const webmBtn = el("button", {
        class: "btn btn-block",
        "data-render-webm": "1",
        disabled: state.isRendering,
        html: `${Icons.download}<span>Render & save styled WebM</span>`,
        onClick: async () => {
          if (state.isRendering) return;
          state.isRendering = true;
          webmBtn.disabled = true;
          progWrap.style.display = "flex";
          try {
            const blob = await renderStudioWebM((p) => { progFill.style.transform = `scaleX(${Math.max(0, Math.min(1, p)).toFixed(3)})`; });
            const res = await API.saveExport(session.id, blob, "webm");
            showToast(`Rendered ${res.filename} to ${res.folder}`);
          } catch (err) { showToast(err.message || "Render failed", true); }
          finally {
            state.isRendering = false;
            webmBtn.disabled = false;
            progWrap.style.display = "none";
            progFill.style.transform = "scaleX(0)";
          }
        }
      });

      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("h3", { class: "section-title", text: "Fast hardware export (MP4)" }),
        el("p", { class: "helper-note", text: "Exports cuts, rotation, speed, and volume boost (0–200%) via macOS hardware encoding." }),
        mp4Btn,
        el("button", {
          type: "button",
          class: "btn btn-block",
          html: `${Icons.download}<span>Download raw MP4</span>`,
          onClick: async () => {
            try {
              const r = await fetch(session.mediaURL);
              const b = await r.blob();
              triggerDownload(b, `${(session.title || "choxieshoot").replace(/[^\w\-]+/g, "-")}.mp4`);
              showToast("Download started");
            } catch { showToast("Could not download MP4", true); }
          }
        })
      ]));

      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("h3", { class: "section-title", text: "Full studio render (WebM)" }),
        el("p", { class: "helper-note", text: "Bakes backdrops, window frame, color look, zooms, and captions." }),
        isSimple ? null : createSegments([
          { label: "30 fps", value: 30 },
          { label: "60 fps", value: 60 }
        ], state.exportFPS, (v) => { state.exportFPS = v; }),
        isSimple ? null : createSegments([
          { label: "Standard", value: "std" },
          { label: "High bitrate", value: "high" }
        ], state.exportQuality, (v) => { state.exportQuality = v; }),
        progWrap,
        webmBtn
      ]));

      inspectorBody.appendChild(el("div", { class: "inspector-section" }, [
        el("h3", { class: "section-title", text: "Share" }),
        el("div", { class: "share-row" }, [
          isSimple ? null : el("button", { class: "btn btn-sm", style: { flex: "1" }, html: `${Icons.frame}<span>Edit frame</span>`, onClick: extractFrameToPhotoStudio }),
          el("button", { class: "btn btn-sm", style: { flex: "1" }, html: `${Icons.link}<span>Share link</span>`, onClick: openShare })
        ])
      ]));
    }

    function safeSeek(sec) {
      return new Promise((resolve) => {
        if (Math.abs(video.currentTime - sec) <= 0.02) {
          resolve();
          return;
        }
        let settled = false;
        const finish = () => {
          if (settled) return;
          settled = true;
          clearTimeout(timer);
          video.removeEventListener("seeked", finish);
          resolve();
        };
        const timer = setTimeout(finish, 600);
        video.addEventListener("seeked", finish);
        video.currentTime = sec;
      });
    }

    async function renderStudioWebM(onProgress) {
      if (!window.MediaRecorder) throw new Error("MediaRecorder unavailable in this browser.");
      ensureWebAudio();
      if (audioCtx && audioCtx.state === "suspended") await audioCtx.resume().catch(() => {});
      if (video.readyState < 2) {
        await new Promise((resolve) => {
          const timer = setTimeout(resolve, 2000);
          video.addEventListener("loadeddata", () => { clearTimeout(timer); resolve(); }, { once: true });
        });
      }
      const dims = stageDimensions(1280);
      const off = document.createElement("canvas");
      off.width = dims.w; off.height = dims.h;
      const oc = off.getContext("2d");
      const canvasStream = off.captureStream(state.exportFPS);
      if (recordDest && session.hasAudio) {
        recordDest.stream.getAudioTracks().forEach((tr) => canvasStream.addTrack(tr));
      }
      const mimes = [
        "video/webm;codecs=vp9,opus",
        "video/webm;codecs=vp8,opus",
        "video/webm;codecs=vp9",
        "video/webm"
      ];
      const chosenMime = mimes.find((m) => MediaRecorder.isTypeSupported(m));
      const bitrate = state.exportQuality === "high" ? 7500000 : 3800000;
      const rec = chosenMime
        ? new MediaRecorder(canvasStream, { mimeType: chosenMime, videoBitsPerSecond: bitrate })
        : new MediaRecorder(canvasStream, { videoBitsPerSecond: bitrate });
      const chunks = [];
      rec.ondataavailable = (e) => { if (e.data && e.data.size > 0) chunks.push(e.data); };
      const done = new Promise((resolve, reject) => {
        rec.onerror = (ev) => reject(ev.error || new Error("Recording error"));
        rec.onstop = () => {
          const blob = new Blob(chunks, { type: "video/webm" });
          if (blob.size === 0) reject(new Error("Rendered video was empty."));
          else resolve(blob);
        };
      });

      const firstKept = state.segments.find((s) => !s.removed);
      const startSec = firstKept ? firstKept.start : 0;
      const prevTime = video.currentTime;
      const prevLoop = video.loop;
      video.loop = false;
      video.pause();
      await safeSeek(startSec);
      drawComposition(oc, off.width, off.height, startSec, 5, true);

      rec.start(100);
      await video.play().catch(() => { throw new Error("Browser blocked playback for rendering."); });
      const maxWallMs = Math.max(8000, Math.round(duration * 4000));
      const startedAt = Date.now();
      await new Promise((resolve) => {
        const tick = () => {
          const t = video.currentTime;
          if (Date.now() - startedAt > maxWallMs) { resolve(); return; }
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
          drawComposition(oc, off.width, off.height, t, 5, true);
          if (video.paused || video.ended || t >= duration - 0.05) { resolve(); return; }
          requestAnimationFrame(tick);
        };
        requestAnimationFrame(tick);
      });
      if (rec.state !== "inactive") rec.stop();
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
      onClick: () => { state.loop = !state.loop; loopBtn.classList.toggle("is-active", state.loop); applyAudioAndSizing(); }
    });
    const speedSel = el("select", {
      class: "select", style: { width: "70px", height: "28px", fontSize: "12px" }, "aria-label": "Playback speed",
      onChange: (e) => { pushHistory(); state.speed = Number(e.target.value); applyAudioAndSizing(); }
    }, [0.5, 0.75, 1, 1.25, 1.5, 2, 3].map((v) => el("option", { value: v, text: `${v}×`, selected: Math.abs(state.speed - v) < 0.01 })));
    const muteBtn = el("button", {
      class: "btn btn-sm btn-icon", "aria-label": "Mute audio", html: state.muted ? Icons.volumeOff : Icons.volume,
      onClick: () => { pushHistory(); state.muted = !state.muted; applyAudioAndSizing(); }
    });
    const volVal = el("span", { class: "control-value", text: `${Math.round(state.volume * 100)}%` });
    const volSlider = el("input", {
      class: "slider", type: "range", min: 0, max: 200, value: Math.round(state.volume * 100),
      style: { width: "84px", "--pct": `${Math.min(100, Math.round(state.volume * 50))}%` },
      "aria-label": "Volume", "data-tip": "Volume (0–200%)",
      onInput: (e) => {
        ensureWebAudio();
        const pct = Number(e.target.value);
        state.volume = pct / 100;
        if (pct > 0 && state.muted) state.muted = false;
        applyAudioAndSizing();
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

    const resetCutsBtn = el("button", {
      class: "btn btn-sm btn-ghost",
      text: "Reset cuts",
      style: { display: "none" },
      "data-tip": "Restore all cut segments",
      onClick: () => {
        pushHistory();
        state.segments = [{ start: 0, end: duration, removed: false }];
        state.selectedSegIdx = 0;
        renderTimeline();
        showToast("Restored full clip");
      }
    });

    const rotateBtnDock = el("button", { class: "btn btn-sm", html: `${Icons.rotate}<span>Rotate</span>`, "aria-label": "Rotate 90°", "data-tip": "Rotate 90°", onClick: () => { pushHistory(); state.rotation = (state.rotation + 90) % 360; renderStageFrame(video.currentTime || 0, 3); } });

    const timelineToolbar = el("div", { class: "timeline-toolbar" }, [
      el("div", { class: "topbar-group" }, [playBtnDock, timeCode, keptPill, loopBtn, volGroup, speedSel]),
      el("div", { class: "topbar-group" }, [
        el("button", { class: "btn btn-sm", html: `${Icons.scissors}<span>Split</span>`, "data-tip": "Split at playhead (S)", onClick: splitAtPlayhead }),
        el("button", { class: "btn btn-sm", html: `${Icons.trash}<span>Remove / Restore</span>`, "data-tip": "Remove or restore clip (Delete)", onClick: toggleRemoveSelected }),
        el("button", { class: "btn btn-sm", text: "Trim In", onClick: () => { pushHistory(); cutRange(0, video.currentTime); renderTimeline(); } }),
        el("button", { class: "btn btn-sm", text: "Trim Out", onClick: () => { pushHistory(); cutRange(video.currentTime, duration); renderTimeline(); } }),
        resetCutsBtn,
        rotateBtnDock
      ])
    ]);

    const ruler = el("div", { class: "timeline-ruler" });
    const filmCanvas = el("canvas", { class: "filmstrip-canvas" });
    const waveCanvas = el("canvas", { class: "waveform-canvas" });
    const segsLayer = el("div", { class: "timeline-segments" });
    const playhead = el("div", { class: "timeline-playhead", style: { left: "0%" } });
    const hoverLine = el("div", { class: "timeline-hover-line" });
    const hoverTip = el("div", { class: "timeline-hover-tip" });
    const trackArea = el("div", { class: "timeline-track-area" }, [ruler, filmCanvas, waveCanvas, segsLayer, playhead, hoverLine, hoverTip]);

    trackArea.addEventListener("pointermove", (e) => {
      const r = trackArea.getBoundingClientRect();
      const ratio = Math.max(0, Math.min(1, (e.clientX - r.left) / Math.max(1, r.width)));
      hoverLine.classList.add("is-visible");
      hoverLine.style.left = `${(ratio * 100).toFixed(2)}%`;
      hoverTip.classList.add("is-visible");
      hoverTip.style.left = `${(ratio * 100).toFixed(2)}%`;
      hoverTip.textContent = formatTime(ratio * duration);
    });
    trackArea.addEventListener("pointerleave", () => {
      hoverLine.classList.remove("is-visible");
      hoverTip.classList.remove("is-visible");
    });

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
          if (idx >= thumbCount) { filmFrames = frames; drawFilmstrip(); probe.src = ""; return; }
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
      waveCanvas.height = Math.round(24 * (window.devicePixelRatio || 1));
      const wc = waveCanvas.getContext("2d");
      wc.clearRect(0, 0, waveCanvas.width, waveCanvas.height);
      if (!decodedAudio) return;
      const data = decodedAudio.getChannelData(0);
      const step = Math.ceil(data.length / waveCanvas.width);
      const mid = waveCanvas.height / 2;
      wc.fillStyle = "rgba(255,107,74,0.62)";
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

    function drawRuler() {
      ruler.innerHTML = "";
      const width = trackArea.clientWidth || 720;
      const safeDur = Math.max(0.5, duration || 1);
      const targetTicks = Math.max(4, Math.min(14, Math.floor(width / 76)));
      const candidates = [0.5, 1, 2, 5, 10, 15, 30, 60, 120, 300];
      let step = candidates[candidates.length - 1];
      for (const c of candidates) {
        if (safeDur / c <= targetTicks) { step = c; break; }
      }
      for (let t = 0; t <= safeDur + 0.001; t += step) {
        const pct = Math.min(100, (t / safeDur) * 100);
        const tick = el("span", {
          class: `timeline-tick${t === 0 ? " is-start" : (pct > 96 ? " is-end" : "")}`,
          style: { left: `${pct.toFixed(2)}%` }
        }, [
          el("span", { class: "timeline-tick-label", text: formatClock(Math.min(safeDur, t)) })
        ]);
        ruler.appendChild(tick);
      }
    }

    function renderTimeline() {
      drawRuler();
      segsLayer.innerHTML = "";
      resetCutsBtn.style.display = state.segments.some((s) => s.removed) ? "" : "none";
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

    const timelineDock = el("footer", { class: "timeline-dock" }, [timelineToolbar, trackArea]);
    const workspace = el("div", { class: "workspace" }, [stageWrap, inspector]);
    root.appendChild(topbar);
    root.appendChild(workspace);
    root.appendChild(timelineDock);

    applyAudioAndSizing();
    applyComplexityMode();
    renderTimeline();
    generateFilmstripAsync();
    loadWaveformAsync();
    window.addEventListener("resize", () => { fitStageCanvas(); drawRuler(); drawFilmstrip(); drawWaveform(); });
    function addChapterAtPlayhead() {
      const t = Number((video.currentTime || 0).toFixed(1));
      const title = `Chapter ${state.chapters.length + 1}`;
      state.chapters.push({ time: t, title });
      state.chapters.sort((a, b) => a.time - b.time);
      schedulePersistState();
      renderTimeline();
      if (state.activeTab === "motion") syncInspectorUI();
      showToast(`Chapter added at ${formatClock(t)}`);
    }

    installCommandPalette(() => [
      { group: "Actions", label: video.paused ? "Play video" : "Pause video", shortcut: "Space", icon: video.paused ? Icons.play : Icons.pause, run: togglePlay },
      { group: "Actions", label: "Split clip at playhead", shortcut: "S", icon: Icons.scissors, run: splitAtPlayhead },
      { group: "Actions", label: "Remove / Restore selected clip", shortcut: "Delete", icon: Icons.trash, run: toggleRemoveSelected },
      { group: "Actions", label: "Reset all cuts", icon: Icons.rotate, run: () => {
        pushHistory();
        state.segments = [{ start: 0, end: duration, removed: false }];
        state.selectedSegIdx = 0;
        renderTimeline();
        showToast("Restored full clip");
      } },
      { group: "Actions", label: "Add chapter marker at playhead", shortcut: "M", icon: Icons.plus, run: addChapterAtPlayhead },
      { group: "Actions", label: "Auto-normalize audio volume", icon: Icons.volume, run: autoNormalizeVolume },
      { group: "Actions", label: "Detect silent pauses", icon: Icons.scissors, run: detectSilences },
      { group: "Actions", label: "Open current frame in Photo Studio", icon: Icons.frame, run: () => frameShotBtn.click() },
      { group: "Actions", label: "Share or create watch link", icon: Icons.share, run: openShare },
      { group: "Actions", label: "Save / Export video", shortcut: "⌘S", icon: Icons.save, run: () => exportTopBtn.click() },
      { group: "View", label: `Switch to ${state.complexity === "simple" ? "Advanced" : "Simple"} mode`, run: () => {
        state.complexity = setComplexityMode(state.complexity === "simple" ? "advanced" : "simple");
        modeSwitch.setMode(state.complexity);
        applyComplexityMode();
      } },
      { group: "View", label: "Toggle light / dark theme", icon: Icons.sun, run: () => { toggleTheme(); syncThemeIcon(); } },
      { group: "View", label: "Keyboard shortcuts", shortcut: "?", icon: Icons.help, run: () => openShortcutsModal("video") },
      { group: "Navigate", label: "Back to Library", icon: Icons.arrowLeft, run: () => { location.href = "/"; } }
    ]);

    window.addEventListener("keydown", (e) => {
      if (e.target.matches("input, textarea, select")) return;
      const mod = e.metaKey || e.ctrlKey;
      const k = e.key.toLowerCase();
      if (e.key === "?") { openShortcutsModal("video"); return; }
      if (mod && k === "z") { e.preventDefault(); e.shiftKey ? redo() : undo(); return; }
      if (mod && k === "s") { e.preventDefault(); exportTopBtn.click(); return; }
      if (e.key === " ") { e.preventDefault(); togglePlay(); return; }
      if (k === "j") { video.currentTime = Math.max(0, video.currentTime - 2); return; }
      if (k === "k") { video.pause(); return; }
      if (k === "l") { video.currentTime = Math.min(duration, video.currentTime + 2); return; }
      if (!mod && k === "m") { addChapterAtPlayhead(); return; }
      if (!mod && k === "s") splitAtPlayhead();
      if (e.key === "Backspace" || e.key === "Delete") toggleRemoveSelected();
      if (e.key === "ArrowLeft") video.currentTime = Math.max(0, video.currentTime - (e.shiftKey ? 0.5 : 1 / 30));
      if (e.key === "ArrowRight") video.currentTime = Math.min(duration, video.currentTime + (e.shiftKey ? 0.5 : 1 / 30));
      if (k === "i") { pushHistory(); cutRange(0, video.currentTime); renderTimeline(); }
      if (k === "o") { pushHistory(); cutRange(video.currentTime, duration); renderTimeline(); }
    });
  };
})();
