// node --test test/pos/   (WP-17: service worker build + routing rules)
import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, mkdirSync, writeFileSync, readFileSync, copyFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import vm from 'node:vm';
import { createHash } from 'node:crypto';
import { buildServiceWorker, precacheList, REQUIRED } from '../../tool/build_sw.mjs';

const root = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const template = readFileSync(join(root, 'web', 'sw.js'), 'utf8');

/** Loads a sw.js text in a sandbox and returns its routing function. */
function loadRoute(text) {
  const self = { addEventListener() {}, registration: { scope: 'https://staff.dqstore.in/' } };
  vm.runInNewContext(text, { self, URL, console });
  // Objects made in the sandbox have its own Object prototype: copy them out.
  return (...args) => JSON.parse(JSON.stringify(self.dqRoute(...args)));
}

/** A fake build/web with the files a WP-17 build has. */
function fakeBuild() {
  const dir = mkdtempSync(join(tmpdir(), 'dq-sw-'));
  const put = (p, text) => {
    mkdirSync(dirname(join(dir, p)), { recursive: true });
    writeFileSync(join(dir, p), text);
  };
  for (const f of REQUIRED) put(f, `content of ${f}`);
  put('index.html', "<script>navigator.serviceWorker.register('sw.js', {})</script>");
  // Like a real build: the inlined flutter.js mentions serviceWorkerSettings / serviceWorkerVersion.
  put('flutter_bootstrap.js', "async load({serviceWorkerSettings:e}){e.serviceWorkerVersion}\n_flutter.loader.load({config:{canvasKitBaseUrl:'canvaskit/'}})");
  put('assets/AssetManifest.bin.json', '{}');
  put('assets/NOTICES', 'licences');
  put('canvaskit/skwasm.wasm', 'x');
  put('canvaskit/canvaskit.js.symbols', 'x');
  put('_headers', 'x');
  put('_redirects', 'x');
  put('.last_build_id', 'x');
  put('flutter_service_worker.js', 'old');
  copyFileSync(join(root, 'web', 'sw.js'), join(dir, 'sw.js'));
  return dir;
}

test('the template is valid JS and caches nothing until built', () => {
  const route = loadRoute(template);
  assert.equal(typeof route, 'function');
  assert.match(template, /const DQ_PRECACHE = \/\* __DQ_PRECACHE__ \*\/ \[\];/);
});

test('precache list: hashes every shell file, skips metadata, symbols, NOTICES, skwasm', () => {
  const dir = fakeBuild();
  const list = precacheList(dir);
  const urls = list.map((e) => e.url);
  for (const f of REQUIRED) assert.ok(urls.includes(f), f);
  assert.ok(urls.includes('assets/AssetManifest.bin.json'));
  for (const f of ['assets/NOTICES', 'canvaskit/skwasm.wasm', 'canvaskit/canvaskit.js.symbols', '_headers', '_redirects', '.last_build_id', 'sw.js', 'flutter_service_worker.js']) {
    assert.ok(!urls.includes(f), `${f} must not be precached`);
  }
  const main = list.find((e) => e.url === 'main.dart.js');
  assert.equal(main.hash, createHash('sha256').update('content of main.dart.js').digest('hex'));
  assert.deepEqual(urls, [...urls].sort());
});

test('build injects the list and a stable version, and stubs the old Flutter worker', () => {
  const dir = fakeBuild();
  const r1 = buildServiceWorker(dir);
  const sw = readFileSync(join(dir, 'sw.js'), 'utf8');
  assert.ok(!sw.includes('__DQ_PRECACHE__'));
  assert.ok(sw.includes(`const DQ_VERSION = '${r1.version}'`));
  assert.ok(sw.includes('"url":"main.dart.js"'));
  const manifest = JSON.parse(readFileSync(join(dir, 'precache_manifest.json'), 'utf8'));
  assert.equal(manifest.version, r1.version);
  assert.match(readFileSync(join(dir, 'flutter_service_worker.js'), 'utf8'), /unregister/);
  // Same content → same version; changed content → new version.
  const dir2 = fakeBuild();
  assert.equal(buildServiceWorker(dir2).version, r1.version);
  const dir3 = fakeBuild();
  writeFileSync(join(dir3, 'main.dart.js'), 'new build');
  assert.notEqual(buildServiceWorker(dir3).version, r1.version);
});

test('refuses a build that is not a WP-17 build', () => {
  const missing = fakeBuild();
  writeFileSync(join(missing, 'flutter_bootstrap.js'), "_flutter.loader.load({\n  serviceWorkerSettings: {\n    serviceWorkerVersion: \"1\"\n  }\n})");
  assert.throws(() => buildServiceWorker(missing), /registers Flutter's service worker/);

  const twice = fakeBuild();
  buildServiceWorker(twice);
  assert.throws(() => buildServiceWorker(twice), /no precache marker/);

  const noReg = fakeBuild();
  writeFileSync(join(noReg, 'index.html'), '<html></html>');
  assert.throws(() => buildServiceWorker(noReg), /does not register sw.js/);
});

test('routing: shell from cache, library CDNs cached, APIs and payments never', () => {
  const dir = fakeBuild();
  buildServiceWorker(dir);
  const route = loadRoute(readFileSync(join(dir, 'sw.js'), 'utf8'));
  const scope = 'https://staff.dqstore.in/';
  const shell = new Set(precacheList(dir).map((e) => new URL(e.url, scope).href));
  const r = (url, mode = 'no-cors', method = 'GET') => route({ url, method, mode }, scope, shell);

  // App shell.
  assert.deepEqual(r('https://staff.dqstore.in/main.dart.js', 'no-cors'), { kind: 'shell', key: 'https://staff.dqstore.in/main.dart.js' });
  assert.deepEqual(r('https://staff.dqstore.in/main.dart.js?v=3'), { kind: 'shell', key: 'https://staff.dqstore.in/main.dart.js' });
  assert.deepEqual(r('https://staff.dqstore.in/canvaskit/chromium/canvaskit.wasm', 'cors').kind, 'shell');
  // Every page of the app (path URLs) opens index.html.
  for (const page of ['https://staff.dqstore.in/', 'https://staff.dqstore.in/orders/123', 'https://staff.dqstore.in/?source=pwa']) {
    assert.deepEqual(r(page, 'navigate'), { kind: 'shell', key: 'https://staff.dqstore.in/index.html' });
  }
  // Same-origin files outside the list go to the network.
  assert.equal(r('https://staff.dqstore.in/version.json?cachebuster=1').kind, 'pass');
  assert.equal(r('https://staff.dqstore.in/assets/NOTICES').kind, 'pass');
  // The online probe always reaches the network.
  assert.equal(r('https://staff.dqstore.in/precache_manifest.json?probe=1').kind, 'pass');

  // Library files.
  assert.deepEqual(r('https://www.gstatic.com/firebasejs/11.9.1/firebase-app.js'), { kind: 'runtime', mode: 'cors' });
  assert.deepEqual(r('https://fonts.gstatic.com/s/roboto/v32/KFOmCnqEu92Fr1Me5Q.ttf', 'cors'), { kind: 'runtime', mode: 'cors' });

  // Never cached.
  const never = [
    'https://api.dqstore.in/graphql',
    'https://dq-backend-uat.onrender.com/graphql?op=x',
    'https://staff.dqstore.in/graphql',
    'https://api.dqstore.in/webhooks/razorpay',
    'https://checkout.razorpay.com/v1/checkout.js',
    'https://api.razorpay.com/v1/payments',
    'https://identitytoolkit.googleapis.com/v1/accounts:lookup',
    'https://securetoken.googleapis.com/v1/token',
    'https://firebaseinstallations.googleapis.com/v1/projects/x',
    'https://fcmregistrations.googleapis.com/v1/x',
    'https://dqueue-716ad.firebaseapp.com/__/auth/handler',
    'https://www.gstatic.com/flutter-canvaskit/abc/canvaskit.wasm',
    'https://www.google-analytics.com/g/collect',
    'https://example.com/anything.js',
  ];
  for (const url of never) assert.equal(r(url).kind, 'pass', url);
  // Non-GET never, even for shell files.
  assert.equal(r('https://staff.dqstore.in/main.dart.js', 'no-cors', 'POST').kind, 'pass');
  // Outside the scope.
  assert.equal(route({ url: 'https://staff.dqstore.in/other/x.js', method: 'GET', mode: 'no-cors' }, 'https://staff.dqstore.in/app/', shell).kind, 'pass');
});
