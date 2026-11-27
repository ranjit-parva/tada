// Renders Tada's app icon (tool/icon/tada.svg) to the PNGs the app uses, in headless Chrome
// over the DevTools protocol (no window opens). Plain Node, no packages:
//
//   node tool/icon/render.mjs
//
// Writes web/favicon.png (64 px), web/icons/Icon-192.png and Icon-512.png (the squircle on
// transparent), Icon-maskable-192.png and Icon-maskable-512.png (full-bleed Lemon, the art in
// the safe zone), and tool/icon/tada-mac-1024.png (Apple's grid: an 824 px tile with a soft
// shadow), from which tool/mac.sh makes Tada.app's .icns with sips and iconutil.
//
// Android (android/app/src/main/res/mipmap-*): the adaptive icon's two layers at every density,
// ic_launcher_foreground.png (the art at 2/3, so the squircle's art fills the 72 dp the launcher
// shows and stays inside its 66 dp safe circle) and ic_launcher_background.png (Lemon), which
// mipmap-anydpi-v26/ic_launcher.xml stacks, plus ic_launcher.png (the squircle) for Android 7.
// `node tool/icon/render.mjs android` renders only those.
import { spawn } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { setTimeout as sleep } from 'node:timers/promises';

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, '..', '..');
const svg = readFileSync(join(here, 'tada.svg'), 'utf8');
const tile = svg.match(/<g id="tile">[\s\S]*?<\/g>/)[0];
const art = svg.match(/<g id="art">[\s\S]*?\n {2}<\/g>/)[0];
const squircle = tile.match(/d="([^"]+)"/)[1];

const variants = {
  full: svg,
  // Launchers crop maskable icons to their own shape: fill the square, keep the art inside the
  // central 80% circle.
  maskable: svg
    .replace(tile, '<rect width="1024" height="1024" fill="url(#lemon)"/>')
    .replace(art, `<g transform="translate(512 512) scale(0.8) translate(-512 -512)">${art}</g>`),
  // macOS icons sit on an 824 px tile in a 1024 canvas, with a soft shadow below.
  mac: svg
    .replace('</defs>', `<filter id="tileShadow" x="-20%" y="-20%" width="140%" height="140%">
      <feGaussianBlur stdDeviation="14"/></filter></defs>`)
    .replace(tile, '')
    .replace(art, `<g transform="translate(100 100) scale(0.8046875)">
      <path d="${squircle}" fill="#000" opacity="0.28" transform="translate(0 14)"
        filter="url(#tileShadow)"/>${tile}${art}</g>`),
  // Android's adaptive icon: a 108 dp square per layer, of which launchers show the middle 72 dp
  // (cut to their own shape) and may move the rest for effects.
  androidForeground: svg
    .replace(tile, '')
    .replace(art, `<g transform="translate(512 512) scale(${2 / 3}) translate(-512 -512)">${art}</g>`),
  androidBackground: svg
    .replace(tile, '<rect width="1024" height="1024" fill="url(#lemon)"/>')
    .replace(art, ''),
};

const outputs = [
  ['full', 64, 'web/favicon.png'],
  ['full', 192, 'web/icons/Icon-192.png'],
  ['full', 512, 'web/icons/Icon-512.png'],
  ['maskable', 192, 'web/icons/Icon-maskable-192.png'],
  ['maskable', 512, 'web/icons/Icon-maskable-512.png'],
  ['mac', 1024, 'tool/icon/tada-mac-1024.png'],
];
const densities = { mdpi: 1, hdpi: 1.5, xhdpi: 2, xxhdpi: 3, xxxhdpi: 4 };
for (const [density, scale] of Object.entries(densities)) {
  const res = `android/app/src/main/res/mipmap-${density}`;
  outputs.push(
    ['full', 48 * scale, `${res}/ic_launcher.png`],
    ['androidForeground', 108 * scale, `${res}/ic_launcher_foreground.png`],
    ['androidBackground', 108 * scale, `${res}/ic_launcher_background.png`],
  );
}
const only = process.argv[2];
const wanted = only ? outputs.filter(([, , file]) => file.startsWith(`${only}/`)) : outputs;

const chromePath =
  process.env.CHROME ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const profile = mkdtempSync(join(root, '.dart_tool', 'icon-profile-'));
const chrome = spawn(
  chromePath,
  [
    '--headless=new',
    '--remote-debugging-pipe',
    `--user-data-dir=${profile}`,
    '--no-first-run',
    '--no-default-browser-check',
    '--use-mock-keychain',
    '--disable-extensions',
    '--force-color-profile=srgb',
    'about:blank',
  ],
  { stdio: ['ignore', 'ignore', 'ignore', 'pipe', 'pipe'] },
);
process.on('exit', () => {
  try { chrome.kill('SIGKILL'); } catch {}
  rmSync(profile, { recursive: true, force: true, maxRetries: 10, retryDelay: 100 });
});

const pending = new Map();
let nextId = 1;
let buffer = '';
chrome.stdio[4].setEncoding('utf8');
chrome.stdio[4].on('data', (chunk) => {
  buffer += chunk;
  for (let end = buffer.indexOf('\0'); end !== -1; end = buffer.indexOf('\0')) {
    const message = JSON.parse(buffer.slice(0, end));
    buffer = buffer.slice(end + 1);
    const waiter = pending.get(message.id);
    if (!waiter) continue;
    pending.delete(message.id);
    if (message.error) waiter.reject(new Error(`${waiter.method}: ${message.error.message}`));
    else waiter.resolve(message.result);
  }
});
function send(method, params = {}, sessionId) {
  const id = nextId++;
  chrome.stdio[3].write(`${JSON.stringify({ id, method, params, sessionId })}\0`);
  return new Promise((resolve, reject) => pending.set(id, { method, resolve, reject }));
}

const { targetId } = await send('Target.createTarget', { url: 'about:blank' });
const { sessionId } = await send('Target.attachToTarget', { targetId, flatten: true });
const page = (method, params) => send(method, params, sessionId);
await page('Page.enable');
await page('Emulation.setDefaultBackgroundColorOverride', { color: { r: 0, g: 0, b: 0, a: 0 } });

for (const [variant, size, file] of wanted) {
  await page('Emulation.setDeviceMetricsOverride', {
    width: size, height: size, deviceScaleFactor: 1, mobile: false,
  });
  const html = `<!doctype html><html><head><style>
    html,body{margin:0;background:transparent}
    svg{display:block;width:${size}px;height:${size}px}
  </style></head><body>${variants[variant]}</body></html>`;
  const { frameId } = await page('Page.getFrameTree').then((t) => ({ frameId: t.frameTree.frame.id }));
  await page('Page.setDocumentContent', { frameId, html });
  await sleep(150);
  const { data } = await page('Page.captureScreenshot', { format: 'png' });
  writeFileSync(join(root, file), Buffer.from(data, 'base64'));
  console.log(`icon: wrote ${file} (${size} px, ${variant})`);
}
await send('Browser.close').catch(() => {});
process.exit(0);
