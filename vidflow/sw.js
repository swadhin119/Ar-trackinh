/* VidFlow service worker: app shell offline, bundled media cached on first play */
const VERSION = 'vidflow-v1';
const SHELL = ['./', 'index.html', 'css/app.css', 'js/data.js', 'js/store.js', 'js/icons.js', 'js/player.js', 'js/app.js',
  'manifest.webmanifest', 'icon.svg', 'icon-192.png', 'icon-512.png',
  'media/fractal.jpg', 'media/life.jpg', 'media/gradients.jpg', 'media/rule110.jpg',
  'media/short-zoom.jpg', 'media/short-vibes.jpg', 'media/short-life.jpg'];

self.addEventListener('install', e => {
  e.waitUntil(caches.open(VERSION).then(c => c.addAll(SHELL)).then(() => self.skipWaiting()));
});
self.addEventListener('activate', e => {
  e.waitUntil(caches.keys().then(keys => Promise.all(keys.filter(k => k !== VERSION).map(k => caches.delete(k)))).then(() => self.clients.claim()));
});
self.addEventListener('fetch', e => {
  const req = e.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  if (url.origin !== location.origin) return;              // remote videos/images: browser handles them
  if (req.headers.has('range')) return;                     // let the browser stream video ranges natively
  if (url.pathname.endsWith('.mp4')) return;
  // stale-while-revalidate for the app shell
  e.respondWith(caches.open(VERSION).then(async cache => {
    const hit = await cache.match(req, { ignoreSearch: true });
    const net = fetch(req).then(res => { if (res.ok) cache.put(req, res.clone()); return res; }).catch(() => hit);
    return hit || net;
  }));
});
