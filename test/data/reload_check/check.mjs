// Loads the reload-check page three times in one headless Chrome profile: a first load, a
// page reload, then a whole browser restart. Each load prints a RELOAD_CHECK line with what
// it found in storage and what it saved; every load must find exactly what the one before
// saved. Run it through run.sh. Plain Node, no packages:
//   node check.mjs <profile-dir> <url>
// Chrome flags as in tool/shot.mjs (headless, throwaway profile, no window on screen).

import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { isDeepStrictEqual } from 'node:util';
import { setTimeout as sleep } from 'node:timers/promises';

const [profile, url] = process.argv.slice(2);
if (!url) {
  console.error('usage: node check.mjs <profile-dir> <url>');
  process.exit(1);
}
const chromePath =
  process.env.CHROME ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const timeoutMs = Number(process.env.TIMEOUT_MS ?? 60000);

/** Starts Chrome on [profile] and returns a tiny DevTools client for one page. */
async function launch() {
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
      '--disable-sync',
      '--disable-background-networking',
      '--disable-component-update',
      '--mute-audio',
      '--use-angle=swiftshader',
      '--enable-unsafe-swiftshader',
      'about:blank',
    ],
    { stdio: ['ignore', 'ignore', process.env.DEBUG ? 'inherit' : 'ignore', 'pipe', 'pipe'] },
  );
  const pending = new Map();
  const reports = [];
  const waiters = [];
  let nextId = 1;
  let buffer = '';
  chrome.stdio[3].on('error', () => {});
  chrome.stdio[4].setEncoding('utf8');
  chrome.stdio[4].on('data', (chunk) => {
    buffer += chunk;
    for (let end = buffer.indexOf('\0'); end !== -1; end = buffer.indexOf('\0')) {
      const message = JSON.parse(buffer.slice(0, end));
      buffer = buffer.slice(end + 1);
      const waiter = pending.get(message.id);
      if (waiter) {
        pending.delete(message.id);
        if (message.error) waiter.reject(new Error(`${waiter.method}: ${message.error.message}`));
        else waiter.resolve(message.result);
      } else if (message.method === 'Runtime.consoleAPICalled') {
        const text = message.params.args.map((a) => a.value ?? a.description ?? '').join(' ');
        if (text.startsWith('RELOAD_CHECK ')) {
          reports.push(JSON.parse(text.slice('RELOAD_CHECK '.length)));
          waiters.splice(0).forEach((resolve) => resolve());
        } else if (message.params.type === 'error') {
          console.error(`page error: ${text}`);
        }
      } else if (message.method === 'Runtime.exceptionThrown') {
        const details = message.params.exceptionDetails;
        console.error(`page exception: ${details.exception?.description ?? details.text}`);
      }
    }
  });
  const send = (method, params = {}, sessionId) => {
    const id = nextId++;
    chrome.stdio[3].write(`${JSON.stringify({ id, method, params, sessionId })}\0`);
    return new Promise((resolve, reject) => pending.set(id, { method, resolve, reject }));
  };
  const { targetId } = await send('Target.createTarget', { url: 'about:blank' });
  const { sessionId } = await send('Target.attachToTarget', { targetId, flatten: true });
  const page = (method, params) => send(method, params, sessionId);
  await page('Page.enable');
  await page('Runtime.enable');

  /** Waits for the next RELOAD_CHECK report after running [action]. */
  async function nextReport(action) {
    const count = reports.length;
    const arrived = new Promise((resolve) => waiters.push(resolve));
    await action();
    await Promise.race([arrived, sleep(timeoutMs)]);
    if (reports.length === count) throw new Error(`no report within ${timeoutMs} ms`);
    return reports[reports.length - 1];
  }

  return {
    load: () => nextReport(() => page('Page.navigate', { url })),
    reload: () => nextReport(() => page('Page.reload', {})),
    async close() {
      await send('Browser.close').catch(() => {});
      if (chrome.exitCode === null) await Promise.race([once(chrome, 'exit'), sleep(5000)]);
    },
  };
}

const failures = [];
function check(condition, message) {
  console.log(`${condition ? 'ok  ' : 'FAIL'} ${message}`);
  if (!condition) failures.push(message);
}

try {
  let chrome = await launch();
  const first = await chrome.load();
  const second = await chrome.reload();
  await chrome.close(); // a full browser restart: storage must be on disk, not just in memory
  chrome = await launch();
  const third = await chrome.load();
  await chrome.close();

  check(first.savesToDevice, 'load 1 opened device storage (IndexedDB), not the memory fallback');
  check(
    isDeepStrictEqual(first.before.lists, ['✨ My Tasks', '🛒 Groceries']),
    `load 1 found the starter lists: ${first.before.lists.join(', ')}`,
  );
  check(first.before.tasks.length === 5, `load 1 found 5 starter tasks (${first.before.tasks.length})`);
  check(first.after.totalDone === 1, 'load 1 added a task and finished one');
  check(second.load === 2, `the reload saw load 1's task (this is load ${second.load})`);
  check(isDeepStrictEqual(second.before, first.after), 'after a reload, everything load 1 saved is back');
  check(third.load === 3, `after a browser restart, load 3 saw both earlier tasks (load ${third.load})`);
  check(isDeepStrictEqual(third.before, second.after), 'after a restart, everything load 2 saved is back');
  check(third.before.totalDone === 2, `stats survived: ${third.before.totalDone} done`);
} catch (error) {
  failures.push(error.message);
  console.error(`reload check: ${error.message}`);
}

console.log(failures.length === 0 ? 'reload check: PASS' : `reload check: FAIL (${failures.length})`);
process.exit(failures.length === 0 ? 0 : 1);
