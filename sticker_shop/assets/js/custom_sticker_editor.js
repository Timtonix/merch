import { removeBackground } from "@imgly/background-removal";

const SVG_NS = "http://www.w3.org/2000/svg";
const XLINK_NS = "http://www.w3.org/1999/xlink";
const RAINBOW_PALETTE = [
  "#ef4444",
  "#f97316",
  "#facc15",
  "#22c55e",
  "#06b6d4",
  "#3b82f6",
  "#a855f7",
];

const TOKEN_STORAGE_KEY = "sticker_shop:my_custom_tokens";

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

function fileToScaledDataUrl(file, maxDim = 1200) {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onerror = () => reject(new Error("Impossible de lire le fichier."));
    reader.onload = () => {
      const img = new Image();
      img.onerror = () => reject(new Error("Fichier image invalide."));
      img.onload = () => {
        const natW = img.naturalWidth || img.width;
        const natH = img.naturalHeight || img.height;
        if (!natW || !natH) {
          reject(new Error("Dimensions d'image nulles."));
          return;
        }

        const scale = Math.min(1, maxDim / Math.max(natW, natH));
        const w = Math.max(1, Math.round(natW * scale));
        const h = Math.max(1, Math.round(natH * scale));

        const canvas = document.createElement("canvas");
        canvas.width = w;
        canvas.height = h;
        const ctx = canvas.getContext("2d");
        if (!ctx) {
          reject(new Error("Canvas non supporté."));
          return;
        }
        ctx.drawImage(img, 0, 0, w, h);

        const isPngOrWebp =
          file.type === "image/png" ||
          file.type === "image/webp" ||
          file.type === "image/svg+xml";

        const outMime = isPngOrWebp ? "image/png" : "image/jpeg";
        const quality = isPngOrWebp ? undefined : 0.92;
        resolve(canvas.toDataURL(outMime, quality));
      };
      img.src = reader.result;
    };
    reader.readAsDataURL(file);
  });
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
    this.state = {
      topText: "MON STICKER",
      bottomText: "FAIT MAISON",
      textStyle: "white_red_outline",
      bgRemoved: false,
      innerBgColor: "#ffffff",
      fontSize: 74,
      zoom: 1.0,
      offsetX: 0,
      offsetY: 0,
      originalDataUrl: null,
      cutoutDataUrl: null,
      format: "standard_6x6",
      quantity: 1,
      busyBgRemoval: false,
      submitting: false,
    };

    this.pointers = new Map();
    this.prevPinchDist = null;

    this.stage = this.el.querySelector("#custom-svg-stage");
    this.photoInput = this.el.querySelector("#custom-photo-input");
    this.topInput = this.el.querySelector("#custom-top-text");
    this.bottomInput = this.el.querySelector("#custom-bottom-text");
    this.fontSizeInput = this.el.querySelector("#custom-font-size");
    this.fontSizeLabel = this.el.querySelector("#custom-font-size-label");
    this.zoomRange = this.el.querySelector("#custom-zoom-range");
    this.zoomLabel = this.el.querySelector("#custom-zoom-label");
    this.removeBgBtn = this.el.querySelector("#custom-remove-bg-btn");
    this.restoreBgBtn = this.el.querySelector("#custom-restore-bg-btn");
    this.bgProgressWrap = this.el.querySelector("#custom-bg-progress");
    this.bgProgressBar = this.el.querySelector("#custom-bg-progress-bar");
    this.bgProgressText = this.el.querySelector("#custom-bg-progress-text");
    this.bgColorSection = this.el.querySelector("#custom-bg-color-section");
    this.bgColorPicker = this.el.querySelector("#custom-inner-bg-picker");
    this.qtyValueEl = this.el.querySelector("#custom-qty-value");
    this.addToCartBtn = this.el.querySelector("#custom-add-to-cart-btn");
    this.errorBox = this.el.querySelector("#custom-editor-error");

    if (this.topInput) this.topInput.value = this.state.topText;
    if (this.bottomInput) this.bottomInput.value = this.state.bottomText;

    this.buildSvgDom();
    this.syncUi();
    this.renderSvg();
    this.bindEvents();
  },

  destroyed() {
    if (this.cleanupCallbacks) {
      this.cleanupCallbacks.forEach((fn) => fn());
    }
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
    clipCircle.setAttribute("r", "356");
    clip.appendChild(clipCircle);
    defs.appendChild(clip);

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
    outerCircle.setAttribute("r", "492");
    outerCircle.setAttribute("fill", "#000000");
    svg.appendChild(outerCircle);

    this.innerBgCircle = document.createElementNS(SVG_NS, "circle");
    this.innerBgCircle.setAttribute("cx", "500");
    this.innerBgCircle.setAttribute("cy", "500");
    this.innerBgCircle.setAttribute("r", "356");
    this.innerBgCircle.setAttribute("fill", "#ffffff");
    svg.appendChild(this.innerBgCircle);

    const clipGroup = document.createElementNS(SVG_NS, "g");
    clipGroup.setAttribute("clip-path", "url(#preview-inner-circle-clip)");

    this.imageEl = document.createElementNS(SVG_NS, "image");
    this.imageEl.setAttribute("x", "144");
    this.imageEl.setAttribute("y", "144");
    this.imageEl.setAttribute("width", "712");
    this.imageEl.setAttribute("height", "712");
    this.imageEl.setAttribute("visibility", "hidden");
    clipGroup.appendChild(this.imageEl);

    this.placeholderGroup = document.createElementNS(SVG_NS, "g");
    const phText1 = document.createElementNS(SVG_NS, "text");
    phText1.setAttribute("x", "500");
    phText1.setAttribute("y", "485");
    phText1.setAttribute("text-anchor", "middle");
    phText1.setAttribute("fill", "#71717a");
    phText1.setAttribute("font-size", "42");
    phText1.setAttribute("font-weight", "700");
    phText1.setAttribute("font-family", "DejaVu Sans, Arial, sans-serif");
    phText1.textContent = "Ajoute ta photo";

    const phText2 = document.createElementNS(SVG_NS, "text");
    phText2.setAttribute("x", "500");
    phText2.setAttribute("y", "535");
    phText2.setAttribute("text-anchor", "middle");
    phText2.setAttribute("fill", "#a1a1aa");
    phText2.setAttribute("font-size", "26");
    phText2.setAttribute("font-weight", "500");
    phText2.setAttribute("font-family", "DejaVu Sans, Arial, sans-serif");
    phText2.textContent = "PNG, JPG ou WebP · drag & zoom";

    this.placeholderGroup.appendChild(phText1);
    this.placeholderGroup.appendChild(phText2);
    clipGroup.appendChild(this.placeholderGroup);

    svg.appendChild(clipGroup);

    const innerRim = document.createElementNS(SVG_NS, "circle");
    innerRim.setAttribute("cx", "500");
    innerRim.setAttribute("cy", "500");
    innerRim.setAttribute("r", "356");
    innerRim.setAttribute("fill", "none");
    innerRim.setAttribute("stroke", "#000000");
    innerRim.setAttribute("stroke-width", "6");
    svg.appendChild(innerRim);

    this.textLayer = document.createElementNS(SVG_NS, "g");
    svg.appendChild(this.textLayer);

    this.stage.appendChild(svg);
  },

  renderSvg() {
    if (!this.stage) return;
    const s = this.state;

    const activeDataUrl = s.bgRemoved && s.cutoutDataUrl ? s.cutoutDataUrl : s.originalDataUrl;
    const innerFill = s.bgRemoved ? s.innerBgColor : "#ffffff";
    this.innerBgCircle.setAttribute("fill", innerFill);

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

    const capHalf = Math.round(s.fontSize * 0.35);
    const rTop = 424 - capHalf;
    const rBottom = 424 + capHalf;

    this.topArcPath.setAttribute("d", `M ${500 - rTop},500 A ${rTop},${rTop} 0 1,1 ${500 + rTop},500`);
    this.bottomArcPath.setAttribute(
      "d",
      `M ${500 - rBottom},500 A ${rBottom},${rBottom} 0 1,0 ${500 + rBottom},500`
    );

    this.textLayer.innerHTML = "";
    this.appendArcText("preview-top-text-arc", s.topText.trim(), s.textStyle, s.fontSize);
    this.appendArcText("preview-bottom-text-arc", s.bottomText.trim(), s.textStyle, s.fontSize);
  },

  appendArcText(arcId, text, style, fontSize) {
    if (!text) return;

    const createBaseText = () => {
      const t = document.createElementNS(SVG_NS, "text");
      t.setAttribute("font-family", "DejaVu Sans, Arial, Helvetica, sans-serif");
      t.setAttribute("font-weight", "800");
      t.setAttribute("font-size", String(fontSize));
      t.setAttribute("letter-spacing", "3");
      t.setAttribute("text-anchor", "middle");
      return t;
    };

    const createTextPath = () => {
      const tp = document.createElementNS(SVG_NS, "textPath");
      tp.setAttribute("href", `#${arcId}`);
      tp.setAttributeNS(XLINK_NS, "xlink:href", `#${arcId}`);
      tp.setAttribute("startOffset", "50%");
      return tp;
    };

    if (style === "white_red_outline") {
      const strokeW = Math.max(8, Math.round(fontSize * 0.19));

      const tStroke = createBaseText();
      tStroke.setAttribute("fill", "none");
      tStroke.setAttribute("stroke", "#dc2626");
      tStroke.setAttribute("stroke-width", String(strokeW));
      tStroke.setAttribute("stroke-linejoin", "round");
      tStroke.setAttribute("stroke-linecap", "round");
      const tpStroke = createTextPath();
      tpStroke.textContent = text;
      tStroke.appendChild(tpStroke);

      const tFill = createBaseText();
      tFill.setAttribute("fill", "#ffffff");
      const tpFill = createTextPath();
      tpFill.textContent = text;
      tFill.appendChild(tpFill);

      this.textLayer.appendChild(tStroke);
      this.textLayer.appendChild(tFill);
    } else if (style === "rainbow") {
      const t = createBaseText();
      const tp = createTextPath();
      let colorIdx = 0;
      for (const ch of Array.from(text)) {
        const tspan = document.createElementNS(SVG_NS, "tspan");
        tspan.textContent = ch;
        if (ch.trim() !== "") {
          tspan.setAttribute("fill", RAINBOW_PALETTE[colorIdx % RAINBOW_PALETTE.length]);
          colorIdx++;
        }
        tp.appendChild(tspan);
      }
      t.appendChild(tp);
      this.textLayer.appendChild(t);
    } else {
      const t = createBaseText();
      t.setAttribute("fill", "#ffffff");
      const tp = createTextPath();
      tp.textContent = text;
      t.appendChild(tp);
      this.textLayer.appendChild(t);
    }
  },

  syncUi() {
    const s = this.state;
    const hasPhoto = Boolean(s.originalDataUrl);

    if (this.fontSizeLabel) this.fontSizeLabel.textContent = `${s.fontSize} px`;
    if (this.zoomRange) this.zoomRange.value = s.zoom.toFixed(2);
    if (this.zoomLabel) this.zoomLabel.textContent = `${Math.round(s.zoom * 100)}%`;
    if (this.qtyValueEl) this.qtyValueEl.textContent = String(s.quantity);

    if (this.removeBgBtn) {
      this.removeBgBtn.disabled = !hasPhoto || s.busyBgRemoval || s.submitting;
    }

    if (this.restoreBgBtn) {
      this.restoreBgBtn.classList.toggle("hidden", !s.bgRemoved);
    }

    if (this.bgColorSection) {
      this.bgColorSection.classList.toggle("hidden", !s.bgRemoved);
    }

    if (this.bgColorPicker) {
      this.bgColorPicker.value = s.innerBgColor;
    }

    this.el.querySelectorAll("button[data-bg-swatch]").forEach((btn) => {
      const active = s.innerBgColor.toLowerCase() === btn.dataset.bgSwatch.toLowerCase();
      btn.classList.toggle("ring-2", active);
      btn.classList.toggle("ring-zinc-900", active);
      btn.classList.toggle("ring-offset-2", active);
    });

    this.el.querySelectorAll("button[data-text-style]").forEach((btn) => {
      const active = s.textStyle === btn.dataset.textStyle;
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

    if (this.addToCartBtn) {
      const unitCents = FORMAT_PRICES_CENTS[s.format] || 20;
      const totalCents = unitCents * s.quantity;
      this.addToCartBtn.disabled = !hasPhoto || s.busyBgRemoval || s.submitting;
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
    if (!file || !file.type.startsWith("image/")) {
      this.showError("Choisis une image valide (PNG, JPG ou WebP).");
      return;
    }

    this.showError(null);
    try {
      const dataUrl = await fileToScaledDataUrl(file, 1200);
      this.state.originalDataUrl = dataUrl;
      this.state.cutoutDataUrl = null;
      this.state.bgRemoved = false;
      this.state.zoom = 1.0;
      this.state.offsetX = 0;
      this.state.offsetY = 0;
      this.syncUi();
      this.renderSvg();
    } catch (err) {
      this.showError(err.message || "Impossible de charger cette image.");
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
    if (this.bgProgressText) this.bgProgressText.textContent = "Chargement du détourage IA...";

    try {
      const inputBlob = dataUrlToBlob(this.state.originalDataUrl);
      const outBlob = await removeBackground(inputBlob, {
        model: "isnet_quint8",
        output: { format: "image/png" },
        progress: (key, current, total) => {
          if (total > 0 && this.bgProgressBar && this.bgProgressText) {
            const pct = clamp(Math.round((current / total) * 100), 5, 98);
            this.bgProgressBar.style.width = `${pct}%`;
            const phase = key && key.includes("fetch") ? "Téléchargement modèle IA" : "Détourage du sujet";
            this.bgProgressText.textContent = `${phase} (${pct}%)...`;
          }
        },
      });

      this.state.cutoutDataUrl = await blobToDataUrl(outBlob);
      this.state.bgRemoved = true;
      this.state.zoom = 1.0;
      this.state.offsetX = 0;
      this.state.offsetY = 0;
    } catch (_err) {
      this.showError("Le détourage automatique a échoué sur cette image. Réessaie ou utilise l'image complète.");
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
    if (s.submitting || s.busyBgRemoval) return;

    this.showError(null);
    s.submitting = true;
    this.syncUi();

    this.pushEvent(
      "create_custom_sticker",
      {
        top_text: s.topText,
        bottom_text: s.bottomText,
        text_style: s.textStyle,
        inner_bg_color: s.bgRemoved ? s.innerBgColor : "#ffffff",
        font_size: s.fontSize,
        zoom: Number(s.zoom.toFixed(3)),
        offset_x: Number(s.offsetX.toFixed(2)),
        offset_y: Number(s.offsetY.toFixed(2)),
        bg_removed: s.bgRemoved,
        image_data_url: activeDataUrl,
        format: s.format,
        quantity: s.quantity,
      },
      (reply) => {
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

    on(this.stage, "dragover", (e) => {
      e.preventDefault();
    });
    on(this.stage, "drop", (e) => {
      e.preventDefault();
      const file = e.dataTransfer && e.dataTransfer.files && e.dataTransfer.files[0];
      if (file) this.handleFileSelected(file);
    });

    on(this.topInput, "input", (e) => {
      this.state.topText = e.target.value;
      this.renderSvg();
    });

    on(this.bottomInput, "input", (e) => {
      this.state.bottomText = e.target.value;
      this.renderSvg();
    });

    on(this.fontSizeInput, "input", (e) => {
      this.state.fontSize = clamp(parseInt(e.target.value, 10) || 74, 44, 96);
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
      this.syncUi();
      this.renderSvg();
    });

    on(this.bgColorPicker, "input", (e) => {
      this.state.innerBgColor = e.target.value;
      this.syncUi();
      this.renderSvg();
    });

    this.el.querySelectorAll("button[data-bg-swatch]").forEach((btn) => {
      on(btn, "click", () => {
        this.state.innerBgColor = btn.dataset.bgSwatch;
        this.syncUi();
        this.renderSvg();
      });
    });

    this.el.querySelectorAll("button[data-text-style]").forEach((btn) => {
      on(btn, "click", () => {
        this.state.textStyle = btn.dataset.textStyle;
        this.syncUi();
        this.renderSvg();
      });
    });

    this.el.querySelectorAll("button[data-custom-format]").forEach((btn) => {
      on(btn, "click", () => {
        this.state.format = btn.dataset.customFormat;
        this.syncUi();
      });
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
