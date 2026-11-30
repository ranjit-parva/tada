// Sync's end-to-end check (test/sync/e2e/run.sh starts what it needs): two "devices", each
// a headless Chrome with its own throwaway profile (so its own IndexedDB, like the phone and
// the Mac), open Tada's web build made against the Firebase Emulator Suite, sign in to the
// same emulator account through the real sheet, and must see each other's changes within
// seconds, including after one goes offline, changes things and comes back. It also checks
// the Firestore rules (only the owner reads users/{uid}) and sign-out.
//
//   node test/sync/e2e/check.mjs <app url> <screenshot folder> <work folder>
//
// Screenshots: <folder>/NN-<device>-<what>.png. Exit 0 when every check passed.

import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { setTimeout as sleep } from 'node:timers/promises';
import { Browser } from './cdp.mjs';

const [url, shots, work] = process.argv.slice(2);
if (!work) {
  console.error('usage: node check.mjs <app url> <screenshot folder> <work folder>');
  process.exit(2);
}
const project = process.env.PROJECT ?? 'demo-tada';
const firestore = `http://127.0.0.1:${process.env.FIRESTORE_PORT ?? 8080}`;
const auth = `http://127.0.0.1:${process.env.AUTH_PORT ?? 9099}`;
mkdirSync(shots, { recursive: true });
mkdirSync(work, { recursive: true });

// Never hang: a stuck run fails after six minutes (cdp.mjs kills the Chromes on exit).
setTimeout(() => {
  console.error('e2e: still running after 6 minutes; giving up');
  process.exit(1);
}, 6 * 60 * 1000).unref();

const results = [];
let shotNo = 0;
function check(name, ok, detail = '') {
  results.push({ name, ok, detail });
  console.log(`${ok ? 'ok  ' : 'FAIL'} ${name}${detail ? `: ${detail}` : ''}`);
}

async function shot(device, what) {
  shotNo++;
  const path = join(shots, `${String(shotNo).padStart(2, '0')}-${device.name}-${what}.png`);
  await device.page.shot(path);
  return path;
}

// --- Finding things on screen, through Flutter's semantics tree ----------------------------

async function find(device, pattern, { role, timeout = 15000, nth = 0 } = {}) {
  const end = Date.now() + timeout;
  while (Date.now() < end) {
    const nodes = (await device.page.nodes()).filter(
      (n) => pattern.test(n.text) && (!role || n.role === role),
    );
    if (nodes.length > nth) return nodes[nth];
    await sleep(250);
  }
  return null;
}

async function tapText(device, pattern, options = {}) {
  const node = await find(device, pattern, options);
  if (!node) throw new Error(`${device.name}: nothing on screen matches ${pattern}`);
  await device.page.tap(node.x, node.y);
  return node;
}

/** Milliseconds until something matching [pattern] is on screen, or null. */
async function waitFor(device, pattern, timeout = 15000, options = {}) {
  const started = Date.now();
  const node = await find(device, pattern, { ...options, timeout });
  return node ? Date.now() - started : null;
}

async function gone(device, pattern, timeout = 10000) {
  const end = Date.now() + timeout;
  while (Date.now() < end) {
    if (!(await device.page.nodes()).some((n) => pattern.test(n.text))) return true;
    await sleep(250);
  }
  return false;
}

async function addTask(device, title) {
  await tapText(device, /^Add a task to /, { role: 'textarea' });
  await device.page.type(title);
  await device.page.key('Enter');
  await sleep(500);
}

async function openSync(device) {
  await tapText(device, /^Menu$/, { role: 'button' });
  await tapText(device, /Sync with Google/, { role: 'menuitem' });
  await sleep(600);
}

async function syncLabel(device) {
  await tapText(device, /^Menu$/, { role: 'button' });
  const item = await find(device, /Sync with Google/, { role: 'menuitem' });
  await tapText(device, /^Dismiss menu$/);
  return item?.text ?? '';
}

async function signIn(device) {
  await openSync(device);
  await shot(device, 'sync-card');
  await tapText(device, /^Sign in with Google$/, { role: 'button' });
  const ms = await waitFor(device, /^Done$/, 30000, { role: 'button' });
  check(`${device.name} signs in through the sheet`, ms !== null, ms === null ? '' : `${ms} ms`);
  await shot(device, 'signed-in');
  await tapText(device, /^Done$/, { role: 'button' });
  await sleep(500);
}

/** The task's tick box, as the semantics tree labels it. */
function box(title) {
  return new RegExp(`^${title.replace(/[()]/g, '\\$&')}$`);
}

// --- The emulator, behind the app's back ------------------------------------------------------

async function accounts() {
  const res = await fetch(
    `${auth}/identitytoolkit.googleapis.com/v1/projects/${project}/accounts:batchGet?maxResults=100`,
    { headers: { Authorization: 'Bearer owner' } },
  );
  return (await res.json()).users ?? [];
}

/** Empties the emulator: no accounts, no documents. */
async function resetEmulator() {
  await fetch(`${auth}/emulator/v1/projects/${project}/accounts`, { method: 'DELETE' });
  await fetch(`${firestore}/emulator/v1/projects/${project}/databases/(default)/documents`, {
    method: 'DELETE',
  });
}

async function documents(path, token = 'owner') {
  const res = await fetch(
    `${firestore}/v1/projects/${project}/databases/(default)/documents/${path}?pageSize=1000`,
    { headers: token ? { Authorization: `Bearer ${token}` } : {} },
  );
  const body = await res.json();
  return { status: res.status, docs: body.documents ?? [] };
}

function field(doc, name) {
  const value = doc.fields?.[name];
  return value?.stringValue ?? value?.booleanValue ?? value?.integerValue ?? null;
}

async function signUpStranger() {
  const res = await fetch(
    `${auth}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo-api-key`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'stranger@example.com', password: 'not-a-real-one', returnSecureToken: true }),
    },
  );
  return (await res.json()).idToken;
}

// --- The run --------------------------------------------------------------------------------------

const devices = [];
function device(name) {
  const profile = mkdtempSync(join(work, `${name}-`));
  const browser = new Browser(name, profile);
  const d = { name, profile, browser, page: null };
  devices.push(d);
  return d;
}

const mac = device('mac');
const phone = device('phone');

try {
  await resetEmulator();
  for (const d of [mac, phone]) {
    d.page = await d.browser.newPage();
    // Firebase's "Running in emulator mode" banner would cover the sheet's buttons.
    await d.page.send('Page.addScriptToEvaluateOnNewDocument', {
      source: `addEventListener('DOMContentLoaded', () => {
        const style = document.createElement('style');
        style.textContent = '.firebase-emulator-warning { display: none !important; }';
        document.head.append(style);
      });`,
    });
    await d.page.goto(url);
    await d.page.semantics();
  }

  // Before sync: each device has its own starter lists, and one task of its own.
  await addTask(mac, 'Book the dentist');
  await addTask(phone, 'Call mom');
  check('the home hint shows while signed out', (await find(mac, /^Your lists on your phone and Mac/)) !== null);
  await shot(mac, 'home-signed-out');

  await signIn(mac);
  await signIn(phone);

  const users = await accounts();
  check('both signed in to one emulator account', users.length === 1, `${users.length} account(s)`);
  const uid = users[0]?.localId;
  const lists = (await documents(`users/${uid}/lists`)).docs;
  const tasks = (await documents(`users/${uid}/tasks`)).docs;
  const listNames = lists.map((d) => field(d, 'name')).sort();
  check('the merge keeps one copy of the starter lists', JSON.stringify(listNames) === '["Groceries","My Tasks"]', listNames.join(', '));
  const titles = tasks.map((d) => field(d, 'title')).sort();
  check('and of the starter tasks, plus both devices own tasks', tasks.length === 7 &&
    titles.includes('Book the dentist') && titles.includes('Call mom'), `${tasks.length}: ${titles.join(' | ')}`);
  for (const d of [mac, phone]) {
    const ms = await waitFor(d, box('Call mom'), 10000, { role: 'checkbox' });
    const ms2 = await waitFor(d, box('Book the dentist'), 10000, { role: 'checkbox' });
    check(`${d.name} shows both devices tasks`, ms !== null && ms2 !== null);
  }
  check('the hint is gone once signed in', await gone(mac, /^Your lists on your phone and Mac/, 3000));
  await shot(mac, 'merged');
  await shot(phone, 'merged');

  // Add on the Mac: the phone shows it.
  await addTask(mac, 'Buy oat milk');
  let ms = await waitFor(phone, box('Buy oat milk'), 15000, { role: 'checkbox' });
  check('added on the Mac, shown on the phone', ms !== null, ms === null ? '' : `${ms} ms`);
  await shot(phone, 'sees-mac-add');

  // Tick on the phone: done on the Mac, and its daily ring counts it.
  await tapText(phone, box('Buy oat milk'), { role: 'checkbox' });
  ms = await waitFor(mac, /^1 of \d+ done today$/, 15000);
  check('ticked on the phone, counted on the Mac', ms !== null, ms === null ? '' : `${ms} ms`);
  check('and gone from the Mac\'s open tasks', await gone(mac, box('Buy oat milk'), 8000));
  await sleep(1500);
  await shot(mac, 'sees-phone-tick');

  // Edit on the Mac (the details sheet: due tomorrow): the phone shows it. (Taps only: typing
  // into Flutter's text fields through the semantics tree is unreliable in headless Chrome.)
  await tapText(mac, /^Call mom/, { role: 'group' });
  await tapText(mac, /^Tomorrow$/, { role: 'button' });
  await sleep(600);
  await shot(mac, 'details');
  await mac.page.click('Scrim'); // the dimmed page above the sheet closes it
  await waitFor(mac, /^Add a task to /, 5000, { role: 'textarea' });
  ms = await waitFor(phone, /^Call mom\n.*\nTomorrow$/s, 15000, { role: 'group' });
  check('edited on the Mac (due tomorrow), shown on the phone', ms !== null, ms === null ? '' : `${ms} ms`);
  await shot(phone, 'sees-mac-edit');

  // The phone goes offline, changes things; the Mac changes things meanwhile.
  await phone.page.offline(true);
  await sleep(4000);
  const offlineLabel = await syncLabel(phone);
  check('the phone says it is offline', /Offline/.test(offlineLabel), offlineLabel.replace(/\n/g, ' '));
  await openSync(phone);
  await shot(phone, 'offline-card');
  await tapText(phone, /^Done$/, { role: 'button' });
  await sleep(500);
  await addTask(phone, 'Offline idea');
  await tapText(phone, box('Book the dentist'), { role: 'checkbox' });
  await addTask(mac, 'Online idea');
  await sleep(3000);
  check("the Mac doesn't see the offline phone's changes yet", (await find(mac, box('Offline idea'), { timeout: 1000 })) === null);
  await shot(phone, 'offline-edits');
  await phone.page.offline(false);
  const back = Date.now();
  const sawOnline = await waitFor(phone, box('Online idea'), 30000, { role: 'checkbox' });
  const sawOffline = await waitFor(mac, box('Offline idea'), 30000, { role: 'checkbox' });
  const tickLanded = await gone(mac, box('Book the dentist'), 30000);
  check('back online, both converge', sawOnline !== null && sawOffline !== null && tickLanded,
    `${Date.now() - back} ms after reconnecting`);
  ms = await waitFor(mac, /^2 of \d+ done today$/, 10000);
  check("the phone's offline tick counts on the Mac", ms !== null);
  await sleep(1500);
  await shot(mac, 'converged');
  await shot(phone, 'converged');
  const after = (await documents(`users/${uid}/tasks`)).docs;
  check('the account has every change once', after.length === 10 &&
    after.filter((d) => field(d, 'title') === 'Offline idea').length === 1, `${after.length} tasks`);

  // A reload while signed in opens straight on the account.
  await phone.page.reload();
  await phone.page.semantics();
  ms = await waitFor(phone, box('Offline idea'), 15000, { role: 'checkbox' });
  check('a signed-in reload opens on the synced lists', ms !== null);
  const label = await syncLabel(phone);
  check('and says sync is on', /\bOn\b/.test(label), label.replace(/\n/g, ' '));

  // The rules: nobody but the owner reads users/{uid}.
  const anonymous = await documents(`users/${uid}/tasks`, null);
  const stranger = await documents(`users/${uid}/tasks`, await signUpStranger());
  check('the rules keep strangers out', anonymous.status === 403 && stranger.status === 403,
    `no token ${anonymous.status}, another user ${stranger.status}`);

  // Sign out on the Mac: it keeps the lists, carries on alone.
  await openSync(mac);
  await tapText(mac, /^Sign out$/, { role: 'button' });
  await shot(mac, 'sign-out-confirm');
  await tapText(mac, /^Sign out$/, { role: 'button' });
  ms = await waitFor(mac, /^Sign in with Google$/, 15000, { role: 'button' });
  check('the Mac signs out', ms !== null);
  await tapText(mac, /^Not now$/, { role: 'button' });
  await sleep(500);
  check('and keeps the synced lists', (await find(mac, box('Online idea'), { timeout: 5000 })) !== null);
  await addTask(mac, 'Mac on its own');
  await sleep(4000);
  check("the phone doesn't get the signed-out Mac's changes", (await find(phone, box('Mac on its own'), { timeout: 1000 })) === null);
  await mac.page.reload();
  await mac.page.semantics();
  check("the signed-out Mac's lists survive a reload", (await find(mac, box('Mac on its own'), { timeout: 10000 })) !== null);
  await shot(mac, 'signed-out');

  const problems = devices.flatMap((d) =>
    d.page.console
      .filter((line) => /^(exception|error|log error)/.test(line))
      // What the phone tried while it was offline, on purpose.
      .filter((line) => !/ERR_INTERNET_DISCONNECTED/.test(line))
      // A release build restoring its session asks the real Identity Toolkit once before
      // useAuthEmulator applies (FlutterFire re-applies the emulator early only in debug
      // builds); it fails on the made-up key and changes nothing. Emulator builds only.
      .filter((line) => !/identitytoolkit\.googleapis\.com\/v1\/accounts:lookup\?key=demo-api-key/.test(line))
      .map((line) => `${d.name}: ${line}`),
  );
  check('no page errors', problems.length === 0, problems.slice(0, 5).join(' || '));
} catch (error) {
  check('the run', false, error.stack ?? String(error));
} finally {
  for (const d of devices) {
    try {
      if (d.page) await shot(d, 'last');
    } catch {}
    d.browser.close();
  }
  await sleep(500);
  for (const d of devices) rmSync(d.profile, { recursive: true, force: true });
  writeFileSync(join(shots, 'results.json'), JSON.stringify(results, null, 2));
}
const failed = results.filter((r) => !r.ok).length;
console.log(failed ? `${failed} check(s) failed` : `all ${results.length} checks passed`);
process.exit(failed ? 1 : 0);
