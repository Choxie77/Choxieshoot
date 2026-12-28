/* Choxieshoot Browser Studio — Library Home (all local videos & screenshots) */
(function () {
  "use strict";

  const {
    Icons, el, formatClock, showToast, installTooltips,
    toggleTheme, API, copyText,
    attachHoldToConfirm, installCommandPalette, openCommandPalette
  } = window.CSStudio;

  function formatRelative(iso) {
    if (!iso) return "";
    const d = new Date(iso);
    const diff = (Date.now() - d.getTime()) / 1000;
    if (isNaN(diff)) return "";
    if (diff < 60) return "Just now";
    if (diff < 3600) return `${Math.floor(diff / 60)}m ago`;
    if (diff < 86400) return `${Math.floor(diff / 3600)}h ago`;
    if (diff < 604800) return `${Math.floor(diff / 86400)}d ago`;
    return d.toLocaleDateString(undefined, { month: "short", day: "numeric" });
  }

  function formatBytes(n) {
    const b = Number(n) || 0;
    if (b < 1024) return `${b} B`;
    if (b < 1024 * 1024) return `${(b / 1024).toFixed(0)} KB`;
    return `${(b / (1024 * 1024)).toFixed(1)} MB`;
  }

  async function mountLibrary() {
    installTooltips();
    const root = document.getElementById("library-root");
    document.documentElement.setAttribute("data-mode", "photo");

    const state = {
      sessions: [],
      filter: "all",
      query: "",
      sort: "newest",
      loading: true,
      manageMode: false,
      selectedIds: new Set(),
      totalBytes: 0,
      retentionDays: 30
    };

    const fileInput = el("input", {
      type: "file",
      accept: "image/*,video/mp4,video/quicktime,video/webm",
      multiple: true,
      style: { display: "none" }
    });
    fileInput.addEventListener("change", () => {
      if (fileInput.files && fileInput.files.length) handleImportFiles(fileInput.files);
      fileInput.value = "";
    });
    document.body.appendChild(fileInput);

    // Topbar
    const themeBtn = el("button", {
      type: "button",
      class: "btn btn-ghost btn-icon",
      "data-tip": "Toggle light / dark",
      "aria-label": "Toggle theme",
      html: document.documentElement.getAttribute("data-theme") === "light" ? Icons.moon : Icons.sun,
      onClick: () => {
        const next = toggleTheme();
        themeBtn.innerHTML = next === "light" ? Icons.moon : Icons.sun;
      }
    });

    const manageBtn = el("button", {
      type: "button",
      class: "btn btn-ghost",
      html: `${Icons.checkSquare}<span>Manage</span>`,
      onClick: () => toggleManageMode()
    });

    const importBtn = el("button", {
      type: "button",
      class: "btn btn-primary",
      html: `${Icons.upload}<span>Import media</span>`,
      onClick: () => fileInput.click()
    });

    const cmdkBtn = el("button", {
      type: "button",
      class: "btn btn-ghost btn-sm cmdk-trigger",
      "data-tip": "Jump or run command (⌘K)",
      "aria-label": "Command palette",
      html: `${Icons.search}<kbd class="cmdk-kbd">⌘K</kbd>`,
      onClick: () => openCommandPalette()
    });

    const topbar = el("header", { class: "library-topbar" }, [
      el("div", { class: "library-topbar-inner" }, [
        el("div", { class: "topbar-group" }, [
          el("a", { class: "brand-mark", href: "/", html: `${Icons.aperture}<span>Choxieshoot</span>` }),
          el("span", { class: "bar-divider" }),
          el("span", { class: "meta-readout", text: "Local Studio" })
        ]),
        el("div", { class: "topbar-group" }, [cmdkBtn, themeBtn, manageBtn, importBtn])
      ])
    ]);

    // Filter header
    const countNode = el("span", { class: "library-count", text: "" });
    const searchInput = el("input", {
      type: "search",
      class: "library-search",
      placeholder: "Search titles or transcripts…",
      "aria-label": "Search library",
      onInput: (e) => { state.query = e.target.value.trim().toLowerCase(); renderGrid(); }
    });

    const filterDefs = [
      { id: "all", label: "All" },
      { id: "saved", label: "Saved" },
      { id: "video", label: "Videos" },
      { id: "photo", label: "Screenshots" }
    ];
    const filterBtns = filterDefs.map((opt) => el("button", {
      type: "button",
      class: opt.id === state.filter ? "seg-btn is-active" : "seg-btn",
      text: opt.label,
      onClick: () => {
        state.filter = opt.id;
        filterBtns.forEach((b, idx) => b.classList.toggle("is-active", filterDefs[idx].id === opt.id));
        renderGrid();
      }
    }));

    const sortSelect = el("select", {
      class: "select library-sort",
      "aria-label": "Sort captures",
      onChange: (e) => { state.sort = e.target.value; renderGrid(); }
    }, [
      el("option", { value: "newest", text: "Newest first" }),
      el("option", { value: "oldest", text: "Oldest first" }),
      el("option", { value: "title", text: "Title A–Z" }),
      el("option", { value: "size", text: "Largest first" })
    ]);

    const mainHeader = el("div", { class: "library-header" }, [
      el("div", { class: "library-heading-group" }, [
        el("h1", { class: "library-title", text: "Library" }),
        countNode
      ]),
      el("div", { class: "library-controls" }, [
        el("div", { class: "library-search-wrap" }, [
          el("span", { class: "library-search-icon", html: Icons.search }),
          searchInput
        ]),
        el("div", { class: "segments", role: "tablist" }, filterBtns),
        sortSelect
      ])
    ]);

    const manageBar = el("div", { class: "library-manage-bar", style: { display: "none" } });
    const gridWrap = el("div", { class: "library-grid-wrap" });
    const main = el("main", { class: "library-main" }, [mainHeader, manageBar, gridWrap]);

    const dropOverlay = el("div", { class: "drop-overlay" }, [
      el("div", { class: "drop-card" }, [
        el("div", { class: "drop-icon", html: Icons.upload }),
        el("p", { class: "modal-title", text: "Drop to open in Studio" }),
        el("p", { class: "helper-note", text: "PNG, JPEG, WebP, MP4, MOV, or WebM" })
      ])
    ]);

    root.innerHTML = "";
    root.appendChild(topbar);
    root.appendChild(main);
    document.body.appendChild(dropOverlay);

    // Drag-and-drop import anywhere on the page
    let dragDepth = 0;
    window.addEventListener("dragenter", (e) => {
      if (!e.dataTransfer || !Array.from(e.dataTransfer.types || []).includes("Files")) return;
      e.preventDefault();
      dragDepth++;
      dropOverlay.classList.add("is-active");
    });
    window.addEventListener("dragover", (e) => {
      if (dragDepth > 0) e.preventDefault();
    });
    window.addEventListener("dragleave", () => {
      dragDepth = Math.max(0, dragDepth - 1);
      if (dragDepth === 0) dropOverlay.classList.remove("is-active");
    });
    window.addEventListener("drop", (e) => {
      dragDepth = 0;
      dropOverlay.classList.remove("is-active");
      if (!e.dataTransfer || !e.dataTransfer.files || !e.dataTransfer.files.length) return;
      e.preventDefault();
      handleImportFiles(e.dataTransfer.files);
    });

    async function handleImportFiles(fileList) {
      const files = Array.from(fileList);
      let opened = null;
      for (const file of files) {
        try {
          showToast(`Importing ${file.name}…`);
          const created = await API.importMedia(file);
          state.sessions.unshift(created);
          opened = created;
        } catch (err) {
          showToast(err.message || `Could not import ${file.name}`, true);
        }
      }
      renderGrid();
      if (files.length === 1 && opened && opened.studioURL) {
        location.href = opened.studioURL;
      } else if (opened) {
        showToast(`Imported ${files.length} items`);
      }
    }

    function toggleManageMode(force) {
      state.manageMode = typeof force === "boolean" ? force : !state.manageMode;
      if (!state.manageMode) {
        state.selectedIds.clear();
      }
      manageBtn.classList.toggle("is-active", state.manageMode);
      manageBtn.innerHTML = state.manageMode ? `${Icons.check}<span>Done</span>` : `${Icons.checkSquare}<span>Manage</span>`;
      renderManageBar();
      renderGrid();
    }

    function recomputeTotalBytes() {
      state.totalBytes = state.sessions.reduce((sum, s) => sum + (Number(s.fileSize) || 0), 0);
    }

    function renderManageBar() {
      if (!state.manageMode) {
        manageBar.style.display = "none";
        manageBar.innerHTML = "";
        return;
      }
      manageBar.style.display = "flex";
      manageBar.innerHTML = "";
      const visible = filteredSessions();
      const count = state.selectedIds.size;
      const unsavedCount = state.sessions.filter((s) => !s.pinned).length;

      const selectAllBtn = el("button", {
        type: "button",
        class: "btn btn-ghost btn-sm",
        text: count > 0 && count === visible.length ? "Deselect all" : "Select all",
        onClick: () => {
          if (count > 0 && count === visible.length) {
            state.selectedIds.clear();
          } else {
            visible.forEach((s) => state.selectedIds.add(s.id));
          }
          renderManageBar();
          renderGrid();
        }
      });

      const pinSelectedBtn = el("button", {
        type: "button",
        class: "btn btn-ghost btn-sm",
        disabled: count === 0,
        html: `${Icons.bookmarkFill}<span>Save / Pin</span>`,
        onClick: async () => {
          const ids = Array.from(state.selectedIds);
          if (!ids.length) return;
          try {
            await Promise.all(ids.map((id) => API.patchSession(id, { pinned: true, saved: true })));
            state.sessions.forEach((s) => {
              if (state.selectedIds.has(s.id)) {
                s.pinned = true;
                s.saved = true;
              }
            });
            showToast(`Saved ${ids.length} item${ids.length === 1 ? "" : "s"}`);
            renderManageBar();
            renderGrid();
          } catch (err) {
            showToast(err.message || "Could not pin selected items", true);
          }
        }
      });

      const delSelectedBtn = el("button", {
        type: "button",
        class: "btn btn-sm manage-danger-btn",
        disabled: count === 0,
        html: `${Icons.trash}<span>Hold to delete (${count})</span>`
      });
      if (count > 0) {
        attachHoldToConfirm(delSelectedBtn, {
          durationMs: 750,
          onConfirm: async () => {
            const ids = Array.from(state.selectedIds);
            try {
              const res = await API.batchDeleteSessions(ids);
              state.sessions = state.sessions.filter((s) => !state.selectedIds.has(s.id));
              state.selectedIds.clear();
              recomputeTotalBytes();
              showToast(`Deleted ${res.deleted} item${res.deleted === 1 ? "" : "s"}`);
              renderManageBar();
              renderGrid();
            } catch (err) {
              showToast(err.message || "Delete failed", true);
            }
          }
        });
      }

      const clearUnsavedBtn = el("button", {
        type: "button",
        class: "btn btn-ghost btn-sm",
        disabled: unsavedCount === 0,
        html: `${Icons.trash}<span>Clear unsaved (${unsavedCount})</span>`
      });
      if (unsavedCount > 0) {
        attachHoldToConfirm(clearUnsavedBtn, {
          durationMs: 850,
          onConfirm: async () => {
            try {
              const res = await API.cleanupSessions("unpinned");
              state.sessions = state.sessions.filter((s) => s.pinned);
              for (const id of Array.from(state.selectedIds)) {
                if (!state.sessions.some((s) => s.id === id)) state.selectedIds.delete(id);
              }
              recomputeTotalBytes();
              showToast(`Cleared ${res.deleted} unsaved item${res.deleted === 1 ? "" : "s"}`);
              renderManageBar();
              renderGrid();
            } catch (err) {
              showToast(err.message || "Cleanup failed", true);
            }
          }
        });
      }

      const doneBtn = el("button", {
        type: "button",
        class: "btn btn-primary btn-sm",
        text: "Done",
        onClick: () => toggleManageMode(false)
      });

      manageBar.appendChild(el("div", { class: "manage-bar-group" }, [
        el("span", { class: "manage-count", text: `${count} selected` }),
        selectAllBtn,
        pinSelectedBtn,
        delSelectedBtn
      ]));
      manageBar.appendChild(el("div", { class: "manage-bar-group" }, [
        clearUnsavedBtn,
        doneBtn
      ]));
    }

    function filteredSessions() {
      let list = state.sessions.slice();
      if (state.filter === "saved") {
        list = list.filter((s) => Boolean(s.pinned));
      } else if (state.filter !== "all") {
        list = list.filter((s) => s.kind === state.filter);
      }
      if (state.query) {
        list = list.filter((s) => {
          const hay = `${s.title || ""} ${s.transcriptText || ""}`.toLowerCase();
          return hay.includes(state.query);
        });
      }
      if (state.sort === "oldest") {
        list.sort((a, b) => String(a.createdAt || "").localeCompare(String(b.createdAt || "")));
      } else if (state.sort === "title") {
        list.sort((a, b) => String(a.title || "").localeCompare(String(b.title || "")));
      } else if (state.sort === "size") {
        list.sort((a, b) => (Number(b.fileSize) || 0) - (Number(a.fileSize) || 0));
      } else {
        list.sort((a, b) => String(b.createdAt || "").localeCompare(String(a.createdAt || "")));
      }
      return list;
    }

    function renderGrid() {
      gridWrap.innerHTML = "";
      const list = filteredSessions();
      const totalV = state.sessions.filter((s) => s.kind === "video").length;
      const totalP = state.sessions.filter((s) => s.kind === "photo").length;
      const totalSaved = state.sessions.filter((s) => s.pinned).length;
      countNode.innerHTML = "";
      if (state.loading) {
        countNode.textContent = "Loading…";
      } else {
        countNode.appendChild(el("span", { text: `${state.sessions.length} total` }));
        if (totalSaved > 0) countNode.appendChild(el("span", { text: `${totalSaved} saved` }));
        countNode.appendChild(el("span", { text: `${totalV} video${totalV === 1 ? "" : "s"}` }));
        countNode.appendChild(el("span", { text: `${totalP} screenshot${totalP === 1 ? "" : "s"}` }));
        countNode.appendChild(el("span", { text: formatBytes(state.totalBytes) }));
      }

      if (state.loading) {
        gridWrap.appendChild(el("div", { class: "library-empty" }, [
          el("p", { class: "helper-note", text: "Loading your captures…" })
        ]));
        return;
      }

      if (list.length === 0) {
        const isFiltered = state.sessions.length > 0;
        gridWrap.appendChild(el("div", { class: "library-empty" }, [
          el("h2", { class: "modal-title", text: isFiltered ? "No matching captures" : "Your Studio library is empty" }),
          el("p", {
            class: "helper-note",
            text: isFiltered
              ? "Try a different search or filter."
              : "Press Shift+Command+2 on your Mac to capture, then click Studio — or drop an image or video here."
          }),
          el("button", {
            type: "button",
            class: "btn btn-primary",
            html: `${Icons.upload}<span>Import image or video</span>`,
            onClick: () => fileInput.click()
          })
        ]));
        return;
      }

      const grid = el("div", { class: "library-grid" });
      list.forEach((s, idx) => {
        const card = buildCard(s);
        card.style.setProperty("--card-idx", String(Math.min(idx, 7)));
        grid.appendChild(card);
      });
      gridWrap.appendChild(grid);
    }

    function buildCard(s) {
      const isVideo = s.kind === "video";
      const isSelected = state.selectedIds.has(s.id);
      const isPinned = Boolean(s.pinned);
      const thumbImg = el("img", {
        class: "media-thumb-img",
        src: s.thumbURL || s.mediaURL,
        alt: s.title || "Capture thumbnail",
        loading: "lazy"
      });
      const thumbStage = el("a", {
        class: isVideo ? "media-thumb is-video" : "media-thumb",
        href: s.studioURL || `/studio/${s.id}`,
        "aria-label": state.manageMode ? `Select ${s.title || "capture"}` : `Open ${s.title || "capture"} in Studio`,
        onClick: (e) => {
          if (state.manageMode) {
            e.preventDefault();
            if (state.selectedIds.has(s.id)) state.selectedIds.delete(s.id);
            else state.selectedIds.add(s.id);
            renderManageBar();
            renderGrid();
          }
        }
      }, [thumbImg]);

      // Lazy video preview on hover (zero decode cost at rest)
      let hoverVideo = null;
      if (isVideo && !state.manageMode) {
        thumbStage.addEventListener("pointerenter", () => {
          if (hoverVideo) return;
          hoverVideo = el("video", {
            class: "media-hover-video",
            src: s.mediaURL,
            muted: true,
            loop: true,
            playsinline: true,
            autoplay: true
          });
          thumbStage.appendChild(hoverVideo);
          hoverVideo.play().catch(() => {});
        });
        thumbStage.addEventListener("pointerleave", () => {
          if (!hoverVideo) return;
          hoverVideo.pause();
          hoverVideo.removeAttribute("src");
          hoverVideo.remove();
          hoverVideo = null;
        });
      }

      if (state.manageMode) {
        thumbStage.appendChild(el("span", {
          class: isSelected ? "media-select-check is-checked" : "media-select-check",
          html: isSelected ? Icons.check : ""
        }));
      } else if (isPinned) {
        thumbStage.appendChild(el("span", {
          class: "media-saved-badge",
          "aria-label": "Saved",
          html: `${Icons.bookmarkFill}<span>Saved</span>`
        }));
      }

      const badgeText = isVideo && s.duration > 0
        ? formatClock(s.duration)
        : (s.width && s.height ? `${s.width} × ${s.height}` : (isVideo ? "Video" : "Photo"));
      thumbStage.appendChild(el("span", { class: "media-duration-badge", text: badgeText }));
      thumbStage.appendChild(el("span", { class: isVideo ? "media-kind-badge is-video" : "media-kind-badge", text: isVideo ? "Video" : "Screenshot" }));

      if (!state.manageMode) {
        // Quick actions on hover — Hold-to-confirm delete prevents accidental clicks
        const pinBtn = el("button", {
          type: "button",
          class: isPinned ? "btn btn-sm card-action-btn is-pinned" : "btn btn-sm card-action-btn",
          "data-tip": isPinned ? "Remove from Saved" : "Save / Keep permanently",
          "aria-label": isPinned ? "Unpin" : "Save",
          html: isPinned ? Icons.bookmarkFill : Icons.bookmark,
          onClick: async (e) => {
            e.preventDefault();
            e.stopPropagation();
            const nextPinned = !Boolean(s.pinned);
            try {
              await API.patchSession(s.id, { pinned: nextPinned, saved: nextPinned });
              s.pinned = nextPinned;
              s.saved = nextPinned;
              renderGrid();
              showToast(nextPinned ? "Saved permanently" : "Moved to temporary");
            } catch (err) {
              showToast(err.message || "Update failed", true);
            }
          }
        });

        const copyBtn = el("button", {
          type: "button",
          class: "btn btn-sm card-action-btn",
          "data-tip": "Copy to clipboard",
          "aria-label": "Copy to clipboard",
          html: Icons.copy,
          onClick: async (e) => {
            e.preventDefault();
            e.stopPropagation();
            try {
              await API.copySession(s.id);
              showToast("Copied to clipboard");
            } catch (err) {
              showToast(err.message || "Copy failed", true);
            }
          }
        });

        const delBtn = el("button", {
          type: "button",
          class: "btn btn-sm card-action-btn",
          "data-tip": "Hold to delete",
          "aria-label": "Hold to delete",
          html: Icons.trash
        });
        attachHoldToConfirm(delBtn, {
          durationMs: 850,
          onConfirm: async () => {
            try {
              await API.deleteSession(s.id);
              state.sessions = state.sessions.filter((x) => x.id !== s.id);
              recomputeTotalBytes();
              renderGrid();
              showToast("Removed from Library");
            } catch (err) {
              showToast(err.message || "Delete failed", true);
            }
          }
        });

        const dupBtn = el("button", {
          type: "button",
          class: "btn btn-sm card-action-btn",
          "data-tip": "Duplicate",
          "aria-label": "Duplicate",
          html: Icons.duplicate,
          onClick: async (e) => {
            e.preventDefault();
            e.stopPropagation();
            try {
              const copy = await API.duplicateSession(s.id);
              state.sessions.unshift(copy);
              recomputeTotalBytes();
              renderGrid();
              showToast("Duplicated in Library");
            } catch (err) {
              showToast(err.message || "Duplicate failed", true);
            }
          }
        });

        const linkBtn = el("button", {
          type: "button",
          class: "btn btn-sm card-action-btn",
          "data-tip": "Copy watch link",
          "aria-label": "Copy watch link",
          html: Icons.link,
          onClick: (e) => {
            e.preventDefault();
            e.stopPropagation();
            copyText(s.lanURL || s.localViewURL, "Watch link copied");
          }
        });

        const actionOverlay = el("div", { class: "media-card-actions" }, [pinBtn, copyBtn, linkBtn, dupBtn, delBtn]);
        thumbStage.appendChild(actionOverlay);
      }

      // Inline editable title
      const titleNode = el("a", {
        class: "media-card-title",
        href: s.studioURL || `/studio/${s.id}`,
        text: s.title || (isVideo ? "Recording" : "Screenshot")
      });
      titleNode.addEventListener("dblclick", (e) => {
        e.preventDefault();
        const inp = el("input", { class: "media-rename-input", value: s.title || "" });
        titleNode.replaceWith(inp);
        inp.focus();
        inp.select();
        const commit = async () => {
          const val = inp.value.trim();
          if (val && val !== s.title) {
            try {
              await API.patchSession(s.id, { title: val });
              s.title = val;
              titleNode.textContent = val;
              showToast("Renamed");
            } catch {
              showToast("Rename failed", true);
            }
          }
          inp.replaceWith(titleNode);
        };
        inp.addEventListener("blur", commit);
        inp.addEventListener("keydown", (ke) => {
          if (ke.key === "Enter") inp.blur();
          if (ke.key === "Escape") { inp.value = s.title || ""; inp.blur(); }
        });
      });

      const metaParts = [formatRelative(s.createdAt), formatBytes(s.fileSize)];
      if (isVideo && s.chapterCount > 0) metaParts.push(`${s.chapterCount} ch`);

      const body = el("div", { class: "media-card-body" }, [
        titleNode,
        el("div", { class: "media-card-meta" }, metaParts.filter(Boolean).map((m) => el("span", { text: m })))
      ]);

      const cardCls = [
        "media-card",
        isVideo ? "is-video" : "",
        isSelected ? "is-selected" : ""
      ].filter(Boolean).join(" ");
      return el("article", { class: cardCls }, [thumbStage, body]);
    }

    installCommandPalette(() => [
      { group: "Actions", label: "Import image or video…", icon: Icons.upload, run: () => fileInput.click() },
      { group: "Actions", label: state.manageMode ? "Exit manage mode" : "Manage library (bulk select)", icon: Icons.checkSquare, run: () => toggleManageMode() },
      { group: "Actions", label: "Clear unsaved items", icon: Icons.trash, run: async () => {
        try {
          const res = await API.cleanupSessions("unpinned");
          state.sessions = state.sessions.filter((s) => s.pinned);
          recomputeTotalBytes();
          renderManageBar();
          renderGrid();
          showToast(`Cleared ${res.deleted} unsaved item${res.deleted === 1 ? "" : "s"}`);
        } catch (err) {
          showToast(err.message || "Cleanup failed", true);
        }
      } },
      { group: "Filter", label: "Show all captures", run: () => filterBtns[0].click() },
      { group: "Filter", label: "Show saved items only", icon: Icons.bookmarkFill, run: () => filterBtns[1].click() },
      { group: "Filter", label: "Show videos only", run: () => filterBtns[2].click() },
      { group: "Filter", label: "Show screenshots only", run: () => filterBtns[3].click() },
      { group: "View", label: "Toggle light / dark theme", icon: Icons.sun, run: () => {
        const next = toggleTheme();
        themeBtn.innerHTML = next === "light" ? Icons.moon : Icons.sun;
      } },
      ...state.sessions.slice(0, 20).map((s) => ({
        group: "Captures",
        label: s.title || (s.kind === "video" ? "Recording" : "Screenshot"),
        keywords: `${s.kind} ${s.pinned ? "saved pinned" : ""} ${s.transcriptText || ""}`,
        icon: s.kind === "video" ? Icons.play : Icons.frame,
        run: () => { location.href = s.studioURL || `/studio/${s.id}`; }
      }))
    ]);

    // Fetch sessions
    try {
      const res = await API.listSessions();
      state.sessions = Array.isArray(res.sessions) ? res.sessions : [];
      state.totalBytes = typeof res.totalBytes === "number" ? res.totalBytes : 0;
      if (!state.totalBytes) recomputeTotalBytes();
      if (typeof res.retentionDays === "number") state.retentionDays = res.retentionDays;
    } catch (err) {
      showToast(err.message || "Could not load Library", true);
    } finally {
      state.loading = false;
      renderGrid();
    }
  }

  mountLibrary();
})();
