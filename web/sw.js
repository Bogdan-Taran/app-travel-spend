// TravelSpend shell cache. API requests always go to the network.
const VERSION = '__BUILD_VERSION__';
const CACHE = 'travelspend-shell-' + VERSION;
self.addEventListener('install', event => event.waitUntil((async () => {
  const manifest = await (await fetch(new URL('offline-manifest.json', self.registration.scope), {cache:'no-store'})).json();
  const cache = await caches.open(CACHE);
  const files = manifest.files.filter(file => !file.split('/').some(part => part.startsWith('.')));
  await cache.addAll(files.map(file => new URL(file, self.registration.scope).href));
  await self.skipWaiting();
})()));
self.addEventListener('activate', event => event.waitUntil((async () => {
  for (const key of await caches.keys()) if(key.startsWith('travelspend-shell-') && key !== CACHE) await caches.delete(key);
  await self.clients.claim();
})()));
self.addEventListener('fetch', event => {
  const url = new URL(event.request.url);
  const scope = new URL(self.registration.scope);
  if(event.request.method !== 'GET' || url.origin !== scope.origin || url.pathname.startsWith('/api/')) return;
  event.respondWith((async () => {
    const cache = await caches.open(CACHE);
    const key = event.request.mode === 'navigate' ? new URL('index.html',self.registration.scope) : event.request;
    return (await cache.match(key)) || fetch(event.request);
  })());
});
