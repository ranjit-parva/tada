// A small DevTools-protocol client for test/sync/e2e/check.mjs: headless Chrome over pipes,
// one throwaway profile per "device" (so each has its own IndexedDB, like a separate phone or
// Mac), and the few page actions the check needs. Plain Node, no packages; the flags are
// tool/shot.mjs's (ARCHITECTURE.md, Test and screenshot).

import { spawn } from 'node:child_process';
import { writeFileSync } from 'node:fs';
import { setTimeout as sleep } from 'node:timers/promises';

const chromePath =
  process.env.CHROME ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';

// Every Chrome this process started dies with it, however it ends.
const running = new Set();
process.on('exit', () => {
  for (const chrome of running) chrome.kill('SIGKILL');
});
for (const signal of ['SIGINT', 'SIGTERM']) process.on(signal, () => process.exit(130));

export class Browser {
  constructor(name, profile) {
    this.name = name;
    this.pending = new Map();
    this.listeners = [];
    this.nextId = 1;
    this.problems = [];
    let buffer = '';
    this.chrome = spawn(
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
        '--hide-scrollbars',
        '--use-angle=swiftshader',
        '--enable-unsafe-swiftshader',
        '--force-color-profile=srgb',
        'about:blank',
      ],
      { stdio: ['ignore', 'ignore', process.env.DEBUG ? 'inherit' : 'ignore', 'pipe', 'pipe'] },
    );
    running.add(this.chrome);
    this.chrome.on('exit', () => running.delete(this.chrome));
    this.chrome.stdio[3].on('error', () => {});
    const from = this.chrome.stdio[4];
    from.setEncoding('utf8');
    from.on('data', (chunk) => {
      buffer += chunk;
      for (let end = buffer.indexOf('\0'); end !== -1; end = buffer.indexOf('\0')) {
        const message = JSON.parse(buffer.slice(0, end));
        buffer = buffer.slice(end + 1);
        const waiter = this.pending.get(message.id);
        if (waiter) {
          this.pending.delete(message.id);
          if (message.error) waiter.reject(new Error(`${waiter.method}: ${message.error.message}`));
          else waiter.resolve(message.result);
        } else if (message.method) {
          for (const listener of this.listeners) listener(message);
        }
      }
    });
    this.chrome.on('exit', () => {
      for (const waiter of this.pending.values()) waiter.reject(new Error(`${waiter.method}: Chrome exited`));
      this.pending.clear();
    });
  }

  send(method, params = {}, sessionId = undefined) {
    const id = this.nextId++;
    this.chrome.stdio[3].write(`${JSON.stringify({ id, method, params, sessionId })}\0`);
    return new Promise((resolve, reject) => this.pending.set(id, { method, resolve, reject }));
  }

  async newPage(width = 412, height = 915) {
    const { targetId } = await this.send('Target.createTarget', { url: 'about:blank' });
    const { sessionId } = await this.send('Target.attachToTarget', { targetId, flatten: true });
    const page = new Page(this, sessionId, width, height);
    await page.init();
    return page;
  }

  close() {
    if (this.chrome.exitCode === null && this.chrome.signalCode === null) this.chrome.kill('SIGKILL');
  }
}

export class Page {
  constructor(browser, sessionId, width, height) {
    this.browser = browser;
    this.sessionId = sessionId;
    this.width = width;
    this.height = height;
    this.console = [];
  }

  send(method, params) {
    return this.browser.send(method, params, this.sessionId);
  }

  async init() {
    this.browser.listeners.push(({ method, params, sessionId }) => {
      if (sessionId !== this.sessionId) return;
      if (method === 'Runtime.exceptionThrown') {
        const d = params.exceptionDetails;
        this.console.push(`exception: ${d.exception?.description ?? d.text}`);
      } else if (method === 'Runtime.consoleAPICalled') {
        const text = params.args.map((a) => a.value ?? a.description ?? '').join(' ');
        this.console.push(`${params.type}: ${text}`);
      } else if (method === 'Log.entryAdded' && params.entry.level === 'error') {
        this.console.push(`log error: ${params.entry.text} ${params.entry.url ?? ''}`);
      }
    });
    await this.send('Page.enable');
    await this.send('Runtime.enable');
    await this.send('Log.enable');
    await this.send('Network.enable');
    await this.send('Emulation.setDeviceMetricsOverride', {
      width: this.width,
      height: this.height,
      deviceScaleFactor: 1,
      mobile: false,
    });
    await this.send('Page.addScriptToEvaluateOnNewDocument', {
      source: "addEventListener('flutter-first-frame', () => { window.__firstFrame = true; });",
    });
  }

  async goto(url, timeoutMs = 60000) {
    await this.send('Page.navigate', { url });
    await this.waitFor('window.__firstFrame === true', timeoutMs, 'first frame');
    await sleep(1500);
  }

  async reload(timeoutMs = 60000) {
    await this.send('Page.reload', {});
    await this.waitFor('window.__firstFrame === true', timeoutMs, 'first frame after reload');
    await sleep(1500);
  }

  async eval(expression) {
    const { result, exceptionDetails } = await this.send('Runtime.evaluate', {
      expression,
      returnByValue: true,
      awaitPromise: true,
    });
    if (exceptionDetails) throw new Error(`eval: ${exceptionDetails.text}`);
    return result.value;
  }

  async waitFor(expression, timeoutMs, what) {
    const end = Date.now() + timeoutMs;
    while (Date.now() < end) {
      try {
        if (await this.eval(expression)) return;
      } catch {
        // the page is navigating
      }
      await sleep(200);
    }
    throw new Error(`${this.browser.name}: timed out waiting for ${what}`);
  }

  async tap(x, y) {
    const base = { x, y, button: 'left', clickCount: 1, pointerType: 'mouse' };
    await this.send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y });
    await this.send('Input.dispatchMouseEvent', { type: 'mousePressed', ...base });
    await sleep(60);
    await this.send('Input.dispatchMouseEvent', { type: 'mouseReleased', ...base });
    await sleep(400);
  }

  async type(text) {
    await this.send('Input.insertText', { text });
    await sleep(200);
  }

  /** Presses a key: Enter (the default), End, Escape. */
  async key(key = 'Enter') {
    const keyCode = { Enter: 13, End: 35, Escape: 27 }[key];
    const base = { key, code: key, windowsVirtualKeyCode: keyCode, nativeVirtualKeyCode: keyCode };
    await this.send('Input.dispatchKeyEvent', { type: 'rawKeyDown', ...base });
    if (key === 'Enter') await this.send('Input.dispatchKeyEvent', { type: 'char', text: '\r', ...base });
    await this.send('Input.dispatchKeyEvent', { type: 'keyUp', ...base });
    await sleep(300);
  }

  /** Clicks the semantics node labelled [label] in the DOM (Flutter takes it as a tap):
   * for the sheet's scrim, which a synthetic mouse tap doesn't always reach. */
  async click(label) {
    return this.eval(`(() => {
      const text = (e) => (e.getAttribute('aria-label') ||
        [...e.childNodes].filter((n) => n.nodeType === 3).map((n) => n.textContent).join('')).trim();
      const el = [...document.querySelectorAll('flt-semantics, flt-semantics *')]
        .find((e) => text(e) === ${JSON.stringify(label)});
      if (!el) return false;
      el.click();
      return true;
    })()`);
  }

  /** The semantics tree's text fields: label and centre. */
  async fields() {
    return this.eval(`[...document.querySelectorAll('flt-semantics textarea, flt-semantics input')]
      .map((el) => { const r = el.getBoundingClientRect();
        return { label: (el.getAttribute('aria-label') || '').trim(),
          x: Math.round(r.x + r.width / 2), y: Math.round(r.y + r.height / 2) }; })`);
  }

  /** Cuts this page's network (as if the device went offline), or restores it. */
  async offline(off) {
    await this.send('Network.emulateNetworkConditions', {
      offline: off,
      latency: 0,
      downloadThroughput: -1,
      uploadThroughput: -1,
    });
  }

  async shot(path) {
    const { data } = await this.send('Page.captureScreenshot', { format: 'png' });
    writeFileSync(path, Buffer.from(data, 'base64'));
  }

  /** Turns on Flutter's semantics tree, which puts labelled DOM nodes over the canvas. */
  async semantics() {
    await this.eval(`(() => {
      const p = document.querySelector('flt-semantics-placeholder');
      if (p) p.click();
      return true;
    })()`);
    await sleep(800);
  }

  /** Labelled semantics nodes: text, role and centre, for finding what to tap. */
  async nodes() {
    return this.eval(`(() => {
      const out = [];
      for (const el of document.querySelectorAll('flt-semantics, flt-semantics *')) {
        const label = (el.getAttribute('aria-label') || '').trim();
        const own = [...el.childNodes].filter((n) => n.nodeType === 3).map((n) => n.textContent).join('').trim();
        const value = typeof el.value === 'string' ? el.value.trim() : '';
        const text = label || own || value;
        if (!text) continue;
        const r = el.getBoundingClientRect();
        if (r.width === 0 || r.height === 0) continue;
        out.push({ text, role: el.getAttribute('role') || el.tagName.toLowerCase(),
          x: Math.round(r.x + r.width / 2), y: Math.round(r.y + r.height / 2),
          w: Math.round(r.width), h: Math.round(r.height) });
      }
      return out;
    })()`);
  }
}
