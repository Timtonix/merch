const CACHE_NAME = "sticker-shop-assets-v1";

function isCacheableRequest(url) {
  if (url.origin === self.location.origin) {
    if (url.pathname.startsWith("/fonts/")) return true;
    if (
      url.pathname.startsWith("/assets/js/") &&
      !/^\/assets\/js\/app(?:-[A-Za-z0-9_-]+)?\.js$/.test(url.pathname)
    ) {
      return true;
    }
    return false;
  }

  return (
    url.hostname.endsWith("staticimgly.com") ||
    url.hostname.endsWith("img.ly")
  );
}

self.addEventListener("install", (event) => {
  event.waitUntil(
    caches
      .open(CACHE_NAME)
      .then((cache) =>
        cache.addAll(["/fonts/Jost-Bold.ttf", "/fonts/Jost-Black.ttf"]).catch(() => {})
      )
      .then(() => self.skipWaiting())
  );
});

self.addEventListener("activate", (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) =>
        Promise.all(keys.filter((k) => k !== CACHE_NAME).map((k) => caches.delete(k)))
      )
      .then(() => self.clients.claim())
  );
});

self.addEventListener("fetch", (event) => {
  if (event.request.method !== "GET") return;

  let url;
  try {
    url = new URL(event.request.url);
  } catch (_e) {
    return;
  }

  if (!isCacheableRequest(url)) return;

  event.respondWith(
    caches.open(CACHE_NAME).then((cache) =>
      cache.match(event.request).then((cached) => {
        if (cached) return cached;

        return fetch(event.request).then((response) => {
          if (response && response.ok) {
            cache.put(event.request, response.clone()).catch(() => {});
          }
          return response;
        });
      })
    )
  );
});
