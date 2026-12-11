#!/usr/bin/env node
// Builds the DQ Staff service worker after `flutter build web` (WP-17).
//
//   node tool/build_sw.mjs [--dir build/web]
//
// 1. Lists every file the app shell needs in build/web with its sha256.
// 2. Injects that list and a version (hash of the list) into build/web/sw.js,
//    which `flutter build web` copied from the web/sw.js template.
// 3. Writes build/web/precache_manifest.json (for checks and support).
// 4. Replaces Flutter's flutter_service_worker.js with a stub that removes
//    itself, so installs from before WP-17 move to sw.js.
// Fails (exit 1) when the build does not look like a WP-17 build.
//
// Node 18+, no npm dependencies.

import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync, readdirSync, statSync, existsSync } from 'node:fs';
import { join, relative, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

/** Never precached: build metadata, server config, debug symbols, unused renderers. */
export const EXCLUDE = [
  /^sw\.js$/,
  /^flutter_service_worker\.js$/,
  /^precache_manifest\.json$/,
  /^_headers$/,
  /^_redirects$/,
  /^\.last_build_id$/,
  /\.symbols$/,
  /\.map$/,
  /^assets\/NOTICES$/,
  // dart2js builds use CanvasKit; skwasm is only for --wasm builds.
  /^canvaskit\/skwasm/,
];

/** Files a working offline shell cannot do without. */
export const REQUIRED = [
  'index.html',
  'flutter_bootstrap.js',
  'main.dart.js',
  'manifest.json',
  'canvaskit/canvaskit.js',
  'canvaskit/canvaskit.wasm',
  'canvaskit/chromium/canvaskit.js',
  'canvaskit/chromium/canvaskit.wasm',
];

const PRECACHE_MARK = '/* __DQ_PRECACHE__ */ []';
const VERSION_MARK = '__DQ_VERSION__';

export const LEGACY_SW_STUB = `// Replaced by sw.js (WP-17). Any browser still running the old Flutter
// service worker installs this, clears the old caches and unregisters it.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    for (const name of ['flutter-app-cache', 'flutter-temp-cache', 'flutter-app-manifest']) {
      await caches.delete(name);
    }
    await self.registration.unregister();
  })());
});
`;

function walk(dir) {
  const out = [];
  for (const name of readdirSync(dir)) {
    const p = join(dir, name);
    if (statSync(p).isDirectory()) out.push(...walk(p));
    else out.push(p);
  }
  return out;
}

const sha256 = (buf) => createHash('sha256').update(buf).digest('hex');

/** The precache list for a build directory: [{url, hash, bytes}], sorted by url. */
export function precacheList(dir) {
  return walk(dir)
    .map((p) => relative(dir, p).split(sep).join('/'))
    .filter((url) => !EXCLUDE.some((re) => re.test(url)))
    .sort()
    .map((url) => {
      const buf = readFileSync(join(dir, url));
      return { url, hash: sha256(buf), bytes: buf.length };
    });
}

/** Checks a build directory; returns a list of problems (empty = fine). */
export function checkBuild(dir, list) {
  const problems = [];
  const urls = new Set(list.map((e) => e.url));
  for (const f of REQUIRED) if (!urls.has(f)) problems.push(`missing ${f}`);
  const swPath = join(dir, 'sw.js');
  if (!existsSync(swPath)) problems.push('missing sw.js: is web/sw.js in the app?');
  else if (!readFileSync(swPath, 'utf8').includes(PRECACHE_MARK)) {
    problems.push('sw.js has no precache marker: already built, or not the web/sw.js template');
  }
  const bootPath = join(dir, 'flutter_bootstrap.js');
  if (existsSync(bootPath)) {
    const boot = readFileSync(bootPath, 'utf8');
    // The default template calls load({serviceWorkerSettings: {serviceWorkerVersion: …}}).
    // (flutter.js itself, inlined above it, mentions both names: not a match.)
    if (/serviceWorkerSettings\s*:\s*\{\s*serviceWorkerVersion/.test(boot)) problems.push('flutter_bootstrap.js still registers Flutter\'s service worker (web/flutter_bootstrap.js not used?)');
    if (!boot.includes('canvasKitBaseUrl')) problems.push('flutter_bootstrap.js does not load CanvasKit locally');
  }
  const indexPath = join(dir, 'index.html');
  if (existsSync(indexPath) && !readFileSync(indexPath, 'utf8').includes("register('sw.js'")) {
    problems.push('index.html does not register sw.js');
  }
  return problems;
}

/** Fills the template text. */
export function renderServiceWorker(template, list) {
  const entries = list.map(({ url, hash }) => ({ url, hash }));
  const version = sha256(JSON.stringify(entries)).slice(0, 16);
  const text = template
    .replace(PRECACHE_MARK, JSON.stringify(entries))
    .replace(`'${VERSION_MARK}'`, `'${version}'`);
  return { text, version };
}

export function buildServiceWorker(dir) {
  const list = precacheList(dir);
  const problems = checkBuild(dir, list);
  if (problems.length) throw new Error(`build_sw: ${dir} is not a WP-17 web build:\n  - ${problems.join('\n  - ')}`);
  const swPath = join(dir, 'sw.js');
  const { text, version } = renderServiceWorker(readFileSync(swPath, 'utf8'), list);
  writeFileSync(swPath, text);
  writeFileSync(join(dir, 'precache_manifest.json'), `${JSON.stringify({ version, files: list }, null, 1)}\n`);
  writeFileSync(join(dir, 'flutter_service_worker.js'), LEGACY_SW_STUB);
  const bytes = list.reduce((a, e) => a + e.bytes, 0);
  return { version, files: list.length, bytes };
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  const i = process.argv.indexOf('--dir');
  const dir = i > 0 ? process.argv[i + 1] : 'build/web';
  try {
    const r = buildServiceWorker(dir);
    console.log(`build_sw: sw.js version ${r.version}, ${r.files} files, ${(r.bytes / 1048576).toFixed(1)} MiB precached`);
  } catch (e) {
    console.error(e.message);
    process.exit(1);
  }
}
