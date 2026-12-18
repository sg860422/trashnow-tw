const CACHE_NAME = "trashnow-pwa-v3";
const SHELL_ASSETS = [
  "./",
  "./index.html",
  "./styles.css",
  "./engine.js",
  "./app.js",
  "./icon.svg",
  "./manifest.webmanifest",
  "./holidays.json",
  "./recycle_items.json",
];

self.addEventListener("install", (event) => {
  event.waitUntil(
    caches.open(CACHE_NAME).then((cache) => cache.addAll(SHELL_ASSETS)).catch(() => {})
  );
  self.skipWaiting();
});

self.addEventListener("activate", (event) => {
  event.waitUntil(
    caches.keys().then((keys) =>
      Promise.all(keys.filter((k) => k !== CACHE_NAME).map((k) => caches.delete(k)))
    )
  );
  self.clients.claim();
});

self.addEventListener("fetch", (event) => {
  const req = event.request;
  if (req.method !== "GET") return;
  // Network-first for live data & stops, cache fallback for offline resilience
  event.respondWith(
    fetch(req)
      .then((resp) => {
        if (resp.ok && req.url.startsWith(self.location.origin)) {
          const clone = resp.clone();
          caches.open(CACHE_NAME).then((cache) => cache.put(req, clone));
        }
        return resp;
      })
      .catch(() => caches.match(req))
  );
});
