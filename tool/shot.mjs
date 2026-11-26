// Headless Chrome screenshot of a Flutter web page at an exact phone-sized viewport, driven over
// the DevTools protocol. Run it through tool/shot.sh, which makes and deletes the throwaway
// Chrome profile. Plain Node (no packages): node tool/shot.mjs <profile> <url> <out> <w> <h>
//
// Why not `chrome --screenshot`: Chrome clamps --window-size to at least 500 px wide and takes the
// (invisible) toolbar off the height, so the page would be laid out at about 500x828, not
// 412x915. Emulation.setDeviceMetricsOverride gives the exact viewport, and waiting for Flutter's
// `flutter-first-frame` event replaces guessing with --virtual-time-budget.

import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { setTimeout as sleep } from 'node:timers/promises';

const [profile, url, outArg, widthArg, heightArg] = process.argv.slice(2);
if (!heightArg) {
  console.error('usage: node tool/shot.mjs <profile-dir> <url> <out.png> <width> <height>');
  process.exit(1);
}
const out = resolve(outArg);
const width = Number(widthArg);
const height = Number(heightArg);
const scale = Number(process.env.SCALE ?? 1);
const theme = process.env.THEME ?? 'light';
const settleMs = Number(process.env.SETTLE_MS ?? 1500);
const timeoutMs = Number(process.env.TIMEOUT_MS ?? 45000);
const chromePath =
  process.env.CHROME ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
if (![width, height, scale, settleMs, timeoutMs].every((n) => Number.isFinite(n) && n > 0)) {
  console.error('shot: width, height, SCALE, SETTLE_MS and TIMEOUT_MS must be positive numbers');
  process.exit(1);
}
if (theme !== 'light' && theme !== 'dark') {
  console.error('shot: THEME must be light or dark');
  process.exit(1);
}

const chromeArgs = [
  '--headless=new', // no window; same engine as normal Chrome
  '--remote-debugging-pipe', // DevTools protocol over fds 3 and 4: no port to find or clash
  `--user-data-dir=${profile}`, // throwaway profile, never Ranjit's (his Chrome may be running)
  '--no-first-run',
  '--no-default-browser-check',
  '--use-mock-keychain', // a fresh profile would otherwise ask for the macOS Keychain
  '--disable-extensions',
  '--disable-sync',
  '--disable-background-networking',
  '--disable-component-update',
  '--mute-audio', // celebration sounds stay silent
  '--hide-scrollbars',
  '--use-angle=swiftshader', // software WebGL, so CanvasKit paints without a GPU ...
  '--enable-unsafe-swiftshader', // ... which recent Chrome only allows with this flag
  '--force-color-profile=srgb', // the same colours on every machine
  'about:blank',
];
const chrome = spawn(chromePath, chromeArgs, {
  stdio: ['ignore', 'ignore', process.env.DEBUG ? 'inherit' : 'ignore', 'pipe', 'pipe'],
});
const chromeRunning = () => chrome.exitCode === null && chrome.signalCode === null;
process.on('exit', () => {
  if (chromeRunning()) chrome.kill('SIGKILL');
});
for (const signal of ['SIGINT', 'SIGTERM']) process.on(signal, () => process.exit(130));

function fail(message, code = 1) {
  console.error(`shot: ${message}`);
  process.exit(code);
}

// DevTools protocol over the pipe: JSON messages, each ended by a NUL byte.
const pending = new Map();
const listeners = [];
let nextId = 1;
let buffer = '';
const toChrome = chrome.stdio[3];
const fromChrome = chrome.stdio[4];
toChrome.on('error', () => {}); // Chrome went away; the pending calls report it
fromChrome.setEncoding('utf8');
fromChrome.on('data', (chunk) => {
  buffer += chunk;
  for (let end = buffer.indexOf('\0'); end !== -1; end = buffer.indexOf('\0')) {
    const message = JSON.parse(buffer.slice(0, end));
    buffer = buffer.slice(end + 1);
    const waiter = pending.get(message.id);
    if (waiter) {
      pending.delete(message.id);
      if (message.error) waiter.reject(new Error(`${waiter.method}: ${message.error.message}`));
      else waiter.resolve(message.result);
    } else if (message.method) {
      for (const listener of listeners) listener(message);
    }
  }
});
chrome.on('error', (error) => fail(`could not start Chrome at ${chromePath}: ${error.message}`));
chrome.on('exit', () => {
  for (const waiter of pending.values()) {
    waiter.reject(new Error(`${waiter.method}: Chrome exited`));
  }
  pending.clear();
});

function send(method, params = {}, sessionId = undefined) {
  const id = nextId++;
  toChrome.write(`${JSON.stringify({ id, method, params, sessionId })}\0`);
  return new Promise((resolve, reject) => pending.set(id, { method, resolve, reject }));
}

// Pass on what the page complains about: errors, warnings, uncaught exceptions, failed loads,
// and Flutter's "EXCEPTION CAUGHT BY ..." banners (debug builds print those with console.log).
function reportPageProblems(sessionId) {
  listeners.push(({ method, params, sessionId: from }) => {
    if (from !== sessionId) return;
    if (method === 'Runtime.exceptionThrown') {
      const details = params.exceptionDetails;
      console.error(`page exception: ${details.exception?.description ?? details.text}`);
    } else if (method === 'Runtime.consoleAPICalled') {
      const text = params.args.map((arg) => arg.value ?? arg.description ?? '').join(' ');
      const loud = ['error', 'warning', 'assert'].includes(params.type);
      if (loud || /EXCEPTION CAUGHT BY/.test(text)) {
        console.error(`page ${params.type}: ${text}`);
      }
    } else if (method === 'Log.entryAdded' && params.entry.level === 'error') {
      console.error(`page error: ${params.entry.text} ${params.entry.url ?? ''}`.trimEnd());
    }
  });
}

async function main() {
  const started = Date.now();
  const { targetId } = await send('Target.createTarget', { url: 'about:blank' });
  const { sessionId } = await send('Target.attachToTarget', { targetId, flatten: true });
  const page = (method, params) => send(method, params, sessionId);
  reportPageProblems(sessionId);

  await page('Page.enable');
  await page('Runtime.enable');
  await page('Log.enable');
  await page('Emulation.setDeviceMetricsOverride', {
    width,
    height,
    deviceScaleFactor: scale,
    mobile: false,
  });
  await page('Emulation.setEmulatedMedia', {
    features: [{ name: 'prefers-color-scheme', value: theme }],
  });
  await page('Page.addScriptToEvaluateOnNewDocument', {
    source: "addEventListener('flutter-first-frame', () => { window.__shotFirstFrame = true; });",
  });
  const navigation = await page('Page.navigate', { url });
  if (navigation.errorText) {
    fail(`could not load ${url}: ${navigation.errorText} (is the server up?)`);
  }

  let painted = false;
  while (!painted && Date.now() - started < timeoutMs) {
    await sleep(100);
    try {
      const { result } = await page('Runtime.evaluate', {
        expression: 'window.__shotFirstFrame === true',
        returnByValue: true,
      });
      painted = result.value === true;
    } catch {
      // The page is still navigating; ask again.
    }
  }
  await sleep(settleMs); // let fonts, images and entrance animations land

  const { data } = await page('Page.captureScreenshot', { format: 'png' });
  mkdirSync(dirname(out), { recursive: true });
  writeFileSync(out, Buffer.from(data, 'base64'));
  await send('Browser.close').catch(() => {});
  if (chromeRunning()) await Promise.race([once(chrome, 'exit'), sleep(3000)]);

  const seconds = ((Date.now() - started) / 1000).toFixed(1);
  const size = `${width}x${height} @${scale}x, ${theme}`;
  if (!painted) {
    fail(`Flutter never painted within ${timeoutMs} ms; wrote ${out} anyway (${size})`, 3);
  }
  console.log(`shot: wrote ${out} (${size}) in ${seconds}s`);
  process.exit(0);
}

main().catch((error) => fail(error.message));
