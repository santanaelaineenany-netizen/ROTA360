// ROTA360 — service worker v2
// - Página e config: rede primeiro (pega atualizações), cache se estiver offline.
// - Biblioteca do Supabase (CDN): cache primeiro.
// - Chamadas à API do Supabase NUNCA passam pelo cache (dados sempre atuais).
const CACHE = 'rota360-shell-v2';
const FILES = ['./', './index.html', './manifest.webmanifest'];
const CDN = 'https://cdn.jsdelivr.net/';

self.addEventListener('install', e => {
  self.skipWaiting();
  e.waitUntil(caches.open(CACHE).then(c => c.addAll(FILES)));
});

self.addEventListener('activate', e => e.waitUntil(
  caches.keys()
    .then(keys => Promise.all(keys.filter(k => k !== CACHE).map(k => caches.delete(k))))
    .then(() => self.clients.claim())
));

function saveCopy(req, res) {
  if (res && (res.ok || res.type === 'opaque')) {
    const copy = res.clone();
    caches.open(CACHE).then(c => c.put(req, copy));
  }
  return res;
}

self.addEventListener('fetch', e => {
  const req = e.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);

  if (req.url.startsWith(CDN)) {
    e.respondWith(caches.match(req).then(hit => hit || fetch(req).then(r => saveCopy(req, r))));
    return;
  }
  if (url.origin !== self.location.origin) return; // Supabase e demais: direto na rede

  e.respondWith(
    fetch(req)
      .then(r => saveCopy(req, r))
      .catch(() => caches.match(req).then(hit => hit || caches.match('./index.html')))
  );
});
