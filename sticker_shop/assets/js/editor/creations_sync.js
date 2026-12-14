import { TOKEN_STORAGE_KEY, CART_STORAGE_KEY } from "./draft_store";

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

    try {
      const rawCart = localStorage.getItem(CART_STORAGE_KEY);
      if (rawCart) {
        const parsedCart = JSON.parse(rawCart);
        if (
          parsedCart &&
          Array.isArray(parsedCart.items) &&
          (parsedCart.items.length > 0 || parsedCart.promo_code)
        ) {
          this.pushEvent("restore_cart", {
            items: parsedCart.items,
            promo_code: parsedCart.promo_code || null,
          });
        }
      }
    } catch (_e) {
      // Ignore malformed storage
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

    this.handleEvent("cart_updated", ({ items, promo_code }) => {
      try {
        if (Array.isArray(items) && items.length > 0) {
          localStorage.setItem(
            CART_STORAGE_KEY,
            JSON.stringify({ items, promo_code: promo_code || null })
          );
        } else {
          localStorage.removeItem(CART_STORAGE_KEY);
        }
      } catch (_e) {
        // Ignore storage quota errors cleanly
      }
    });
  },
};

