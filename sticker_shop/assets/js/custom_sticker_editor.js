import { removeBackground } from "@imgly/background-removal";
import heic2any from "heic2any";

const convertHeic = heic2any?.default || heic2any;

const SVG_NS = "http://www.w3.org/2000/svg";
const XLINK_NS = "http://www.w3.org/1999/xlink";
const FONT_FAMILY =
  "'StickerFuturaBlack', 'Jost* Black', 'Jost* Bold', 'Jost*', Futura, 'DejaVu Sans', sans-serif";
const BOLDNESS_LABELS = [
  "Fin",
  "Normal",
  "Gras",
  "Gras +",
  "Très gras",
  "Épais",
  "Très épais",
  "Massif",
  "Ultra",
];
const RAINBOW_PALETTE = [
  "#fc3030",
  "#fc741c",
  "#fcdc58",
  "#00bc60",
  "#38b4fc",
  "#0048ac",
  "#fc64c4",
  "#8c50fc",
];

function charAdvanceEm(ch) {
  if (ch === " ") return 0.45;
  if ("IÎÏÍil1.,'’!:;|".includes(ch)) return 0.38;
  if ("JLFTEPS-/".includes(ch)) return 0.64;
  if ("MWŒÆ@%".includes(ch)) return 0.94;
  if (ch === ch.toLowerCase() && ch !== ch.toUpperCase()) return 0.62;
  return 0.76;
}

function customPriceCents(mm) {
  const clamped = Math.max(20, Math.min(190, Math.round(mm)));
  const areaCm2 = (clamped * clamped) / 100.0;
  const raw = areaCm2 * 0.5;
  const rounded = Math.round(raw / 5.0) * 5;
  const floor = clamped <= 40 ? 15 : 20;
  return Math.max(floor, Math.min(250, rounded));
}

function formatCmDim(mm) {
  const rounded = Math.round(mm);
  if (rounded % 10 === 0) return String(Math.floor(rounded / 10));
  return `${Math.floor(rounded / 10)},${rounded % 10}`;
}

const DROP_DIRECTIONS = {
  ne: [1, -1],
  se: [1, 1],
  sw: [-1, 1],
  nw: [-1, -1],
};

const TOKEN_STORAGE_KEY = "sticker_shop:my_custom_tokens";

const DraftStore = {
  dbName: "sticker_shop_drafts",
  storeName: "draft",
  key: "current",

  open() {
    return new Promise((resolve, reject) => {
      if (typeof indexedDB === "undefined") {
        reject(new Error("IndexedDB unavailable"));
        return;
      }
      const req = indexedDB.open(this.dbName, 1);
      req.onupgradeneeded = () => {
        const db = req.result;
        if (!db.objectStoreNames.contains(this.storeName)) {
          db.createObjectStore(this.storeName);
        }
      };
      req.onsuccess = () => resolve(req.result);
      req.onerror = () => reject(req.error);
    });
  },

  async load() {
    try {
      const db = await this.open();
      return await new Promise((resolve) => {
        const tx = db.transaction(this.storeName, "readonly");
        const req = tx.objectStore(this.storeName).get(this.key);
        req.onsuccess = () => resolve(req.result || null);
        req.onerror = () => resolve(null);
      });
    } catch (_e) {
      return null;
    }
  },

  async save(payload) {
    try {
      const db = await this.open();
      await new Promise((resolve) => {
        const tx = db.transaction(this.storeName, "readwrite");
        tx.objectStore(this.storeName).put(payload, this.key);
        tx.oncomplete = () => resolve();
        tx.onerror = () => resolve();
      });
    } catch (_e) {
      // Ignore private browsing / quota errors cleanly
    }
  },

  async clear() {
    try {
      const db = await this.open();
      await new Promise((resolve) => {
        const tx = db.transaction(this.storeName, "readwrite");
        tx.objectStore(this.storeName).delete(this.key);
        tx.oncomplete = () => resolve();
        tx.onerror = () => resolve();
      });
    } catch (_e) {
      // Ignore
    }
  },
};

function defaultEditorState() {
  return {
    topText: "VOTRE STICKER",
    bottomText: "ANTIFASCISTE",
    textStyle: "white",
    textOutlineColor: "#ef4444",
    textOutlineWidth: 8,
    bgRemoved: false,
    innerBgColor: "#ffffff",
    bwFilter: false,
    dropShadowEnabled: false,
    dropShadowColor: "#ff0000",
    dropDir: "ne",
    dropDistance: 22,
    cutoutCleanup: 130,
    fontSize: 76,
    letterSpacing: 330,
    textBoldness: 1,
    zoom: 1.0,
    offsetX: 0,
    offsetY: 0,
    originalDataUrl: null,
    rawCutoutDataUrl: null,
    cutoutDataUrl: null,
    format: "standard_6x6",
    customSizeMm: 80,
    quantity: 1,
    busyBgRemoval: false,
    busyUpload: false,
    submitting: false,
    offline: typeof navigator !== "undefined" ? !navigator.onLine : false,
    socketDisconnected: false,
  };
}

const FORMAT_PRICES_CENTS = {
  small_4x4: 15,
  standard_6x6: 20,
  medium_10x10: 50,
  large_14x14: 100,
  poster_a4: 250,
};

function formatEuros(cents) {
  const euros = Math.floor(cents / 100);
  const rem = String(cents % 100).padStart(2, "0");
  return `${euros},${rem} €`;
}

function clamp(val, min, max) {
  return Math.max(min, Math.min(max, val));
}

function isHeicFile(file) {
  if (!file) return false;
  const type = (file.type || "").toLowerCase();
  const name = (file.name || "").toLowerCase();
  return (
    type === "image/heic" ||
    type === "image/heif" ||
    type === "image/heic-sequence" ||
    type === "image/heif-sequence" ||
    /\.(heic|heif)$/i.test(name)
  );
}

function isSupportedImageFile(file) {
  if (!file) return false;
  if (file.type && file.type.startsWith("image/")) return true;
  return /\.(png|jpe?g|webp|heic|heif)$/i.test(file.name || "");
}

function loadImageElement(src) {
  return new Promise((resolve, reject) => {
    const img = new Image();
    img.onerror = () => reject(new Error("Fichier image invalide."));
    img.onload = () => resolve(img);
    img.src = src;
  });
}

function encodeTransparentCanvas(canvas) {
  try {
    const webp = canvas.toDataURL("image/webp", 0.9);
    if (webp && webp.startsWith("data:image/webp;base64,")) {
      return webp;
    }
  } catch (_e) {
    // Fallback to PNG below
  }
  return canvas.toDataURL("image/png");
}

async function fileToScaledDataUrl(file, maxDim = 1200) {
  let blob = file;
  let mime = (file.type || "").toLowerCase();

  if (isHeicFile(file)) {
    const converted = await convertHeic({
      blob: file,
      toType: "image/jpeg",
      quality: 0.9,
    });
    blob = Array.isArray(converted) ? converted[0] : converted;
    mime = "image/jpeg";
  }

  let dataUrl = await blobToDataUrl(blob);
  let img;
  try {
    img = await loadImageElement(dataUrl);
  } catch (_decodeErr) {
    // Fallback if a HEIC file was uploaded with an empty/wrong MIME or extension
    if (!isHeicFile(file) && typeof convertHeic === "function") {
      try {
        const converted = await convertHeic({
          blob: file,
          toType: "image/jpeg",
          quality: 0.9,
        });
        const convBlob = Array.isArray(converted) ? converted[0] : converted;
        dataUrl = await blobToDataUrl(convBlob);
        mime = "image/jpeg";
        img = await loadImageElement(dataUrl);
      } catch (_heicErr) {
        throw new Error("Impossible de décoder cette image (PNG, JPG, WebP ou HEIC requis).");
      }
    } else {
      throw new Error("Impossible de décoder cette image HEIC/JPEG/PNG/WebP.");
    }
  }

  const natW = img.naturalWidth || img.width;
  const natH = img.naturalHeight || img.height;
  if (!natW || !natH) {
    throw new Error("Dimensions d'image nulles.");
  }

  const scale = Math.min(1, maxDim / Math.max(natW, natH));
  const w = Math.max(1, Math.round(natW * scale));
  const h = Math.max(1, Math.round(natH * scale));

  const canvas = document.createElement("canvas");
  canvas.width = w;
  canvas.height = h;
  const ctx = canvas.getContext("2d");
  if (!ctx) {
    throw new Error("Canvas non supporté.");
  }
  ctx.drawImage(img, 0, 0, w, h);

  const isAlphaFormat =
    mime === "image/png" ||
    mime === "image/webp" ||
    mime === "image/svg+xml" ||
    /\.png$/i.test(file.name || "");

  if (isAlphaFormat) {
    return encodeTransparentCanvas(canvas);
  }

  return canvas.toDataURL("image/jpeg", 0.88);
}

async function scaleDataUrlForAi(dataUrl, maxDim = 1024) {
  const img = await loadImageElement(dataUrl);
  const natW = img.naturalWidth || img.width;
  const natH = img.naturalHeight || img.height;
  if (!natW || !natH) return dataUrl;

  const scale = Math.min(1, maxDim / Math.max(natW, natH));
  if (scale >= 1) return dataUrl;

  const w = Math.max(1, Math.round(natW * scale));
  const h = Math.max(1, Math.round(natH * scale));
  const canvas = document.createElement("canvas");
  canvas.width = w;
  canvas.height = h;
  const ctx = canvas.getContext("2d");
  if (!ctx) return dataUrl;
  ctx.drawImage(img, 0, 0, w, h);
  return canvas.toDataURL("image/jpeg", 0.9);
}

/**
 * Strips semi-transparent shadow halos ("ombres bizarres") and stray alpha specks
 * left around cutout subjects by WASM segmentation.
 */
async function cleanCutoutAlpha(rawDataUrl, threshold = 130) {
  const img = await loadImageElement(rawDataUrl);
  const w = img.naturalWidth || img.width;
  const h = img.naturalHeight || img.height;
  const canvas = document.createElement("canvas");
  canvas.width = w;
  canvas.height = h;
  const ctx = canvas.getContext("2d");
  if (!ctx) return rawDataUrl;

  ctx.drawImage(img, 0, 0, w, h);
  const imageData = ctx.getImageData(0, 0, w, h);
  const data = imageData.data;

  const t = clamp(threshold, 40, 220);
  const low = Math.max(0, t - 28);
  const high = Math.min(255, t + 28);
  const span = Math.max(1, high - low);

  const alphas = new Uint8ClampedArray(w * h);
  for (let i = 0, p = 0; i < data.length; i += 4, p++) {
    const a = data[i + 3];
    if (a <= low) {
      alphas[p] = 0;
    } else if (a >= high) {
      alphas[p] = 255;
    } else {
      const k = (a - low) / span;
      // Smoothstep curve for crisp anti-aliased edges without gray shadow clouds
      alphas[p] = Math.round((k * k * (3 - 2 * k)) * 255);
    }
  }

  // 3x3 speck cleanup: zero isolated low-density border halo pixels
  const cleaned = new Uint8ClampedArray(alphas);
  for (let y = 1; y < h - 1; y++) {
    const row = y * w;
    for (let x = 1; x < w - 1; x++) {
      const p = row + x;
      if (alphas[p] > 0 && alphas[p] < 245) {
        const neighborSum =
          alphas[p - w - 1] +
          alphas[p - w] +
          alphas[p - w + 1] +
          alphas[p - 1] +
          alphas[p + 1] +
          alphas[p + w - 1] +
          alphas[p + w] +
          alphas[p + w + 1];
        if (neighborSum < 48 * 8) {
          cleaned[p] = 0;
        }
      }
    }
  }

  for (let i = 0, p = 0; i < data.length; i += 4, p++) {
    const a = cleaned[p];
    data[i + 3] = a;
    if (a === 0) {
      data[i] = 0;
      data[i + 1] = 0;
      data[i + 2] = 0;
    }
  }

  ctx.putImageData(imageData, 0, 0);
  return encodeTransparentCanvas(canvas);
}

function blobToDataUrl(blob) {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onerror = () => reject(new Error("Erreur lors de la conversion du PNG détouré."));
    reader.onload = () => resolve(reader.result);
    reader.readAsDataURL(blob);
  });
}

function dataUrlToBlob(dataUrl) {
  const [header, base64] = dataUrl.split(",");
  const mimeMatch = header.match(/data:([^;]+);base64/);
  const mime = mimeMatch ? mimeMatch[1] : "image/png";
  const binStr = atob(base64);
  const len = binStr.length;
  const bytes = new Uint8Array(len);
  for (let i = 0; i < len; i++) {
    bytes[i] = binStr.charCodeAt(i);
  }
  return new Blob([bytes], { type: mime });
}

export const MyCreationsSync = {
  mounted() {
    this.loadTokens = () => {
      try {
        const raw = localStorage.getItem(TOKEN_STORAGE_KEY);
        const parsed = raw ? JSON.parse(raw) : [];
        return Array.isArray(parsed)
          ? parsed.filter((t) => typeof t === "string" && t.length >= 8).slice(0, 20)
          : [];
      } catch (_e) {
        return [];
      }
    };

    const existing = this.loadTokens();
    if (existing.length > 0) {
      this.pushEvent("restore_custom_stickers", { tokens: existing });
    }

    this.handleEvent("custom_sticker_saved", ({ token }) => {
      if (!token) return;
      const updated = [token, ...this.loadTokens().filter((t) => t !== token)].slice(0, 20);
      try {
        localStorage.setItem(TOKEN_STORAGE_KEY, JSON.stringify(updated));
      } catch (_e) {
        // Ignore storage quota errors cleanly
      }
    });
  },
};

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
    const s = this.state;
    if (this.topInput) this.topInput.value = s.topText;
    if (this.bottomInput) this.bottomInput.value = s.bottomText;
    if (this.fontSizeInput) this.fontSizeInput.value = String(s.fontSize);
    if (this.letterSpacingInput) this.letterSpacingInput.value = String(s.letterSpacing);
    if (this.boldnessInput) this.boldnessInput.value = String(s.textBoldness);
    if (this.outlineWidthInput) this.outlineWidthInput.value = String(s.textOutlineWidth);
    if (this.outlineColorPicker) this.outlineColorPicker.value = s.textOutlineColor;
    if (this.cutoutCleanupInput) this.cutoutCleanupInput.value = String(s.cutoutCleanup);
    if (this.dropDistanceInput) this.dropDistanceInput.value = String(s.dropDistance);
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
        originalDataUrl: s.originalDataUrl,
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
      offsetX: clamp(parseFloat(draft.offsetX) || 0, -400, 400),
      offsetY: clamp(parseFloat(draft.offsetY) || 0, -400, 400),
      originalDataUrl: typeof draft.originalDataUrl === "string" ? draft.originalDataUrl : null,
      cutoutDataUrl: typeof draft.cutoutDataUrl === "string" ? draft.cutoutDataUrl : null,
      format: typeof draft.format === "string" ? draft.format : "standard_6x6",
      customSizeMm: clamp(parseInt(draft.customSizeMm, 10) || 80, 20, 190),
      quantity: clamp(parseInt(draft.quantity, 10) || 1, 1, 99),
    });

    this.applyInputsFromState();
    this.syncUi();
    this.renderSvg();
  },

  computeDropOffsets() {
    const [dxDir, dyDir] = DROP_DIRECTIONS[this.state.dropDir] || DROP_DIRECTIONS.ne;
    const dist = clamp(this.state.dropDistance, 6, 36);
    return {
      dx: Math.round(dxDir * dist * 0.85),
      dy: Math.round(dyDir * dist * 0.55),
    };
  },

  buildSvgDom() {
    if (!this.stage) return;
    this.stage.innerHTML = "";

    const svg = document.createElementNS(SVG_NS, "svg");
    svg.setAttribute("viewBox", "0 0 1000 1000");
    svg.setAttribute("class", "w-full h-full drop-shadow-xl select-none");

    const defs = document.createElementNS(SVG_NS, "defs");

    const clip = document.createElementNS(SVG_NS, "clipPath");
    clip.setAttribute("id", "preview-inner-circle-clip");
    const clipCircle = document.createElementNS(SVG_NS, "circle");
    clipCircle.setAttribute("cx", "500");
    clipCircle.setAttribute("cy", "500");
    clipCircle.setAttribute("r", "390");
    clip.appendChild(clipCircle);
    defs.appendChild(clip);

    this.subjectFilterEl = document.createElementNS(SVG_NS, "filter");
    this.subjectFilterEl.setAttribute("id", "preview-subject-fx");
    this.subjectFilterEl.setAttribute("filterUnits", "userSpaceOnUse");
    this.subjectFilterEl.setAttribute("x", "80");
    this.subjectFilterEl.setAttribute("y", "80");
    this.subjectFilterEl.setAttribute("width", "840");
    this.subjectFilterEl.setAttribute("height", "840");
    this.subjectFilterEl.setAttribute("color-interpolation-filters", "sRGB");
    defs.appendChild(this.subjectFilterEl);

    this.topArcPath = document.createElementNS(SVG_NS, "path");
    this.topArcPath.setAttribute("id", "preview-top-text-arc");
    defs.appendChild(this.topArcPath);

    this.bottomArcPath = document.createElementNS(SVG_NS, "path");
    this.bottomArcPath.setAttribute("id", "preview-bottom-text-arc");
    defs.appendChild(this.bottomArcPath);

    svg.appendChild(defs);

    const outerCircle = document.createElementNS(SVG_NS, "circle");
    outerCircle.setAttribute("cx", "500");
    outerCircle.setAttribute("cy", "500");
    outerCircle.setAttribute("r", "499");
    outerCircle.setAttribute("fill", "#000000");
    svg.appendChild(outerCircle);

    this.innerBgCircle = document.createElementNS(SVG_NS, "circle");
    this.innerBgCircle.setAttribute("cx", "500");
    this.innerBgCircle.setAttribute("cy", "500");
    this.innerBgCircle.setAttribute("r", "390");
    this.innerBgCircle.setAttribute("fill", "#ffffff");
    svg.appendChild(this.innerBgCircle);

    const clipGroup = document.createElementNS(SVG_NS, "g");
    clipGroup.setAttribute("clip-path", "url(#preview-inner-circle-clip)");

    this.fxGroup = document.createElementNS(SVG_NS, "g");
    this.imageEl = document.createElementNS(SVG_NS, "image");
    this.imageEl.setAttribute("x", "110");
    this.imageEl.setAttribute("y", "110");
    this.imageEl.setAttribute("width", "780");
    this.imageEl.setAttribute("height", "780");
    this.imageEl.setAttribute("visibility", "hidden");
    this.fxGroup.appendChild(this.imageEl);
    clipGroup.appendChild(this.fxGroup);

    const placeholderText = document.createElementNS(SVG_NS, "text");
    placeholderText.setAttribute("x", "500");
    placeholderText.setAttribute("y", "510");
    placeholderText.setAttribute("text-anchor", "middle");
    placeholderText.setAttribute("fill", "#71717a");
    placeholderText.setAttribute("font-size", "42");
    placeholderText.setAttribute("font-weight", "700");
    placeholderText.setAttribute("font-family", "DejaVu Sans, Arial, sans-serif");
    placeholderText.textContent = "Ajoute ta photo";

    this.placeholderGroup = document.createElementNS(SVG_NS, "g");
    this.placeholderGroup.appendChild(placeholderText);
    clipGroup.appendChild(this.placeholderGroup);

    svg.appendChild(clipGroup);

    const innerRim = document.createElementNS(SVG_NS, "circle");
    innerRim.setAttribute("cx", "500");
    innerRim.setAttribute("cy", "500");
    innerRim.setAttribute("r", "390");
    innerRim.setAttribute("fill", "none");
    innerRim.setAttribute("stroke", "#000000");
    innerRim.setAttribute("stroke-width", "5");
    svg.appendChild(innerRim);

    this.textLayer = document.createElementNS(SVG_NS, "g");
    svg.appendChild(this.textLayer);

    this.stage.appendChild(svg);
  },

  updateSubjectFilter() {
    if (!this.subjectFilterEl || !this.fxGroup) return;
    const s = this.state;
    const applyDrop = s.dropShadowEnabled && s.bgRemoved;
    const applyBw = s.bwFilter;

    this.subjectFilterEl.innerHTML = "";

    if (!applyDrop && !applyBw) {
      this.fxGroup.removeAttribute("filter");
      return;
    }

    let sourceForMerge = "SourceGraphic";

    if (applyBw) {
      const bw = document.createElementNS(SVG_NS, "feColorMatrix");
      bw.setAttribute("in", "SourceGraphic");
      bw.setAttribute("type", "saturate");
      bw.setAttribute("values", "0");
      bw.setAttribute("result", "bwImg");
      this.subjectFilterEl.appendChild(bw);
      sourceForMerge = "bwImg";
    }

    if (applyDrop) {
      const { dx, dy } = this.computeDropOffsets();
      const flood = document.createElementNS(SVG_NS, "feFlood");
      flood.setAttribute("flood-color", s.dropShadowColor);
      flood.setAttribute("flood-opacity", "1");
      flood.setAttribute("result", "shadowColor");

      const comp = document.createElementNS(SVG_NS, "feComposite");
      comp.setAttribute("in", "shadowColor");
      comp.setAttribute("in2", "SourceAlpha");
      comp.setAttribute("operator", "in");
      comp.setAttribute("result", "silhouette");

      const offset = document.createElementNS(SVG_NS, "feOffset");
      offset.setAttribute("in", "silhouette");
      offset.setAttribute("dx", String(dx));
      offset.setAttribute("dy", String(dy));
      offset.setAttribute("result", "offsetShadow");

      const merge = document.createElementNS(SVG_NS, "feMerge");
      const n1 = document.createElementNS(SVG_NS, "feMergeNode");
      n1.setAttribute("in", "offsetShadow");
      const n2 = document.createElementNS(SVG_NS, "feMergeNode");
      n2.setAttribute("in", sourceForMerge);
      merge.appendChild(n1);
      merge.appendChild(n2);

      this.subjectFilterEl.appendChild(flood);
      this.subjectFilterEl.appendChild(comp);
      this.subjectFilterEl.appendChild(offset);
      this.subjectFilterEl.appendChild(merge);
    }

    this.fxGroup.setAttribute("filter", "url(#preview-subject-fx)");
  },

  renderSvg() {
    if (!this.stage) return;
    const s = this.state;

    const activeDataUrl = s.bgRemoved && s.cutoutDataUrl ? s.cutoutDataUrl : s.originalDataUrl;
    const innerFill = s.bgRemoved ? s.innerBgColor : "#ffffff";
    this.innerBgCircle.setAttribute("fill", innerFill);
    this.updateSubjectFilter();

    if (activeDataUrl) {
      this.imageEl.setAttribute("href", activeDataUrl);
      this.imageEl.setAttributeNS(XLINK_NS, "xlink:href", activeDataUrl);
      this.imageEl.setAttribute("preserveAspectRatio", s.bgRemoved ? "xMidYMid meet" : "xMidYMid slice");
      this.imageEl.setAttribute(
        "transform",
        `translate(${s.offsetX.toFixed(2)} ${s.offsetY.toFixed(2)}) translate(500 500) scale(${s.zoom.toFixed(3)}) translate(-500 -500)`
      );
      this.imageEl.setAttribute("visibility", "visible");
      this.placeholderGroup.setAttribute("visibility", "hidden");
    } else {
      this.imageEl.setAttribute("visibility", "hidden");
      this.placeholderGroup.setAttribute("visibility", "visible");
    }

    this.textLayer.innerHTML = "";
    this.appendCurvedText(
      s.topText.trim(),
      "top",
      s.textStyle,
      s.fontSize,
      s.letterSpacing,
      s.textBoldness,
      s.textOutlineColor,
      s.textOutlineWidth
    );
    this.appendCurvedText(
      s.bottomText.trim(),
      "bottom",
      s.textStyle,
      s.fontSize,
      s.letterSpacing,
      s.textBoldness,
      s.textOutlineColor,
      s.textOutlineWidth
    );
  },

  appendCurvedText(
    text,
    position,
    style,
    fontSize,
    letterSpacing,
    boldness = 1,
    outlineColor = "#ef4444",
    outlineWidth = 8
  ) {
    if (!text) return;

    const graphemes = Array.from(text);
    const widths = graphemes.map((ch) => charAdvanceEm(ch) * fontSize);
    const gap = fontSize * (letterSpacing / 1000.0);
    const totalLen =
      widths.reduce((acc, w) => acc + w, 0) + gap * Math.max(0, graphemes.length - 1);
    const radius = 445.0;
    const totalAngle = totalLen / radius;
    const fontWeight = boldness === 0 ? "700" : "900";
    const boldStrokeNum = fontSize * Math.max(0, boldness - 1) * 0.01;
    const boldStroke = boldStrokeNum.toFixed(2);
    const hasOutline = style === "outline" || style === "outline_rainbow";

    const startAngle =
      position === "top" ? -Math.PI / 2 - totalAngle / 2 : Math.PI / 2 + totalAngle / 2;

    let dist = 0;
    let colorIdx = 0;

    for (let i = 0; i < graphemes.length; i++) {
      const ch = graphemes[i];
      const w = widths[i];
      const centerDist = dist + w / 2;
      dist += w + gap;

      if (ch.trim() === "") continue;

      const theta =
        position === "top" ? startAngle + centerDist / radius : startAngle - centerDist / radius;
      const rotDeg =
        position === "top" ? (theta * 180) / Math.PI + 90 : (theta * 180) / Math.PI - 90;

      const x = (500 + radius * Math.cos(theta)).toFixed(2);
      const y = (500 + radius * Math.sin(theta)).toFixed(2);
      const rotAttr = `rotate(${rotDeg.toFixed(2)} ${x} ${y})`;

      if (hasOutline) {
        const strokeColor =
          style === "outline_rainbow"
            ? RAINBOW_PALETTE[colorIdx % RAINBOW_PALETTE.length]
            : outlineColor;
        const outerStroke = (boldStrokeNum + 2 * outlineWidth).toFixed(2);

        const outlineNode = document.createElementNS(SVG_NS, "text");
        outlineNode.setAttribute("x", x);
        outlineNode.setAttribute("y", y);
        outlineNode.setAttribute("dy", "0.35em");
        outlineNode.setAttribute("transform", rotAttr);
        outlineNode.setAttribute("font-family", FONT_FAMILY);
        outlineNode.setAttribute("font-weight", fontWeight);
        outlineNode.setAttribute("font-size", String(fontSize));
        outlineNode.setAttribute("text-anchor", "middle");
        outlineNode.setAttribute("fill", "none");
        outlineNode.setAttribute("stroke", strokeColor);
        outlineNode.setAttribute("stroke-width", outerStroke);
        outlineNode.setAttribute("stroke-linejoin", "round");
        outlineNode.setAttribute("stroke-linecap", "round");
        outlineNode.textContent = ch;
        this.textLayer.appendChild(outlineNode);
      }

      const color =
        style === "rainbow"
          ? RAINBOW_PALETTE[colorIdx % RAINBOW_PALETTE.length]
          : "#ffffff";
      colorIdx++;

      const t = document.createElementNS(SVG_NS, "text");
      t.setAttribute("x", x);
      t.setAttribute("y", y);
      t.setAttribute("dy", "0.35em");
      t.setAttribute("transform", rotAttr);
      t.setAttribute("font-family", FONT_FAMILY);
      t.setAttribute("font-weight", fontWeight);
      t.setAttribute("font-size", String(fontSize));
      t.setAttribute("text-anchor", "middle");
      t.setAttribute("fill", color);
      if (boldness >= 2) {
        t.setAttribute("stroke", color);
        t.setAttribute("stroke-width", boldStroke);
        t.setAttribute("stroke-linejoin", "round");
        t.setAttribute("stroke-linecap", "round");
      } else {
        t.setAttribute("stroke", "none");
      }
      t.textContent = ch;
      this.textLayer.appendChild(t);
    }
  },

  syncUi() {
    const s = this.state;
    const hasPhoto = Boolean(s.originalDataUrl);

    if (this.fontSizeLabel) this.fontSizeLabel.textContent = `${s.fontSize} px`;
    if (this.letterSpacingLabel) this.letterSpacingLabel.textContent = `${s.letterSpacing}`;
    if (this.boldnessInput) this.boldnessInput.value = String(s.textBoldness);
    if (this.boldnessLabel) {
      this.boldnessLabel.textContent = BOLDNESS_LABELS[s.textBoldness] || "Normal";
    }
    if (this.stage) {
      this.stage.classList.toggle("cursor-pointer", !hasPhoto);
      this.stage.classList.toggle("cursor-grab", hasPhoto);
    }
    if (this.stageLoader) {
      const busy = s.busyBgRemoval || s.busyUpload;
      this.stageLoader.classList.toggle("hidden", !busy);
      this.stageLoader.classList.toggle("flex", busy);
    }
    if (this.zoomRange) this.zoomRange.value = s.zoom.toFixed(2);
    if (this.zoomLabel) this.zoomLabel.textContent = `${Math.round(s.zoom * 100)}%`;
    if (this.cutoutCleanupLabel) this.cutoutCleanupLabel.textContent = String(s.cutoutCleanup);
    if (this.dropDistanceLabel) this.dropDistanceLabel.textContent = `${s.dropDistance} px`;
    if (this.qtyValueEl) this.qtyValueEl.textContent = String(s.quantity);

    if (this.removeBgBtn) {
      this.removeBgBtn.disabled = !hasPhoto || s.busyBgRemoval || s.busyUpload || s.submitting;
    }

    if (this.restoreBgBtn) {
      this.restoreBgBtn.classList.toggle("hidden", !s.bgRemoved);
    }

    if (this.cutoutControls) {
      this.cutoutControls.classList.toggle("hidden", !s.bgRemoved);
    }

    if (this.bgColorSection) {
      this.bgColorSection.classList.toggle("hidden", !s.bgRemoved);
    }

    if (this.bgColorPicker) {
      this.bgColorPicker.value = s.innerBgColor;
    }

    if (this.bwToggleBtn) {
      this.bwToggleBtn.disabled = !hasPhoto;
      this.bwToggleBtn.setAttribute("aria-pressed", String(s.bwFilter));
      this.bwToggleBtn.classList.toggle("border-zinc-900", s.bwFilter);
      this.bwToggleBtn.classList.toggle("bg-zinc-900", s.bwFilter);
      this.bwToggleBtn.classList.toggle("text-white", s.bwFilter);
      this.bwToggleBtn.classList.toggle("border-zinc-200", !s.bwFilter);
      this.bwToggleBtn.classList.toggle("bg-white", !s.bwFilter);
      this.bwToggleBtn.classList.toggle("text-zinc-700", !s.bwFilter);
    }

    if (this.dropShadowToggleBtn) {
      this.dropShadowToggleBtn.setAttribute("aria-pressed", String(s.dropShadowEnabled));
      this.dropShadowToggleBtn.classList.toggle("border-rose-600", s.dropShadowEnabled);
      this.dropShadowToggleBtn.classList.toggle("bg-rose-600", s.dropShadowEnabled);
      this.dropShadowToggleBtn.classList.toggle("text-white", s.dropShadowEnabled);
      this.dropShadowToggleBtn.classList.toggle("border-zinc-200", !s.dropShadowEnabled);
      this.dropShadowToggleBtn.classList.toggle("bg-white", !s.dropShadowEnabled);
      this.dropShadowToggleBtn.classList.toggle("text-zinc-700", !s.dropShadowEnabled);
    }

    if (this.dropShadowOptions) {
      this.dropShadowOptions.classList.toggle("hidden", !(s.bgRemoved && s.dropShadowEnabled));
    }

    if (this.dropShadowColorPicker) {
      this.dropShadowColorPicker.value = s.dropShadowColor;
    }

    this.el.querySelectorAll("button[data-drop-swatch]").forEach((btn) => {
      const active = s.dropShadowColor.toLowerCase() === btn.dataset.dropSwatch.toLowerCase();
      btn.classList.toggle("ring-2", active);
      btn.classList.toggle("ring-zinc-900", active);
      btn.classList.toggle("ring-offset-2", active);
    });

    this.el.querySelectorAll("button[data-drop-dir]").forEach((btn) => {
      const active = s.dropDir === btn.dataset.dropDir;
      btn.classList.toggle("border-zinc-900", active);
      btn.classList.toggle("bg-zinc-900", active);
      btn.classList.toggle("text-white", active);
      btn.classList.toggle("border-zinc-200", !active);
      btn.classList.toggle("bg-white", !active);
      btn.classList.toggle("text-zinc-600", !active);
    });

    this.el.querySelectorAll("button[data-bg-swatch]").forEach((btn) => {
      const active = s.innerBgColor.toLowerCase() === btn.dataset.bgSwatch.toLowerCase();
      btn.classList.toggle("ring-2", active);
      btn.classList.toggle("ring-zinc-900", active);
      btn.classList.toggle("ring-offset-2", active);
    });

    if (this.connectionBanner) {
      const showConn = s.offline || s.socketDisconnected;
      this.connectionBanner.classList.toggle("hidden", !showConn);
      this.connectionBanner.classList.toggle("flex", showConn);
    }

    const outlineActive = s.textStyle === "outline" || s.textStyle === "outline_rainbow";
    if (this.outlineOptions) {
      this.outlineOptions.classList.toggle("hidden", !outlineActive);
    }
    if (this.outlineColorPicker) {
      this.outlineColorPicker.value = s.textOutlineColor;
    }
    if (this.outlineWidthLabel) {
      this.outlineWidthLabel.textContent = `${s.textOutlineWidth} px`;
    }
    if (this.outlineRainbowBtn) {
      const isRainbowOutline = s.textStyle === "outline_rainbow";
      this.outlineRainbowBtn.classList.toggle("ring-2", isRainbowOutline);
      this.outlineRainbowBtn.classList.toggle("ring-zinc-900", isRainbowOutline);
      this.outlineRainbowBtn.classList.toggle("ring-offset-2", isRainbowOutline);
    }
    this.el.querySelectorAll("button[data-outline-swatch]").forEach((btn) => {
      const active =
        s.textStyle === "outline" &&
        s.textOutlineColor.toLowerCase() === btn.dataset.outlineSwatch.toLowerCase();
      btn.classList.toggle("ring-2", active);
      btn.classList.toggle("ring-zinc-900", active);
      btn.classList.toggle("ring-offset-2", active);
    });

    this.el.querySelectorAll("button[data-text-style]").forEach((btn) => {
      const targetStyle = btn.dataset.textStyle;
      const active =
        targetStyle === "outline" ? outlineActive : s.textStyle === targetStyle;
      btn.classList.toggle("border-zinc-900", active);
      btn.classList.toggle("bg-zinc-900", active);
      btn.classList.toggle("text-white", active);
      btn.classList.toggle("dark:border-white", active);
      btn.classList.toggle("dark:bg-white", active);
      btn.classList.toggle("dark:text-zinc-900", active);
      btn.classList.toggle("border-zinc-200", !active);
      btn.classList.toggle("bg-zinc-50/90", !active);
      btn.classList.toggle("text-zinc-700", !active);
    });

    this.el.querySelectorAll("button[data-custom-format]").forEach((btn) => {
      const active = s.format === btn.dataset.customFormat;
      btn.classList.toggle("border-zinc-900", active);
      btn.classList.toggle("bg-zinc-900", active);
      btn.classList.toggle("text-white", active);
      btn.classList.toggle("dark:border-white", active);
      btn.classList.toggle("dark:bg-white", active);
      btn.classList.toggle("dark:text-zinc-900", active);
      btn.classList.toggle("border-zinc-200", !active);
      btn.classList.toggle("bg-zinc-50/90", !active);
      btn.classList.toggle("text-zinc-700", !active);
    });

    if (this.customSizePanel) {
      this.customSizePanel.classList.toggle("hidden", s.format !== "custom");
    }
    if (this.customSizeRange) {
      this.customSizeRange.value = String(s.customSizeMm);
    }
    const customDim = `${formatCmDim(s.customSizeMm)}×${formatCmDim(s.customSizeMm)} cm`;
    const customCents = customPriceCents(s.customSizeMm);
    if (this.customSizeLabel) this.customSizeLabel.textContent = customDim;
    if (this.customSizePrice) this.customSizePrice.textContent = formatEuros(customCents);

    const customBtnSub = this.el.querySelector("#custom-format-custom-subtitle");
    if (customBtnSub) {
      customBtnSub.textContent = `${customDim} · ${formatEuros(customCents)}`;
    }

    if (this.addToCartBtn) {
      const unitCents = s.format === "custom" ? customCents : FORMAT_PRICES_CENTS[s.format] || 20;
      const totalCents = unitCents * s.quantity;
      this.addToCartBtn.disabled = !hasPhoto || s.busyBgRemoval || s.busyUpload || s.submitting;
      const labelSpan = this.addToCartBtn.querySelector("[data-submit-label]");
      if (labelSpan) {
        labelSpan.textContent = s.submitting
          ? "Génération HD 300 DPI..."
          : `Créer & ajouter au panier (${formatEuros(totalCents)})`;
      }
    }
  },

  showError(msg) {
    if (!this.errorBox) return;
    if (msg) {
      this.errorBox.textContent = msg;
      this.errorBox.classList.remove("hidden");
    } else {
      this.errorBox.textContent = "";
      this.errorBox.classList.add("hidden");
    }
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
      this.state.originalDataUrl = dataUrl;
      this.state.rawCutoutDataUrl = null;
      this.state.cutoutDataUrl = null;
      this.state.bgRemoved = false;
      this.state.dropShadowEnabled = false;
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
      this.renderSvg();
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
      const aiDataUrl = await scaleDataUrlForAi(this.state.originalDataUrl, 1024);
      const inputBlob = dataUrlToBlob(aiDataUrl);

      const runRemoval = () =>
        removeBackground(inputBlob, {
          model: "isnet_quint8",
          fetchArgs: { cache: "force-cache" },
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
        outBlob = await runRemoval();
      } catch (firstErr) {
        if (navigator.onLine) {
          if (this.bgProgressText) {
            this.bgProgressText.textContent = "Nouvelle tentative réseau...";
          }
          await new Promise((r) => setTimeout(r, 1500));
          outBlob = await runRemoval();
        } else {
          throw firstErr;
        }
      }

      const rawDataUrl = await blobToDataUrl(outBlob);
      this.state.rawCutoutDataUrl = rawDataUrl;
      this.state.cutoutDataUrl = await cleanCutoutAlpha(rawDataUrl, this.state.cutoutCleanup);
      this.state.bgRemoved = true;
      this.state.zoom = 1.0;
      this.state.offsetX = 0;
      this.state.offsetY = 0;
      this.scheduleSaveDraft();
    } catch (_err) {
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
        inner_bg_color: s.bgRemoved ? s.innerBgColor : "#ffffff",
        font_size: s.fontSize,
        letter_spacing: s.letterSpacing,
        text_boldness: s.textBoldness,
        zoom: Number(s.zoom.toFixed(3)),
        offset_x: Number(s.offsetX.toFixed(2)),
        offset_y: Number(s.offsetY.toFixed(2)),
        bg_removed: s.bgRemoved,
        bw_filter: s.bwFilter,
        drop_shadow_enabled: s.bgRemoved && s.dropShadowEnabled,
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
      });
    });

    this.el.querySelectorAll("button[data-drop-dir]").forEach((btn) => {
      on(btn, "click", () => {
        this.state.dropDir = btn.dataset.dropDir;
        this.syncUi();
        this.renderSvg();
      });
    });

    on(this.dropDistanceInput, "input", (e) => {
      this.state.dropDistance = clamp(parseInt(e.target.value, 10) || 22, 6, 36);
      this.syncUi();
      this.renderSvg();
    });

    on(this.zoomRange, "input", (e) => {
      this.state.zoom = clamp(parseFloat(e.target.value) || 1.0, 0.4, 4.0);
      this.syncUi();
      this.renderSvg();
    });

    on(this.el.querySelector("#custom-zoom-dec"), "click", () => {
      this.state.zoom = clamp(this.state.zoom - 0.15, 0.4, 4.0);
      this.syncUi();
      this.renderSvg();
    });

    on(this.el.querySelector("#custom-zoom-inc"), "click", () => {
      this.state.zoom = clamp(this.state.zoom + 0.15, 0.4, 4.0);
      this.syncUi();
      this.renderSvg();
    });

    on(this.el.querySelector("#custom-reset-pos-btn"), "click", () => {
      this.state.zoom = 1.0;
      this.state.offsetX = 0;
      this.state.offsetY = 0;
      this.syncUi();
      this.renderSvg();
    });

    on(this.removeBgBtn, "click", () => this.runBackgroundRemoval());

    on(this.restoreBgBtn, "click", () => {
      this.state.bgRemoved = false;
      this.state.dropShadowEnabled = false;
      this.syncUi();
      this.renderSvg();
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
      });
    });

    on(this.customSizeRange, "input", (e) => {
      this.state.customSizeMm = clamp(parseInt(e.target.value, 10) || 80, 20, 190);
      this.state.format = "custom";
      this.syncUi();
    });

    on(this.el.querySelector("#custom-qty-dec"), "click", () => {
      this.state.quantity = clamp(this.state.quantity - 1, 1, 99);
      this.syncUi();
    });

    on(this.el.querySelector("#custom-qty-inc"), "click", () => {
      this.state.quantity = clamp(this.state.quantity + 1, 1, 99);
      this.syncUi();
    });

    on(this.addToCartBtn, "click", () => this.submitCustomSticker());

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
          -400,
          400
        );
        this.state.offsetY = clamp(
          this.state.offsetY + (e.clientY - prev.y) * svgScale,
          -400,
          400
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
      this.pointers.delete(e.pointerId);
      if (this.pointers.size < 2) {
        this.prevPinchDist = null;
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
      },
      { passive: false }
    );
  },
};
