// Proves the web save path (src/save/WebSaveStore.gd) on a REAL web build in a headless browser.
// Usage: PW_MODULE=file:///.../playwright/index.mjs node tools/web_save_browser_check.mjs URL [close=10] [only=name,name] [browser=chromium|firefox|webkit]
// Exit 0 = every scenario held · 1 = one did not · 3 = one could not be judged (its control never happened).
import { readFileSync, mkdirSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:http';

const playwright = await import(process.env.PW_MODULE || 'playwright');
const url = process.argv[2];
const opt = Object.fromEntries(process.argv.slice(3).map((a) => a.split('=')));
const CLOSES = Number(opt.close || 10);
const ONLY = opt.only ? opt.only.split(',') : null;
const SHOTS = 'tmp/web_save_check';
mkdirSync(SHOTS, { recursive: true });
const ROWS = [...readFileSync(new URL('../src/ui/OverworldMenu.gd', import.meta.url), 'utf8')
  .matchAll(/\{"id":\s*"([a-z_0-9]+)",\s*"label":/g)].map((m) => m[1]);
const SAVE = ROWS.indexOf('save');
const SETTINGS = ROWS.indexOf('settings');
if (SAVE < 0 || SETTINGS < 0) throw new Error('the menu rows could not be read from OverworldMenu.gd');

// The page around the game comes from a real local server: Chromium does not let a page answered by the test itself frame a local address.
const outer = createServer((q, a) => { a.setHeader('Content-Type', 'text/html'); a.end(`<body style="margin:0"><iframe id="g" src="${url}/" allow="autoplay; fullscreen; gamepad" style="border:0;width:1280px;height:720px"></iframe>`); });
await new Promise((up) => outer.listen(0, 'localhost', up));

const NAME = opt.browser || 'chromium';
if (!playwright[NAME] || !playwright[NAME].launch) { console.log(`no such browser: ${NAME}`); process.exit(2); }
// Its own throwaway profile, muted; nothing of the person's own browser is touched.
const browser = await playwright[NAME].launch(NAME === 'firefox'
  ? { firefoxUserPrefs: { 'media.volume_scale': '0.0', 'webgl.force-enabled': true, 'webgl.disabled': false } } : {}).catch((e) => {
  const libs = [...new Set((/missing dependencies/.test(e.message) && e.message.match(/\blib[a-z][\w.+-]*\d/g)) || [])];
  console.log(`  ${NAME} CANNOT START, nothing was judged: ${libs.length ? 'this machine lacks ' + libs.join(', ') : String(e.message).split('\n').slice(0, 2).join(' ')}`);
  process.exit(3);
});
console.log(`  ${NAME} ${browser.version()}`);

// A blank page of the same origin reads what the BROWSER holds, with no engine running.
async function stored(ctx) {
  const p = await ctx.newPage();
  await p.route('**/rows.html', (r) => r.fulfill({ contentType: 'text/html', body: '<p>rows</p>' }));
  await p.goto(url + '/rows.html');
  const row = await p.evaluate(readRow);
  await p.close();
  return row;
}

// Runs in the page: the save row and its exact types, or null.
async function readRow() {
  if (!(await indexedDB.databases()).some((d) => d.name === '/userfs')) return null;
  return new Promise((done) => {
    const open = indexedDB.open('/userfs');
    open.onsuccess = () => {
      const db = open.result;
      const rq = db.transaction('FILE_DATA', 'readonly').objectStore('FILE_DATA').openCursor();
      let found = null;
      rq.onsuccess = () => {
        const c = rq.result;
        if (!c) { db.close(); done(found); return; }
        if (/\/saves\/save_00\.json$/.test(String(c.key))) {  // slot 1, the one saved here; an autosave has its own row
          const v = c.value;
          let party = -1;
          try { party = JSON.parse(new TextDecoder().decode(v.contents)).game_state.player_party.length; } catch (e) { party = -1; }
          found = { key: c.key, fields: Object.keys(v).sort().join(), mode: v.mode, time: +v.timestamp, party,
            types: [v.timestamp, v.contents].map((x) => Object.prototype.toString.call(x)).join(), bytes: v.contents.length };
        }
        c.continue();
      };
    };
    open.onerror = () => done(null);
  });
}

class Game {
  constructor(ctx, page) { this.ctx = ctx; this.page = page; this.lines = []; page.on('console', (m) => this.lines.push(m.text())); }
  has(text) { return this.lines.some((l) => l.includes(text)); }
  async until(test, ms) {
    const t = Date.now();
    while (!test() && Date.now() - t < ms) await this.page.waitForTimeout(10);
    return test();
  }
  async press(key, times = 1, gap = 250) {
    for (let i = 0; i < times; i++) { await this.page.keyboard.press(key); await this.page.waitForTimeout(gap); }
  }
  async must(test, ms, what) { if (await this.until(test, ms)) return; await this.evidence(); throw new Error(`setup: ${what}; last lines: ${this.lines.slice(-4).join(' | ').slice(0, 400)}`); }
  // itch shows the game in a frame from another site; localhost framing 127.0.0.1 is that, and the browser keeps its storage apart.
  async frame() {
    await this.page.goto(`http://localhost:${outer.address().port}/`);
    await this.page.waitForSelector('#g');
    this.framed = true;
  }
  // Keys go to the game only once its own canvas has the focus, which a player gives it by clicking.
  async title() {
    await (this.framed ? this.frame() : this.page.goto(url));
    await this.must(() => this.has('Showing title screen'), this.framed ? 240000 : 90000, 'the title never came');
    if (!this.framed) return;
    await this.page.focus('#g');
    await this.page.frameLocator('#g').locator('canvas').focus();
  }
  // What a failed setup looked like: every console line, and a picture.
  async evidence() {
    writeFileSync(`${SHOTS}/${NAME}_failed.log`, this.lines.join('\n'));
    await this.page.screenshot({ path: `${SHOTS}/${NAME}_failed.png`, timeout: 15000 }).catch(() => {});
  }
  async newGame() {
    await this.title();
    for (let i = 0; i < 20 && !this.has('New Game selected'); i++) await this.press('Enter', 1, 2000);
    await this.must(() => this.has('New Game selected'), 1000, 'New Game never started');
    await this.page.waitForTimeout(12000);
    for (let i = 0; i < 15 && !this.has('[MENU] Overworld menu opened'); i++) await this.press('Escape', 1, 2000);
    await this.must(() => this.has('[MENU] Overworld menu opened'), 1000, 'the menu never opened');
  }
  async toSaveScreen(from = 0) {
    await this.press(from > SAVE ? 'ArrowUp' : 'ArrowDown', Math.abs(SAVE - from));
    await this.press('Enter', 1, 2500);
  }
  async save(ms = 40000) {
    const t = Date.now();
    await this.page.keyboard.press('Enter');
    await this.until(() => this.has('Game saved to slot') || this.has('the browser did not store slot'), ms);
    return Date.now() - t;
  }
  async resumes() {
    await this.title();
    for (let i = 0; i < 20 && !this.has('Continue selected') && !this.has('New Game selected'); i++) await this.press('Enter', 1, 1500);
    return this.until(() => this.has('Game loaded from slot'), 20000);
  }
}

async function start(init, arg) {
  const ctx = await browser.newContext({ viewport: { width: 1280, height: 720 } });
  await ctx.addInitScript(() => {
    window.addEventListener('gamepadconnected', (e) => e.stopImmediatePropagation(), true);
    Object.defineProperty(navigator, 'getGamepads', { configurable: true, value: () => [] });
  });
  if (init) await ctx.addInitScript(init, arg);
  return new Game(ctx, await ctx.newPage());
}

class NotJudged extends Error {}
const need = (ok, what) => { if (!ok) throw new Error(what); };

const scenarios = {
  // The one that matters: the tab goes the instant the game says "saved".
  async close() {
    const took = [];
    for (let i = 1; i <= CLOSES; i++) {
      const g = await start();
      await g.newGame(); await g.toSaveScreen();
      took.push(await g.save());
      need(g.has('Game saved to slot'), `close ${i}: never said saved`);
      await g.page.close();
      const row = await stored(g.ctx);
      need(row && row.party > 0, `close ${i} of ${CLOSES}: the save is NOT in the browser (${JSON.stringify(row)})`);
      if (i <= 2) need(await new Game(g.ctx, await g.ctx.newPage()).resumes(), `close ${i}: stored, but Continue did not resume it`);
      console.log(`    close ${i}/${CLOSES}: kept, said "saved" after ${took[i - 1]}ms`);
      await g.ctx.close();
    }
    return `${CLOSES} of ${CLOSES} kept; "saved" came ${Math.min(...took)}-${Math.max(...took)}ms after the press`;
  },
  // Our row against the engine's own, which replaces it later; then a reload that only the engine reads.
  async engine_row() {
    const g = await start();
    await g.newGame(); await g.toSaveScreen(); await g.save();
    await g.until(() => g.has('[SAVE] the browser will'), 3000);
    const kept = (g.lines.find((l) => l.includes('[SAVE] the browser will')) || 'the browser was not asked to keep saves').trim();
    const ours = await g.page.evaluate(readRow);
    let theirs = ours;
    for (let i = 0; i < 120 && theirs && theirs.time === ours.time; i++) { await g.page.waitForTimeout(500); theirs = await g.page.evaluate(readRow); }
    need(ours && theirs, 'no row to compare');
    if (theirs.time === ours.time) throw new NotJudged('the engine never replaced our row in 60s');
    for (const f of ['key', 'fields', 'mode', 'types', 'bytes', 'party']) need(ours[f] === theirs[f], `${f}: ours ${ours[f]}, the engine's ${theirs[f]}`);
    await g.page.close();
    need(await new Game(g.ctx, await g.ctx.newPage()).resumes(), 'Continue did not resume after the engine replaced the row');
    await g.ctx.close();
    return `same key, fields, types, mode ${ours.mode}, ${ours.bytes} bytes; the engine's copy resumes; ${kept}`;
  },
  // A save made while the engine is copying: it waits for the copy's read, is called saved only then, and no copy removes it.
  async during_engine_copy() {
    const g = await start(() => {
      window.__removed = 0; window.__hold = 0; window.__held = 0;
      const cursor = IDBIndex.prototype.openKeyCursor;
      IDBIndex.prototype.openKeyCursor = function (...a) {
        if (window.__hold && this.objectStore.transaction.db.name === '/userfs') {
          const store = this.objectStore; const until = performance.now() + window.__hold; window.__hold = 0; window.__held = until;
          const spin = () => { if (performance.now() < until) store.count().onsuccess = spin; };
          spin();
        }
        return cursor.apply(this, a);
      };
      const del = IDBObjectStore.prototype.delete;
      IDBObjectStore.prototype.delete = function (k) { if (/\/saves\/save_\d+\.json$/.test(String(k))) window.__removed++; return del.call(this, k); };
    });
    await g.newGame();
    await g.press('ArrowDown', SETTINGS); await g.press('Enter', 1, 2000);
    await g.page.evaluate(() => { window.__hold = 12000; });
    await g.press('ArrowRight', 1, 500);           // a setting is written: the engine starts a copy, its read held open for 12 s
    await g.press('Escape', 1, 1000);
    await g.toSaveScreen(SETTINGS);
    const left = await g.page.evaluate(() => window.__held - performance.now());
    const ms = await g.save();
    if (left < 1000) throw new NotJudged(`the copy was not running when saving (${Math.round(left)}ms left)`);
    need(g.has('Game saved to slot'), 'never said saved');
    need(ms >= left - 200, `said saved after ${ms}ms while the copy still had ${Math.round(left)}ms to go`);
    let row = await g.page.evaluate(readRow);
    need(row && row.party > 0, 'said saved, but the row is not there');
    await g.page.waitForTimeout(25000);            // the held copy ends and the next one runs
    row = await g.page.evaluate(readRow);
    const removed = await g.page.evaluate(() => window.__removed);
    need(row && row.party > 0 && removed === 0, `a later copy removed the save (removed ${removed}x)`);
    await g.ctx.close();
    return `waited ${ms}ms for the copy, then said saved; still there 25s later, never removed`;
  },
  // Inside another site's page, as on itch: does the save survive the closed tab, and what does the browser say to our request?
  async framed() {
    const g = await start();
    g.framed = true;
    await g.newGame(); await g.toSaveScreen(); await g.save();
    need(g.has('Game saved to slot'), `never said saved: ${(g.lines.find((l) => l.includes('did not store')) || 'no answer').trim()}`);
    await g.until(() => g.has('[SAVE] the browser will'), 3000);
    const kept = (g.lines.find((l) => l.includes('[SAVE] the browser will')) || 'the browser was not asked, or gave no answer').trim();
    await g.page.close();
    const again = new Game(g.ctx, await g.ctx.newPage());
    again.framed = true;
    need(await again.resumes(), 'the save is gone after closing the tab');
    await g.ctx.close();
    return `kept inside another site's page; ${kept}`;
  },
  // Settings, scripts and rules take the same way as a save: change one, close the tab half a second later.
  async settings_kept() {
    const g = await start();
    await g.newGame();
    const rate = async (page) => page.evaluate(() => new Promise((done) => {
      const open = indexedDB.open('/userfs');
      open.onsuccess = () => {
        const rq = open.result.transaction('FILE_DATA', 'readonly').objectStore('FILE_DATA').openCursor();
        let found = null;
        rq.onsuccess = () => {
          const c = rq.result;
          if (!c) { open.result.close(); done(found); return; }
          if (/\/settings\.json$/.test(String(c.key))) found = JSON.parse(new TextDecoder().decode(c.value.contents)).encounter_rate_multiplier;
          c.continue();
        };
      };
    }));
    const before = await rate(g.page);
    await g.press('ArrowDown', SETTINGS); await g.press('Enter', 1, 2000);
    await g.press('ArrowRight', 1, 500);           // Encounter Rate, the first row: one step up
    await g.page.close();
    const p = await g.ctx.newPage();
    await p.route('**/rows.html', (r) => r.fulfill({ contentType: 'text/html', body: '<p>rows</p>' }));
    await p.goto(url + '/rows.html');
    const now = await rate(p);
    need(now !== null && now !== before, `the change is lost: ${before} before, ${now} after closing the tab`);
    await g.ctx.close();
    return `encounter rate ${before} -> ${now}, still there after closing the tab 0.5s later`;
  },
  async storage_full() {
    if (NAME !== 'chromium') throw new NotJudged('only Chromium lets a test shrink the quota');
    const g = await start();
    await g.newGame(); await g.toSaveScreen();
    const cdp = await g.ctx.newCDPSession(g.page);
    await cdp.send('Storage.overrideQuotaForOrigin', { origin: new URL(url).origin, quotaSize: 1 });
    await g.page.waitForTimeout(8000);             // the browser remembers its free space for a while
    await g.save();
    await g.page.waitForTimeout(700);
    await g.page.screenshot({ path: `${SHOTS}/full.png` });
    if (g.has('Game saved to slot')) {
      const row = await stored(g.ctx);
      need(row && row.party > 0, 'said "saved" with the storage full, and the save is NOT there');
      throw new NotJudged('the browser took the save in spite of the quota, so "saved" was true');
    }
    need(g.has('the browser did not store slot'), 'said nothing at all');
    const why = g.lines.find((l) => l.includes('the browser did not store slot'));
    await g.ctx.close();
    return why.trim();
  },
  async no_storage() {
    const g = await start(() => {
      Object.defineProperty(window, 'indexedDB', { value: { open() { throw new DOMException('no', 'SecurityError'); }, databases: async () => [] } });
    });
    await g.newGame(); await g.toSaveScreen(); await g.save();
    await g.page.waitForTimeout(700);
    await g.page.screenshot({ path: `${SHOTS}/none.png` });
    need(!g.has('Game saved to slot'), 'said "saved" with no storage');
    need(g.has('the browser did not store slot'), 'said nothing at all');
    await g.ctx.close();
    return 'refused, and the game plays on';
  },
  // A phone can drop our connection while the tab is in the background.
  async connection_lost() {
    const g = await start(() => {
      window.__ours = [];
      const open = IDBFactory.prototype.open;
      IDBFactory.prototype.open = function (name, ...v) {
        const rq = open.call(this, name, ...v);
        if (name === '/userfs' && !v.length) rq.addEventListener('success', () => window.__ours.push(rq.result));
        return rq;
      };
    });
    await g.newGame(); await g.toSaveScreen();
    const n = await g.page.evaluate(() => { window.__ours.forEach((d) => d.close()); return window.__ours.length; });
    if (!n) throw new NotJudged('the store had opened no connection to close');
    await g.save();
    need(g.has('Game saved to slot'), 'the save was refused instead of retried');
    await g.page.close();
    const row = await stored(g.ctx);
    need(row && row.party > 0, 'said saved, but the row is not there');
    await g.ctx.close();
    return `closed ${n} connection(s) by hand; the save was stored on a new one`;
  },
};

let failed = 0; let open = 0;
for (const [name, run] of Object.entries(scenarios)) {
  if (ONLY && !ONLY.includes(name)) continue;
  try { console.log(`  ok    ${name}: ${await run()}`); }
  catch (e) {
    if (e instanceof NotJudged) { open++; console.log(`  ????  ${name}: NOT JUDGED, ${e.message}`); }
    else { failed++; console.log(`  FAIL  ${name}: ${e.message}`); }
  }
}
await browser.close(); outer.close();
console.log(`[web-save-check] ${NAME}: ${failed} failed, ${open} not judged`);
process.exit(failed ? 1 : open ? 3 : 0);
