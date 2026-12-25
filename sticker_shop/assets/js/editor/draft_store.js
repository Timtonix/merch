export const BOLDNESS_LABELS = [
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
export const RAINBOW_PALETTE = [
  "#fc3030",
  "#fc741c",
  "#fcdc58",
  "#00bc60",
  "#38b4fc",
  "#0048ac",
  "#fc64c4",
  "#8c50fc",
];

export function customPriceCents(mm) {
  const clamped = Math.max(20, Math.min(190, Math.round(mm)));
  const areaCm2 = (clamped * clamped) / 100.0;
  const raw = areaCm2 * 0.5;
  const rounded = Math.round(raw / 5.0) * 5;
  const floor = clamped <= 40 ? 15 : 20;
  return Math.max(floor, Math.min(250, rounded));
}

export function formatCmDim(mm) {
  const rounded = Math.round(mm);
  if (rounded % 10 === 0) return String(Math.floor(rounded / 10));
  return `${Math.floor(rounded / 10)},${rounded % 10}`;
}

export const DROP_DIRECTIONS = {
  ne: [1, -1],
  se: [1, 1],
  sw: [-1, 1],
  nw: [-1, -1],
};

export const TOKEN_STORAGE_KEY = "sticker_shop:my_custom_tokens";


export const DraftStore = {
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

export function defaultEditorState() {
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
    fitMode: "cover",
    originalWidth: null,
    originalHeight: null,
    cutoutWidth: null,
    cutoutHeight: null,
    originalDataUrl: null,
    rawCutoutDataUrl: null,
    cutoutDataUrl: null,
    format: "standard_6x6",
    customSizeMm: 80,
    quantity: 1,
    busyBgRemoval: false,
    busyUpload: false,
    busyDownload: false,
    submitting: false,
    offline: typeof navigator !== "undefined" ? !navigator.onLine : false,
    socketDisconnected: false,
  };
}

export const FORMAT_PRICES_CENTS = {
  small_4x4: 15,
  standard_6x6: 20,
  medium_10x10: 50,
  large_14x14: 100,
  poster_a4: 250,
};

export function formatEuros(cents) {
  const euros = Math.floor(cents / 100);
  const rem = String(cents % 100).padStart(2, "0");
  return `${euros},${rem} €`;
}

export function clamp(val, min, max) {
  return Math.max(min, Math.min(max, val));
}

export const CART_STORAGE_KEY = "sticker_shop:cart_v1";
