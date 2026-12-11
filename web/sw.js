/* DQ Staff service worker (WP-17; TRD 19 §4.3, 13 POS-OFF-001).
 *
 * This file is a TEMPLATE. `flutter build web` copies it to build/web/sw.js,
 * then `node tool/build_sw.mjs` injects the content-hashed precache list and
 * the version. Without that step the list is empty and the worker caches
 * nothing (it never breaks the app).
 *
 * Rules:
 *  - The app shell (every file in the precache list) is served from the cache
 *    of the ACTIVE worker version, so index.html, flutter_bootstrap.js,
 *    main.dart.js and CanvasKit always match each other. Online and offline,
 *    the app opens the same way.
 *  - Each precached file is checked against its sha256 at install; a stale or
 *    broken CDN copy fails the install, and the old version keeps running.
 *  - A new version waits. It takes over only when every window is closed, or
 *    when the app asks (dqPwa.applyUpdate(), which the app allows only when no
 *    bill is open). Nothing reloads by itself.
 *  - Static library files from Google CDNs (the Firebase JS SDK, fonts) are
 *    cached on first use, so the app can start offline.
 *  - NEVER cached or intercepted: non-GET requests, /graphql, /webhooks,
 *    Firebase / Google API calls, Razorpay, and any other origin.
 */
'use strict';

const DQ_VERSION = '__DQ_VERSION__';
const DQ_PRECACHE = /* __DQ_PRECACHE__ */ [];

const SHELL_PREFIX = 'dq-shell-';
const SHELL_CACHE = SHELL_PREFIX + DQ_VERSION;
const RUNTIME_CACHE = 'dq-runtime-v1';
// Caches the stock Flutter service worker used before WP-17.
const LEGACY_CACHES = ['flutter-app-cache', 'flutter-temp-cache', 'flutter-app-manifest'];

// Versioned, immutable library files that the app needs to start.
// Fetched and cached with CORS (both hosts allow it): a CORS copy can answer
// both module imports (CORS: the Firebase SDK is loaded as ES modules) and
// plain script tags, while an opaque no-cors copy would break module imports.
const RUNTIME_RULES = [
  { origin: 'https://www.gstatic.com', pathPrefix: '/firebasejs/', mode: 'cors' },
  { origin: 'https://fonts.gstatic.com', pathPrefix: '/s/', mode: 'cors' },
];

// Belt and braces: whatever the rules above say, these are never cached.
const NEVER_CACHE = [
  /\/graphql(\/|\?|$)/,
  /\/webhooks(\/|\?|$)/,
  /razorpay/i,
  /\/\/[^/]*googleapis\.com\//,
  /\/\/[^/]*firebaseio\.com\//,
  /\/\/[^/]*firebaseapp\.com\//,
  /\/\/[^/]*cloudfunctions\.net\//,
  /\/\/[^/]*google-analytics\.com\//,
];

/**
 * Decide what to do with a request. Pure, so tests can call it.
 * @param {{url: string, method: string, mode: string}} req
 * @param {string} scope       the registration scope, e.g. "https://staff.dqstore.in/"
 * @param {Set<string>} shell  absolute URLs of the precached files
 * @returns {{kind: 'pass'} | {kind: 'shell', key: string} | {kind: 'runtime', mode: string}}
 */
function dqRoute(req, scope, shell) {
  if (req.method !== 'GET') return { kind: 'pass' };
  const href = req.url;
  if (NEVER_CACHE.some((re) => re.test(href))) return { kind: 'pass' };
  const url = new URL(href);
  const scopeUrl = new URL(scope);

  if (url.origin === scopeUrl.origin) {
    if (!url.pathname.startsWith(scopeUrl.pathname)) return { kind: 'pass' };
    // Path-URL strategy: every page of the app is index.html.
    if (req.mode === 'navigate') {
      const index = new URL('index.html', scopeUrl).href;
      return shell.has(index) ? { kind: 'shell', key: index } : { kind: 'pass' };
    }
    const bare = url.origin + url.pathname;
    return shell.has(bare) ? { kind: 'shell', key: bare } : { kind: 'pass' };
  }

  const rule = RUNTIME_RULES.find((r) => url.origin === r.origin && url.pathname.startsWith(r.pathPrefix));
  return rule ? { kind: 'runtime', mode: rule.mode } : { kind: 'pass' };
}

async function sha256Hex(buffer) {
  const digest = await crypto.subtle.digest('SHA-256', buffer);
  return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, '0')).join('');
}

function shellUrls() {
  return new Set(DQ_PRECACHE.map((e) => new URL(e.url, self.registration.scope).href));
}

async function precacheAll() {
  const cache = await caches.open(SHELL_CACHE);
  const queue = DQ_PRECACHE.slice();
  async function worker() {
    for (let entry = queue.shift(); entry; entry = queue.shift()) {
      const url = new URL(entry.url, self.registration.scope).href;
      // 'reload' skips the HTTP cache, so an old copy can never be precached.
      const res = await fetch(new Request(url, { cache: 'reload', credentials: 'same-origin' }));
      if (!res.ok) throw new Error(`precache ${entry.url}: HTTP ${res.status}`);
      const body = await res.clone().arrayBuffer();
      const hash = await sha256Hex(body);
      if (hash !== entry.hash) throw new Error(`precache ${entry.url}: content hash mismatch`);
      await cache.put(url, res);
    }
  }
  await Promise.all([worker(), worker(), worker(), worker()]);
}

self.addEventListener('install', (event) => {
  if (DQ_PRECACHE.length === 0) return; // template not built: cache nothing
  event.waitUntil(precacheAll().catch(async (err) => {
    await caches.delete(SHELL_CACHE);
    throw err; // install fails; the current version stays in charge
  }));
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    const names = await caches.keys();
    await Promise.all(names
      .filter((n) => (n.startsWith(SHELL_PREFIX) && n !== SHELL_CACHE) || LEGACY_CACHES.includes(n))
      .map((n) => caches.delete(n)));
    await self.clients.claim();
  })());
});

async function fromShell(key, request) {
  const cache = await caches.open(SHELL_CACHE);
  const hit = await cache.match(key);
  return hit || fetch(request);
}

async function fromRuntime(request) {
  const cache = await caches.open(RUNTIME_CACHE);
  const hit = await cache.match(request.url);
  if (hit) return hit;
  const res = await fetch(request);
  // Only full (CORS / basic) answers are kept: an opaque copy cannot answer
  // a CORS request later.
  if (res.ok) await cache.put(request.url, res.clone());
  return res;
}

async function warm(urls) {
  const cache = await caches.open(RUNTIME_CACHE);
  const shell = shellUrls();
  for (const url of urls) {
    const route = dqRoute({ url, method: 'GET', mode: 'no-cors' }, self.registration.scope, shell);
    if (route.kind !== 'runtime' || (await cache.match(url))) continue;
    try {
      const res = await fetch(url, { mode: route.mode, credentials: 'omit' });
      if (res.ok) await cache.put(url, res);
    } catch (_) { /* offline: try again next time */ }
  }
}

self.addEventListener('fetch', (event) => {
  if (DQ_PRECACHE.length === 0) return;
  const req = event.request;
  const route = dqRoute({ url: req.url, method: req.method, mode: req.mode }, self.registration.scope, shellUrls());
  if (route.kind === 'shell') event.respondWith(fromShell(route.key, req));
  else if (route.kind === 'runtime') event.respondWith(fromRuntime(req));
  // 'pass': no respondWith, so the browser handles it as if there were no worker.
});

self.addEventListener('message', (event) => {
  const data = event.data || {};
  if (data.type === 'SKIP_WAITING') self.skipWaiting();
  else if (data.type === 'WARM' && Array.isArray(data.urls)) event.waitUntil(warm(data.urls));
  else if (data.type === 'VERSION' && event.ports && event.ports[0]) event.ports[0].postMessage(DQ_VERSION);
});

// For tests (tool/build_sw.mjs tests load this file in a sandbox).
self.dqRoute = dqRoute;
