import { clamp } from "./draft_store";

let _heicConverterPromise = null;
export function loadHeicConverter() {
  if (!_heicConverterPromise) {
    _heicConverterPromise = import("heic2any")
      .then((mod) => mod?.default || mod)
      .catch((err) => {
        _heicConverterPromise = null;
        throw err;
      });
  }
  return _heicConverterPromise;
}

let _removeBgPromise = null;
export function loadRemoveBackground() {
  if (!_removeBgPromise) {
    _removeBgPromise = import("@imgly/background-removal")
      .then((mod) => mod.removeBackground)
      .catch((err) => {
        _removeBgPromise = null;
        throw err;
      });
  }
  return _removeBgPromise;
}


export function isHeicFile(file) {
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

export function isSupportedImageFile(file) {
  if (!file) return false;
  if (file.type && file.type.startsWith("image/")) return true;
  return /\.(png|jpe?g|webp|heic|heif)$/i.test(file.name || "");
}

export function loadImageElement(src) {
  return new Promise((resolve, reject) => {
    const img = new Image();
    img.onerror = () => reject(new Error("Fichier image invalide."));
    img.onload = () => resolve(img);
    img.src = src;
  });
}

export async function measureDataUrl(dataUrl) {
  const img = await loadImageElement(dataUrl);
  return {
    width: img.naturalWidth || img.width || 1,
    height: img.naturalHeight || img.height || 1,
  };
}

export function encodeTransparentCanvas(canvas) {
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

export async function fileToScaledDataUrl(file, maxDim = 1200) {
  let blob = file;
  let mime = (file.type || "").toLowerCase();

  if (isHeicFile(file)) {
    const convertHeic = await loadHeicConverter();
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
    if (!isHeicFile(file)) {
      try {
        const convertHeic = await loadHeicConverter();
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
    /\.(png|webp)$/i.test(file.name || "");

  if (isAlphaFormat) {
    return encodeTransparentCanvas(canvas);
  }

  return canvas.toDataURL("image/jpeg", 0.88);
}

export async function scaleDataUrlForAi(dataUrl, maxDim = 1024) {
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
export async function cleanCutoutAlpha(rawDataUrl, threshold = 130) {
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

export function blobToDataUrl(blob) {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onerror = () => reject(new Error("Erreur lors de la conversion du PNG détouré."));
    reader.onload = () => resolve(reader.result);
    reader.readAsDataURL(blob);
  });
}

export function dataUrlToBlob(dataUrl) {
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

let _embeddedFontsCssPromise = null;

async function fetchFontDataUrl(url) {
  const res = await fetch(url, { credentials: "same-origin" });
  if (!res.ok) {
    throw new Error(`HTTP ${res.status} for ${url}`);
  }
  const blob = await res.blob();
  const dataUrl = await blobToDataUrl(blob);
  return dataUrl.replace(/^data:[^;]+;base64,/, "data:font/ttf;base64,");
}

export function loadEmbeddedFontsCss() {
  if (!_embeddedFontsCssPromise) {
    _embeddedFontsCssPromise = Promise.all([
      fetchFontDataUrl("/fonts/Jost-Bold.ttf"),
      fetchFontDataUrl("/fonts/Jost-Black.ttf"),
    ])
      .then(
        ([boldUrl, blackUrl]) =>
          `@font-face { font-family: "StickerFuturaBlack"; src: url("${boldUrl}") format("truetype"); font-weight: 700; font-style: normal; }` +
          `@font-face { font-family: "StickerFuturaBlack"; src: url("${blackUrl}") format("truetype"); font-weight: 900; font-style: normal; }`
      )
      .catch(() => {
        _embeddedFontsCssPromise = null;
        return "";
      });
  }
  return _embeddedFontsCssPromise;
}

export async function exportSvgToPngBlob(svgEl, sizePx = 2000) {
  if (!svgEl) {
    throw new Error("Aperçu SVG introuvable.");
  }

  const clone = svgEl.cloneNode(true);
  clone.removeAttribute("class");
  clone.setAttribute("xmlns", "http://www.w3.org/2000/svg");
  clone.setAttribute("xmlns:xlink", "http://www.w3.org/1999/xlink");
  clone.setAttribute("width", String(sizePx));
  clone.setAttribute("height", String(sizePx));
  clone.setAttribute("viewBox", "0 0 1000 1000");

  const fontsCss = await loadEmbeddedFontsCss();
  if (fontsCss) {
    let defs = clone.querySelector("defs");
    if (!defs) {
      defs = document.createElementNS("http://www.w3.org/2000/svg", "defs");
      clone.insertBefore(defs, clone.firstChild);
    }
    const styleEl = document.createElementNS("http://www.w3.org/2000/svg", "style");
    styleEl.textContent = fontsCss;
    defs.insertBefore(styleEl, defs.firstChild);
  }

  const serialized = new XMLSerializer().serializeToString(clone);
  const svgBlob = new Blob([serialized], { type: "image/svg+xml;charset=utf-8" });
  const svgUrl = URL.createObjectURL(svgBlob);

  try {
    const img = await loadImageElement(svgUrl);
    const canvas = document.createElement("canvas");
    canvas.width = sizePx;
    canvas.height = sizePx;
    const ctx = canvas.getContext("2d");
    if (!ctx) {
      throw new Error("Canvas non supporté.");
    }
    ctx.drawImage(img, 0, 0, sizePx, sizePx);

    const pngBlob = await new Promise((resolve, reject) => {
      canvas.toBlob((blob) => {
        if (blob) {
          resolve(blob);
        } else {
          reject(new Error("Échec de génération du PNG."));
        }
      }, "image/png");
    });

    return pngBlob;
  } finally {
    URL.revokeObjectURL(svgUrl);
  }
}

