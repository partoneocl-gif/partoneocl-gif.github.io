// Swap – service worker du « Lien Swap » : écrit le fichier reçu en direct
// dans les téléchargements du navigateur, sans le garder en mémoire.
const streams = new Map();

self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (e) => e.waitUntil(self.clients.claim()));

self.addEventListener('message', (e) => {
  const d = e.data || {};
  if (d.type !== 'swap-stream') return;
  const port = e.ports[0];
  let ctrl;
  const stream = new ReadableStream({
    start(c) { ctrl = c; },
    cancel() { port.postMessage({ type: 'cancel' }); },
  });
  port.onmessage = (m) => {
    const x = m.data || {};
    if (x.type === 'chunk') ctrl.enqueue(new Uint8Array(x.buf));
    else if (x.type === 'end') ctrl.close();
    else if (x.type === 'abort') ctrl.error(new Error('annulé'));
  };
  streams.set(d.id, { stream, name: d.name, size: d.size });
  port.postMessage({ type: 'ready' });
});

self.addEventListener('fetch', (e) => {
  const url = new URL(e.request.url);
  const m = url.pathname.match(/\/swap-dl\/([A-Za-z0-9_-]+)/);
  if (!m) return;
  const s = streams.get(m[1]);
  if (!s) return;
  streams.delete(m[1]);
  const headers = {
    'Content-Type': 'application/octet-stream',
    'Content-Disposition': "attachment; filename*=UTF-8''" + encodeURIComponent(s.name),
  };
  if (s.size > 0) headers['Content-Length'] = String(s.size);
  e.respondWith(new Response(s.stream, { headers }));
});
