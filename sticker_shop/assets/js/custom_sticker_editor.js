import {
  DraftStore,
  DROP_DIRECTIONS,
  defaultEditorState,
  clamp,
} from "./editor/draft_store";
import {
  loadRemoveBackground,
  isHeicFile,
  isSupportedImageFile,
  fileToScaledDataUrl,
  scaleDataUrlForAi,
  cleanCutoutAlpha,
  measureDataUrl,
  blobToDataUrl,
  dataUrlToBlob,
  exportSvgToPngBlob,
} from "./editor/image_pipeline";
import {
  computeDropOffsets,
  buildSvgDom,
  updateSubjectFilter,
  renderSvg,
  appendCurvedText,
} from "./editor/svg_renderer";
import { applyInputsFromState, syncUi, showError } from "./editor/ui_sync";
export { MyCreationsSync } from "./editor/creations_sync";

export const CustomStickerEditor = {
  mounted() {
    this.state = defaultEditorState();
    this.draftSaveTimer = null;
    this.submitTimeoutTimer = null;

    this.pointers = new Map();
    this.prevPinchDist = null;

    this.stage = this.el.querySelector("#custom-svg-stage");
    this.photoInput = this.el.querySelector("#custom-photo-input");
    this.topInput = this.el.querySelector("#custom-top-text");
    this.bottomInput = this.el.querySelector("#custom-bottom-text");
    this.fontSizeInput = this.el.querySelector("#custom-font-size");
    this.fontSizeLabel = this.el.querySelector("#custom-font-size-label");
    this.letterSpacingInput = this.el.querySelector("#custom-letter-spacing");
    this.letterSpacingLabel = this.el.querySelector("#custom-letter-spacing-label");
    this.boldnessInput = this.el.querySelector("#custom-text-boldness");
    this.boldnessLabel = this.el.querySelector("#custom-text-boldness-label");
    this.outlineOptions = this.el.querySelector("#custom-text-outline-options");
    this.outlineRainbowBtn = this.el.querySelector("#custom-text-outline-rainbow");
    this.outlineColorPicker = this.el.querySelector("#custom-text-outline-color");
    this.outlineWidthInput = this.el.querySelector("#custom-text-outline-width");
    this.outlineWidthLabel = this.el.querySelector("#custom-text-outline-width-label");
    this.connectionBanner = document.getElementById("custom-connection-banner");
    this.stageLoader = this.el.querySelector("#custom-stage-loader");
    this.stageLoaderText = this.el.querySelector("#custom-stage-loader-text");
    this.zoomRange = this.el.querySelector("#custom-zoom-range");
    this.zoomLabel = this.el.querySelector("#custom-zoom-label");
    this.removeBgBtn = this.el.querySelector("#custom-remove-bg-btn");
    this.restoreBgBtn = this.el.querySelector("#custom-restore-bg-btn");
    this.bwToggleBtn = this.el.querySelector("#custom-bw-toggle");
    this.cutoutControls = this.el.querySelector("#custom-cutout-controls");
    this.dropShadowSection = this.el.querySelector("#custom-drop-shadow-section");
    this.cutoutCleanupInput = this.el.querySelector("#custom-cutout-cleanup");
    this.cutoutCleanupLabel = this.el.querySelector("#custom-cutout-cleanup-label");
    this.dropShadowToggleBtn = this.el.querySelector("#custom-drop-shadow-toggle");
    this.dropShadowOptions = this.el.querySelector("#custom-drop-shadow-options");
    this.dropShadowColorPicker = this.el.querySelector("#custom-drop-shadow-color");
    this.dropDistanceInput = this.el.querySelector("#custom-drop-distance");
    this.dropDistanceLabel = this.el.querySelector("#custom-drop-distance-label");
    this.bgProgressWrap = this.el.querySelector("#custom-bg-progress");
    this.bgProgressBar = this.el.querySelector("#custom-bg-progress-bar");
    this.bgProgressText = this.el.querySelector("#custom-bg-progress-text");
    this.bgColorSection = this.el.querySelector("#custom-bg-color-section");
    this.bgColorPicker = this.el.querySelector("#custom-inner-bg-picker");
    this.customSizePanel = this.el.querySelector("#custom-editor-size-panel");
    this.customSizeRange = this.el.querySelector("#custom-editor-size-mm");
    this.customSizeLabel = this.el.querySelector("#custom-editor-size-label");
    this.customSizePrice = this.el.querySelector("#custom-editor-size-price");
    this.qtyValueEl = this.el.querySelector("#custom-qty-value");
    this.addToCartBtn = this.el.querySelector("#custom-add-to-cart-btn");
    this.downloadPngBtn = this.el.querySelector("#custom-download-png-btn");
    this.errorBox = this.el.querySelector("#custom-editor-error");

    this.applyInputsFromState();
    this.buildSvgDom();
    this.syncUi();
    this.renderSvg();
    this.bindEvents();
    this.restoreDraft();
  },

  disconnected() {
    this.state.socketDisconnected = true;
    if (this.state.submitting) {
      this.state.submitting = false;
      if (this.submitTimeoutTimer) {
        clearTimeout(this.submitTimeoutTimer);
        this.submitTimeoutTimer = null;
      }
      this.showError("Connexion perdue pendant l'envoi — ton brouillon est sauvegardé, réessaie dès que ça revient.");
    }
    this.syncUi();
  },

  reconnected() {
    this.state.socketDisconnected = false;
    this.syncUi();
  },

  updated() {
    this.syncUi();
  },

  destroyed() {
    if (this.draftSaveTimer) clearTimeout(this.draftSaveTimer);
    if (this.submitTimeoutTimer) clearTimeout(this.submitTimeoutTimer);
    if (this.cleanupCallbacks) {
      this.cleanupCallbacks.forEach((fn) => fn());
    }
  },

  applyInputsFromState() {
    return applyInputsFromState.call(this);
  },

  scheduleSaveDraft() {
    if (this.draftSaveTimer) clearTimeout(this.draftSaveTimer);
    this.draftSaveTimer = setTimeout(() => {
      const s = this.state;
      DraftStore.save({
        topText: s.topText,
        bottomText: s.bottomText,
        textStyle: s.textStyle,
        textOutlineColor: s.textOutlineColor,
        textOutlineWidth: s.textOutlineWidth,
        bgRemoved: s.bgRemoved,
        innerBgColor: s.innerBgColor,
        bwFilter: s.bwFilter,
        dropShadowEnabled: s.dropShadowEnabled,
        dropShadowColor: s.dropShadowColor,
        dropDir: s.dropDir,
        dropDistance: s.dropDistance,
        cutoutCleanup: s.cutoutCleanup,
        fontSize: s.fontSize,
        letterSpacing: s.letterSpacing,
        textBoldness: s.textBoldness,
        zoom: s.zoom,
        offsetX: s.offsetX,
        offsetY: s.offsetY,
        fitMode: s.fitMode,
        originalDataUrl: s.originalDataUrl,
        rawCutoutDataUrl: s.rawCutoutDataUrl,
        cutoutDataUrl: s.cutoutDataUrl,
        format: s.format,
        customSizeMm: s.customSizeMm,
        quantity: s.quantity,
      });
    }, 400);
  },

  async restoreDraft() {
    const draft = await DraftStore.load();
    if (!draft || typeof draft !== "object") return;
    // Do not overwrite if user already picked a new photo before async IDB finished
    if (this.state.originalDataUrl) return;

    Object.assign(this.state, {
      topText: typeof draft.topText === "string" ? draft.topText : this.state.topText,
      bottomText: typeof draft.bottomText === "string" ? draft.bottomText : this.state.bottomText,
      textStyle: ["white", "rainbow", "outline", "outline_rainbow"].includes(draft.textStyle)
        ? draft.textStyle
        : "white",
      textOutlineColor:
        typeof draft.textOutlineColor === "string" ? draft.textOutlineColor : "#ef4444",
      textOutlineWidth: clamp(parseInt(draft.textOutlineWidth, 10) || 8, 2, 20),
      bgRemoved: Boolean(draft.bgRemoved && draft.cutoutDataUrl),
      innerBgColor: typeof draft.innerBgColor === "string" ? draft.innerBgColor : "#ffffff",
      bwFilter: Boolean(draft.bwFilter),
      dropShadowEnabled: Boolean(draft.dropShadowEnabled),
      dropShadowColor: typeof draft.dropShadowColor === "string" ? draft.dropShadowColor : "#ff0000",
      dropDir: DROP_DIRECTIONS[draft.dropDir] ? draft.dropDir : "ne",
      dropDistance: clamp(parseInt(draft.dropDistance, 10) || 22, 6, 36),
      cutoutCleanup: clamp(parseInt(draft.cutoutCleanup, 10) || 130, 40, 220),
      fontSize: clamp(parseInt(draft.fontSize, 10) || 76, 40, 92),
      letterSpacing: clamp(
        Number.isNaN(parseInt(draft.letterSpacing, 10)) ? 330 : parseInt(draft.letterSpacing, 10),
        0,
        500
      ),
      textBoldness: clamp(
        Number.isNaN(parseInt(draft.textBoldness, 10)) ? 1 : parseInt(draft.textBoldness, 10),
        0,
        8
      ),
      zoom: clamp(parseFloat(draft.zoom) || 1.0, 0.4, 4.0),
      offsetX: clamp(parseFloat(draft.offsetX) || 0, -1200, 1200),
      offsetY: clamp(parseFloat(draft.offsetY) || 0, -1200, 1200),
      fitMode: ["cover", "contain"].includes(draft.fitMode)
        ? draft.fitMode
        : draft.bgRemoved
          ? "contain"
          : "cover",
      originalDataUrl: typeof draft.originalDataUrl === "string" ? draft.originalDataUrl : null,
      rawCutoutDataUrl: typeof draft.rawCutoutDataUrl === "string" ? draft.rawCutoutDataUrl : null,
      cutoutDataUrl: typeof draft.cutoutDataUrl === "string" ? draft.cutoutDataUrl : null,
      format: typeof draft.format === "string" ? draft.format : "standard_6x6",
      customSizeMm: clamp(parseInt(draft.customSizeMm, 10) || 80, 20, 190),
      quantity: clamp(parseInt(draft.quantity, 10) || 1, 1, 99),
    });

    if (this.state.originalDataUrl) {
      try {
        const dims = await measureDataUrl(this.state.originalDataUrl);
        this.state.originalWidth = dims.width;
        this.state.originalHeight = dims.height;
      } catch (_e) {
        // Fallback to default 1:1 dimensions
      }
    }
    if (this.state.cutoutDataUrl) {
      try {
        const dims = await measureDataUrl(this.state.cutoutDataUrl);
        this.state.cutoutWidth = dims.width;
        this.state.cutoutHeight = dims.height;
      } catch (_e) {
        // Fallback to default 1:1 dimensions
      }
    }

    this.applyInputsFromState();
    this.syncUi();
    this.renderSvg();
  },

  computeDropOffsets() {
    return computeDropOffsets.call(this);
  },

  buildSvgDom() {
    return buildSvgDom.call(this);
  },

  updateSubjectFilter() {
    return updateSubjectFilter.call(this);
  },

  renderSvg() {
    return renderSvg.call(this);
  },

  appendCurvedText(...args) {
    return appendCurvedText.apply(this, args);
  },

  syncUi() {
    return syncUi.call(this);
  },

  showError(msg) {
    return showError.call(this, msg);
  },

  async handleFileSelected(file) {
    if (!isSupportedImageFile(file)) {
      this.showError("Choisis une image valide (PNG, JPG, WebP ou HEIC).");
      return;
    }

    this.showError(null);
    this.state.busyUpload = true;
    this.syncUi();

    if (isHeicFile(file) && this.bgProgressWrap && this.bgProgressBar && this.bgProgressText) {
      this.bgProgressWrap.classList.remove("hidden");
      this.bgProgressBar.style.width = "45%";
      this.bgProgressText.textContent = "Conversion de la photo iPhone (HEIC)...";
      if (this.stageLoaderText) {
        this.stageLoaderText.textContent = "Conversion HEIC...";
      }
    }

    try {
      const dataUrl = await fileToScaledDataUrl(file, 1200);
      const dims = await measureDataUrl(dataUrl);
      this.state.originalDataUrl = dataUrl;
      this.state.originalWidth = dims.width;
      this.state.originalHeight = dims.height;
      this.state.rawCutoutDataUrl = null;
      this.state.cutoutDataUrl = null;
      this.state.cutoutWidth = null;
      this.state.cutoutHeight = null;
      this.state.bgRemoved = false;
      this.state.dropShadowEnabled = false;
      this.state.fitMode = "cover";
      this.state.zoom = 1.0;
      this.state.offsetX = 0;
      this.state.offsetY = 0;
      this.scheduleSaveDraft();
    } catch (err) {
      this.showError(err.message || "Impossible de charger cette image.");
    } finally {
      this.state.busyUpload = false;
      if (!this.state.busyBgRemoval && this.bgProgressWrap) {
        this.bgProgressWrap.classList.add("hidden");
      }
      this.syncUi();
      this.renderSvg();
    }
  },

  async reapplyCutoutCleanup() {
    if (!this.state.rawCutoutDataUrl) return;
    try {
      this.state.cutoutDataUrl = await cleanCutoutAlpha(
        this.state.rawCutoutDataUrl,
        this.state.cutoutCleanup
      );
      const cutoutDims = await measureDataUrl(this.state.cutoutDataUrl);
      this.state.cutoutWidth = cutoutDims.width;
      this.state.cutoutHeight = cutoutDims.height;
      this.renderSvg();
      this.scheduleSaveDraft();
    } catch (_err) {
      // Keep previous cutout on cleanup failure
    }
  },

  async runBackgroundRemoval() {
    if (!this.state.originalDataUrl || this.state.busyBgRemoval) return;

    this.showError(null);

    if (this.state.cutoutDataUrl) {
      this.state.bgRemoved = true;
      this.syncUi();
      this.renderSvg();
      return;
    }

    this.state.busyBgRemoval = true;
    this.syncUi();
    if (this.bgProgressWrap) this.bgProgressWrap.classList.remove("hidden");
    if (this.bgProgressBar) this.bgProgressBar.style.width = "10%";
    if (this.bgProgressText) this.bgProgressText.textContent = "Chargement du détourage IA HD...";
    if (this.stageLoaderText) this.stageLoaderText.textContent = "Détourage IA...";

    try {
      const removeBackground = await loadRemoveBackground();
      const aiDataUrl = await scaleDataUrlForAi(this.state.originalDataUrl, 1024);
      const inputBlob = dataUrlToBlob(aiDataUrl);

      const runRemoval = (attempt = 0) =>
        removeBackground(inputBlob, {
          model: "isnet_quint8",
          fetchArgs: { cache: attempt === 0 ? "force-cache" : "no-store" },
          output: { format: "image/png" },
          progress: (key, current, total) => {
            if (total > 0 && this.bgProgressBar && this.bgProgressText) {
              const pct = clamp(Math.round((current / total) * 100), 5, 96);
              this.bgProgressBar.style.width = `${pct}%`;
              const phase =
                key && key.includes("fetch")
                  ? "Téléchargement modèle IA"
                  : "Détourage du sujet";
              this.bgProgressText.textContent = `${phase} (${pct}%)...`;
              if (this.stageLoaderText) {
                this.stageLoaderText.textContent = `${phase} (${pct}%)`;
              }
            }
          },
        });

      let outBlob;
      try {
        outBlob = await runRemoval(0);
      } catch (firstErr) {
        if (navigator.onLine) {
          if (this.bgProgressText) {
            this.bgProgressText.textContent = "Nouvelle tentative réseau...";
          }
          await new Promise((r) => setTimeout(r, 1500));
          outBlob = await runRemoval(1);
        } else {
          throw firstErr;
        }
      }

      const rawDataUrl = await blobToDataUrl(outBlob);
      this.state.rawCutoutDataUrl = rawDataUrl;
      this.state.cutoutDataUrl = await cleanCutoutAlpha(rawDataUrl, this.state.cutoutCleanup);
      const cutoutDims = await measureDataUrl(this.state.cutoutDataUrl);
      this.state.cutoutWidth = cutoutDims.width;
      this.state.cutoutHeight = cutoutDims.height;
      this.state.bgRemoved = true;
      this.state.fitMode = "contain";
      this.state.zoom = 1.0;
      this.state.offsetX = 0;
      this.state.offsetY = 0;
      this.scheduleSaveDraft();
    } catch (err) {
      console.error("[CustomStickerEditor] Background removal failed:", err);
      this.showError(
        navigator.onLine
          ? "Le détourage automatique a échoué sur cette image. Réessaie ou utilise l'image complète."
          : "Connexion absente pour télécharger le modèle IA. Utilise l'image complète ou réessaie avec du réseau."
      );
    } finally {
      this.state.busyBgRemoval = false;
      if (this.bgProgressWrap) this.bgProgressWrap.classList.add("hidden");
      this.syncUi();
      this.renderSvg();
    }
  },

  submitCustomSticker() {
    const s = this.state;
    const activeDataUrl = s.bgRemoved && s.cutoutDataUrl ? s.cutoutDataUrl : s.originalDataUrl;

    if (!activeDataUrl) {
      this.showError("Ajoute d'abord une photo avant de créer ton sticker !");
      return;
    }
    if (s.submitting || s.busyBgRemoval || s.busyUpload) return;

    if (
      !navigator.onLine ||
      s.socketDisconnected ||
      (window.liveSocket && typeof window.liveSocket.isConnected === "function" && !window.liveSocket.isConnected())
    ) {
      this.showError(
        "Connexion interrompue : attends le retour du réseau puis réessaie (ton brouillon est sauvegardé)."
      );
      return;
    }

    this.showError(null);
    s.submitting = true;
    this.syncUi();

    if (this.submitTimeoutTimer) clearTimeout(this.submitTimeoutTimer);
    this.submitTimeoutTimer = setTimeout(() => {
      if (this.state.submitting) {
        this.state.submitting = false;
        this.showError(
          "Connexion trop lente ou coupée — ton brouillon est sauvegardé, clique pour réessayer."
        );
        this.syncUi();
      }
    }, 30000);

    const { dx, dy } = this.computeDropOffsets();

    this.pushEvent(
      "create_custom_sticker",
      {
        top_text: s.topText,
        bottom_text: s.bottomText,
        text_style: s.textStyle,
        text_outline_color: s.textOutlineColor,
        text_outline_width: s.textOutlineWidth,
        inner_bg_color: s.innerBgColor,
        font_size: s.fontSize,
        letter_spacing: s.letterSpacing,
        text_boldness: s.textBoldness,
        zoom: Number(s.zoom.toFixed(3)),
        offset_x: Number(s.offsetX.toFixed(2)),
        offset_y: Number(s.offsetY.toFixed(2)),
        fit_mode: s.fitMode,
        bg_removed: s.bgRemoved,
        bw_filter: s.bwFilter,
        drop_shadow_enabled: s.dropShadowEnabled,
        drop_shadow_color: s.dropShadowColor,
        drop_shadow_x: dx,
        drop_shadow_y: dy,
        image_data_url: activeDataUrl,
        format: s.format === "custom" ? `custom_${s.customSizeMm}mm` : s.format,
        quantity: s.quantity,
      },
      (reply) => {
        if (this.submitTimeoutTimer) {
          clearTimeout(this.submitTimeoutTimer);
          this.submitTimeoutTimer = null;
        }
        s.submitting = false;
        if (reply && reply.ok) {
          s.quantity = 1;
        } else if (reply && reply.error) {
          this.showError(reply.error);
        }
        this.syncUi();
      }
    );
  },

  buildDownloadFilename() {
    const raw = [this.state.topText, this.state.bottomText]
      .map((t) => (t || "").trim())
      .filter(Boolean)
      .join(" ");

    const slug = raw
      .normalize("NFD")
      .replace(/[\u0300-\u036f]/g, "")
      .toLowerCase()
      .replace(/[^a-z0-9]+/g, "-")
      .replace(/^-+|-+$/g, "")
      .slice(0, 60)
      .replace(/-+$/g, "");

    return slug ? `${slug}.png` : "sticker-perso.png";
  },

  async downloadPng() {
    const s = this.state;
    if (!s.originalDataUrl || s.busyBgRemoval || s.busyUpload || s.busyDownload) return;
    const svgEl = this.svg || (this.stage && this.stage.querySelector("svg"));
    if (!svgEl) return;

    this.showError(null);
    s.busyDownload = true;
    this.syncUi();

    try {
      const pngBlob = await exportSvgToPngBlob(svgEl, 2000);
      const url = URL.createObjectURL(pngBlob);
      const link = document.createElement("a");
      link.href = url;
      link.download = this.buildDownloadFilename();
      document.body.appendChild(link);
      link.click();
      link.remove();
      setTimeout(() => URL.revokeObjectURL(url), 1000);
    } catch (_err) {
      this.showError("Impossible d'exporter le PNG. Réessaie.");
    } finally {
      s.busyDownload = false;
      this.syncUi();
    }
  },

  bindEvents() {
    this.cleanupCallbacks = [];
    const on = (el, evt, fn, opts) => {
      if (!el) return;
      el.addEventListener(evt, fn, opts);
      this.cleanupCallbacks.push(() => el.removeEventListener(evt, fn, opts));
    };

    on(this.photoInput, "change", (e) => {
      const file = e.target.files && e.target.files[0];
      if (file) this.handleFileSelected(file);
    });

    on(this.stage, "click", () => {
      if (!this.state.originalDataUrl && this.photoInput) {
        this.photoInput.click();
      }
    });

    on(this.stage, "dragover", (e) => {
      e.preventDefault();
      this.stage.classList.add("ring-2", "ring-emerald-500", "border-emerald-400");
    });
    on(this.stage, "dragleave", () => {
      this.stage.classList.remove("ring-2", "ring-emerald-500", "border-emerald-400");
    });
    on(this.stage, "drop", (e) => {
      e.preventDefault();
      this.stage.classList.remove("ring-2", "ring-emerald-500", "border-emerald-400");
      const file = e.dataTransfer && e.dataTransfer.files && e.dataTransfer.files[0];
      if (file) this.handleFileSelected(file);
    });

    on(window, "online", () => {
      this.state.offline = false;
      this.syncUi();
    });
    on(window, "offline", () => {
      this.state.offline = true;
      this.syncUi();
    });

    on(this.el.querySelector("#custom-reset-draft-btn"), "click", () => {
      const offline = this.state.offline;
      const socketDisconnected = this.state.socketDisconnected;
      this.state = { ...defaultEditorState(), offline, socketDisconnected };
      if (this.photoInput) this.photoInput.value = "";
      this.showError(null);
      this.applyInputsFromState();
      this.syncUi();
      this.renderSvg();
      DraftStore.clear();
    });

    on(this.topInput, "input", (e) => {
      this.state.topText = e.target.value;
      this.renderSvg();
      this.scheduleSaveDraft();
    });

    on(this.bottomInput, "input", (e) => {
      this.state.bottomText = e.target.value;
      this.renderSvg();
      this.scheduleSaveDraft();
    });

    on(this.fontSizeInput, "input", (e) => {
      this.state.fontSize = clamp(parseInt(e.target.value, 10) || 76, 40, 92);
      this.syncUi();
      this.renderSvg();
      this.scheduleSaveDraft();
    });

    on(this.letterSpacingInput, "input", (e) => {
      const parsed = parseInt(e.target.value, 10);
      this.state.letterSpacing = clamp(Number.isNaN(parsed) ? 330 : parsed, 0, 500);
      this.syncUi();
      this.renderSvg();
      this.scheduleSaveDraft();
    });

    on(this.boldnessInput, "input", (e) => {
      const parsed = parseInt(e.target.value, 10);
      this.state.textBoldness = clamp(Number.isNaN(parsed) ? 1 : parsed, 0, 8);
      this.syncUi();
      this.renderSvg();
      this.scheduleSaveDraft();
    });

    on(this.outlineRainbowBtn, "click", () => {
      this.state.textStyle = "outline_rainbow";
      this.syncUi();
      this.renderSvg();
      this.scheduleSaveDraft();
    });

    this.el.querySelectorAll("button[data-outline-swatch]").forEach((btn) => {
      on(btn, "click", () => {
        this.state.textStyle = "outline";
        this.state.textOutlineColor = btn.dataset.outlineSwatch;
        this.syncUi();
        this.renderSvg();
        this.scheduleSaveDraft();
      });
    });

    const onOutlineColor = (e) => {
      this.state.textStyle = "outline";
      this.state.textOutlineColor = e.target.value;
      this.syncUi();
      this.renderSvg();
      this.scheduleSaveDraft();
    };
    on(this.outlineColorPicker, "input", onOutlineColor);
    on(this.outlineColorPicker, "change", onOutlineColor);

    on(this.outlineWidthInput, "input", (e) => {
      this.state.textOutlineWidth = clamp(parseInt(e.target.value, 10) || 8, 2, 20);
      this.syncUi();
      this.renderSvg();
      this.scheduleSaveDraft();
    });

    on(this.bwToggleBtn, "click", () => {
      this.state.bwFilter = !this.state.bwFilter;
      this.syncUi();
      this.renderSvg();
      this.scheduleSaveDraft();
    });

    on(this.cutoutCleanupInput, "input", (e) => {
      this.state.cutoutCleanup = clamp(parseInt(e.target.value, 10) || 130, 40, 220);
      this.syncUi();
      this.reapplyCutoutCleanup();
    });

    on(this.dropShadowToggleBtn, "click", () => {
      this.state.dropShadowEnabled = !this.state.dropShadowEnabled;
      this.syncUi();
      this.renderSvg();
      this.scheduleSaveDraft();
    });

    const onDropShadowColor = (e) => {
      this.state.dropShadowColor = e.target.value;
      this.syncUi();
      this.renderSvg();
      this.scheduleSaveDraft();
    };
    on(this.dropShadowColorPicker, "input", onDropShadowColor);
    on(this.dropShadowColorPicker, "change", onDropShadowColor);

    this.el.querySelectorAll("button[data-drop-swatch]").forEach((btn) => {
      on(btn, "click", () => {
        this.state.dropShadowColor = btn.dataset.dropSwatch;
        this.syncUi();
        this.renderSvg();
        this.scheduleSaveDraft();
      });
    });

    this.el.querySelectorAll("button[data-drop-dir]").forEach((btn) => {
      on(btn, "click", () => {
        this.state.dropDir = btn.dataset.dropDir;
        this.syncUi();
        this.renderSvg();
        this.scheduleSaveDraft();
      });
    });

    on(this.dropDistanceInput, "input", (e) => {
      this.state.dropDistance = clamp(parseInt(e.target.value, 10) || 22, 6, 36);
      this.syncUi();
      this.renderSvg();
      this.scheduleSaveDraft();
    });

    on(this.zoomRange, "input", (e) => {
      this.state.zoom = clamp(parseFloat(e.target.value) || 1.0, 0.4, 4.0);
      this.syncUi();
      this.renderSvg();
      this.scheduleSaveDraft();
    });

    on(this.el.querySelector("#custom-zoom-dec"), "click", () => {
      this.state.zoom = clamp(this.state.zoom - 0.15, 0.4, 4.0);
      this.syncUi();
      this.renderSvg();
      this.scheduleSaveDraft();
    });

    on(this.el.querySelector("#custom-zoom-inc"), "click", () => {
      this.state.zoom = clamp(this.state.zoom + 0.15, 0.4, 4.0);
      this.syncUi();
      this.renderSvg();
      this.scheduleSaveDraft();
    });

    on(this.el.querySelector("#custom-reset-pos-btn"), "click", () => {
      this.state.zoom = 1.0;
      this.state.offsetX = 0;
      this.state.offsetY = 0;
      this.syncUi();
      this.renderSvg();
      this.scheduleSaveDraft();
    });

    this.el.querySelectorAll("button[data-fit-mode]").forEach((btn) => {
      on(btn, "click", () => {
        const mode = btn.dataset.fitMode;
        if (mode !== "cover" && mode !== "contain") return;
        this.state.fitMode = mode;
        this.state.zoom = 1.0;
        this.state.offsetX = 0;
        this.state.offsetY = 0;
        this.syncUi();
        this.renderSvg();
        this.scheduleSaveDraft();
      });
    });

    on(this.removeBgBtn, "click", () => this.runBackgroundRemoval());

    on(this.restoreBgBtn, "click", () => {
      this.state.bgRemoved = false;
      this.state.fitMode = "cover";
      this.state.zoom = 1.0;
      this.state.offsetX = 0;
      this.state.offsetY = 0;
      this.syncUi();
      this.renderSvg();
      this.scheduleSaveDraft();
    });

    const onInnerBgColor = (e) => {
      this.state.innerBgColor = e.target.value;
      this.syncUi();
      this.renderSvg();
      this.scheduleSaveDraft();
    };
    on(this.bgColorPicker, "input", onInnerBgColor);
    on(this.bgColorPicker, "change", onInnerBgColor);

    this.el.querySelectorAll("button[data-bg-swatch]").forEach((btn) => {
      on(btn, "click", () => {
        this.state.innerBgColor = btn.dataset.bgSwatch;
        this.syncUi();
        this.renderSvg();
        this.scheduleSaveDraft();
      });
    });

    this.el.querySelectorAll("button[data-text-style]").forEach((btn) => {
      on(btn, "click", () => {
        const nextStyle = btn.dataset.textStyle;
        if (nextStyle === "outline") {
          this.state.textStyle =
            this.state.textStyle === "outline_rainbow" ? "outline_rainbow" : "outline";
        } else {
          this.state.textStyle = nextStyle;
        }
        this.syncUi();
        this.renderSvg();
        this.scheduleSaveDraft();
      });
    });

    this.el.querySelectorAll("button[data-custom-format]").forEach((btn) => {
      on(btn, "click", () => {
        this.state.format = btn.dataset.customFormat;
        this.syncUi();
        this.scheduleSaveDraft();
      });
    });

    on(this.customSizeRange, "input", (e) => {
      this.state.customSizeMm = clamp(parseInt(e.target.value, 10) || 80, 20, 190);
      this.state.format = "custom";
      this.syncUi();
      this.scheduleSaveDraft();
    });

    on(this.el.querySelector("#custom-qty-dec"), "click", () => {
      this.state.quantity = clamp(this.state.quantity - 1, 1, 99);
      this.syncUi();
      this.scheduleSaveDraft();
    });

    on(this.el.querySelector("#custom-qty-inc"), "click", () => {
      this.state.quantity = clamp(this.state.quantity + 1, 1, 99);
      this.syncUi();
      this.scheduleSaveDraft();
    });

    on(this.addToCartBtn, "click", () => this.submitCustomSticker());
    on(this.downloadPngBtn, "click", () => this.downloadPng());

    // Pointer pan & 2-finger pinch zoom inside SVG stage
    on(this.stage, "pointerdown", (e) => {
      if (!this.state.originalDataUrl) return;
      this.stage.setPointerCapture(e.pointerId);
      this.pointers.set(e.pointerId, { x: e.clientX, y: e.clientY });
      if (this.pointers.size === 2) {
        const [a, b] = Array.from(this.pointers.values());
        this.prevPinchDist = Math.hypot(a.x - b.x, a.y - b.y);
      }
    });

    on(this.stage, "pointermove", (e) => {
      if (!this.pointers.has(e.pointerId)) return;
      const prev = this.pointers.get(e.pointerId);
      this.pointers.set(e.pointerId, { x: e.clientX, y: e.clientY });

      if (this.pointers.size === 1) {
        const rect = this.stage.getBoundingClientRect();
        const svgScale = rect.width > 0 ? 1000 / rect.width : 2.5;
        this.state.offsetX = clamp(
          this.state.offsetX + (e.clientX - prev.x) * svgScale,
          -1200,
          1200
        );
        this.state.offsetY = clamp(
          this.state.offsetY + (e.clientY - prev.y) * svgScale,
          -1200,
          1200
        );
        this.renderSvg();
      } else if (this.pointers.size === 2) {
        const [a, b] = Array.from(this.pointers.values());
        const dist = Math.hypot(a.x - b.x, a.y - b.y);
        if (this.prevPinchDist && this.prevPinchDist > 0) {
          this.state.zoom = clamp(this.state.zoom * (dist / this.prevPinchDist), 0.4, 4.0);
          this.syncUi();
          this.renderSvg();
        }
        this.prevPinchDist = dist;
      }
    });

    const releasePointer = (e) => {
      const hadPointer = this.pointers.delete(e.pointerId);
      if (this.pointers.size < 2) {
        this.prevPinchDist = null;
      }
      if (hadPointer && this.state.originalDataUrl) {
        this.scheduleSaveDraft();
      }
    };
    on(this.stage, "pointerup", releasePointer);
    on(this.stage, "pointercancel", releasePointer);

    on(
      this.stage,
      "wheel",
      (e) => {
        if (!this.state.originalDataUrl) return;
        e.preventDefault();
        const factor = e.deltaY < 0 ? 1.07 : 0.93;
        this.state.zoom = clamp(this.state.zoom * factor, 0.4, 4.0);
        this.syncUi();
        this.renderSvg();
        this.scheduleSaveDraft();
      },
      { passive: false }
    );
  },
};
