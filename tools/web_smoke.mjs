// Web-boot smoke: executes the ACTUAL WASM build in headless chromium.
// PASS = the Godot engine banner appears in console within the budget and
// no page error / fatal console error fires. Screenshot always saved.
// Usage: node tools/web_smoke.mjs [url] (default http://127.0.0.1:8371)
// playwright is imported from an absolute path (PW_MODULE) so no project-local
// install is needed — ESM ignores NODE_PATH, so the runner passes a file:// URL.
const pwModule = process.env.PW_MODULE || 'playwright';
const { chromium } = await import(pwModule);
const { readFileSync, writeFileSync } = await import('node:fs');
const { watchPrivateRequests } = await import('./web_private_requests.mjs');

// Save's row index is DERIVED from OverworldMenu.gd, not hardcoded. It was 15,
// then the Lens screen (3a3e2d13, 2026-07-27) inserted a row at 7 and pushed Save
// to 16 — every deploy since was BLOCKED at stage 4, landing on World Map, and
// nobody saw it because nobody deployed. A literal row number is a coincidental
// value: it goes red on a correct change and teaches you to bump the number.
function saveRowIndex() {
  const src = readFileSync(new URL('../src/ui/OverworldMenu.gd', import.meta.url), 'utf8');
  const ids = [...src.matchAll(/\{"id":\s*"([a-z_0-9]+)",\s*"label":/g)].map((m) => m[1]);
  const i = ids.indexOf('save');
  if (ids.length < 10 || i < 0) {
    throw new Error(`web_smoke: could not derive the Save row from OverworldMenu.gd `
      + `(parsed ${ids.length} rows, save at ${i}) — the row-list shape changed; `
      + `fix this parse rather than reverting to a hardcoded index`);
  }
  return i;
}
const SAVE_ROW = saveRowIndex();

const url = process.argv[2] || 'http://127.0.0.1:8371';
const BOOT_BUDGET_MS = 45000;
// Worker activation budget. `ready` normally resolves during stage 1's boot settle;
// this only has to cover a loaded box, not a cold fetch.
const SW_BUDGET_MS = 30000;
// Resuming a save re-boots the engine AND loads game state, so it needs its own budget.
const LOAD_BUDGET_MS = Number(process.env.WEB_SMOKE_LOAD_BUDGET_MS || 45000);
const FATAL = /RuntimeError|abort\(|out of memory|failed to (load|instantiate|fetch)|wasm.*error|Unable to load/i;

const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1280, height: 720 } });
const strays = watchPrivateRequests(page, url);

// ⛔ HIDE THE HOST'S CONTROLLERS — the web twin of run_tests.sh's /dev/input jail.
// Chromium's Gamepad API reads REAL pads on this box (/dev/input/js0 is readable by this
// user). .488's web channel went RED twice while struktured played a playtest on his 8BitDo:
// the menu footer switched to Ⓐ/Ⓑ glyphs, an overworld "[INTERACT] Nothing found" appeared,
// and stage 4's cursor landed in LENSES clamped on its last row instead of on Save. The same
// build then passed 3/3 with the pad idle. His presses were reaching the gate's game.
// Registered before any page script: a capture-phase listener swallows gamepadconnected and
// getGamepads() answers [], so godot never sees a pad. Init scripts survive page.reload().
// WEB_SMOKE_FAKE_PAD=1 injects a synthetic pad that taps SOUTH+EAST (cancel/accept) every
// ~700ms: the control that proves this block is load-bearing. With WEB_SMOKE_SEE_PADS=1 the
// hide is skipped, so FAKE_PAD alone must turn the smoke RED, and FAKE_PAD + hide must not.
const SEE_PADS = process.env.WEB_SMOKE_SEE_PADS === '1';
if (process.env.WEB_SMOKE_FAKE_PAD === '1') {
  await page.addInitScript(() => {
    const t0 = performance.now();
    const btn = (p) => ({ pressed: p, touched: p, value: p ? 1 : 0 });
    const pad = () => {
      const on = Math.floor((performance.now() - t0) / 350) % 2 === 1;
      return { id: 'smoke-fake-pad (STANDARD GAMEPAD)', index: 0, connected: true, mapping: 'standard',
        timestamp: performance.now(), axes: [0, 0, 0, 0],
        buttons: Array.from({ length: 17 }, (_, i) => btn(on && (i === 0 || i === 1))) };
    };
    Object.defineProperty(navigator, 'getGamepads', { configurable: true, value: () => [pad()] });
    setTimeout(() => window.dispatchEvent(Object.assign(new Event('gamepadconnected'), { gamepad: pad() })), 1500);
  });
}
if (!SEE_PADS) {
  await page.addInitScript(() => {
    window.addEventListener('gamepadconnected', (e) => e.stopImmediatePropagation(), true);
    Object.defineProperty(navigator, 'getGamepads', { configurable: true, value: () => [] });
  });
}
console.log(`[WEB-SMOKE] host pads: ${SEE_PADS ? 'VISIBLE (WEB_SMOKE_SEE_PADS=1)' : 'hidden (getGamepads -> [])'}`
  + (process.env.WEB_SMOKE_FAKE_PAD === '1' ? ' · synthetic pad INJECTED (control)' : ''));
let booted = false;
let saved = false;
let loaded = false;
let menuOpened = false;
const errors = [];
// Every console line with its time. .933's web publish stopped on "no Game loaded from slot" and the log could not say
// whether the title had offered Continue: the lines that said so ("New Game selected") were never kept.
const T0 = Date.now();
const consoleLines = [];
const stamp = () => ((Date.now() - T0) / 1000).toFixed(1).padStart(6) + 's';
const mark = (text) => consoleLines.push(stamp() + ' ---- ' + text);
let newGames = 0;
// Non-fatal error budget: godot ERROR/SCRIPT ERROR lines that reach the JS
// console without matching FATAL. Not gating (variance), but the summary
// makes web-only error spam visible in every deploy log.
const softErrors = new Map();
page.on('console', (msg) => {
  const t = msg.text();
  consoleLines.push(stamp() + ' ' + t);
  if (t.includes('[GAME] New Game selected')) newGames++;
  if (t.includes('Godot Engine v')) booted = true;
  if (t.includes('Game saved to slot')) saved = true;
  if (t.includes('Game loaded from slot')) loaded = true;
  if (t.includes('[MENU] Overworld menu opened')) menuOpened = true;
  if (msg.type() === 'error' && FATAL.test(t)) errors.push('console: ' + t.slice(0, 300));
  else if (/ERROR|SCRIPT ERROR|WARNING/.test(t) && !/Godot Engine|Feature/.test(t)) {
    const key = t.slice(0, 120);
    softErrors.set(key, (softErrors.get(key) || 0) + 1);
  }
});
page.on('pageerror', (e) => errors.push('pageerror: ' + String(e).slice(0, 300)));

await page.goto(url, { waitUntil: 'domcontentloaded', timeout: 30000 });
const start = Date.now();
while (!booted && errors.length === 0 && Date.now() - start < BOOT_BUDGET_MS) {
  await page.waitForTimeout(500);
}
// settle a few seconds past boot so early-frame fatals surface
if (booted) await page.waitForTimeout(6000);
await page.screenshot({ path: 'tmp/web_smoke.png' });

// Stage 2: drive INTO the game — the web-only bug surface (IndexedDB saves,
// audio worklets, input pipeline) lives past the title screen. Fresh browser
// context has no saves, so Enter lands on NEW GAME; the prologue starts.
if (booted && errors.length === 0) {
  await page.keyboard.press('Enter');   // Press Start
  await page.waitForTimeout(2000);
  await page.keyboard.press('Enter');   // confirm first menu row (New Game)
  // 12s of scene load. NOT a prologue: `_on_title_new_game` ends "Go straight to exploration —
  // prologue triggers on first Theron interaction" (GameLoop.gd:2060), so a New Game lands on the
  // overworld with no cutscene. The old comment here said "prologue cutscene", and that stale word
  // is why this gate's green history was read as evidence that stage 3 can clear a cutscene. It is
  // not: since the prologue moved, NOTHING in this path has put one up, so the retry loop below has
  // not been exercised against one since v3.33.199.
  await page.waitForTimeout(12000);
  await page.screenshot({ path: 'tmp/web_smoke_ingame.png' });
}

// Stage 3: open the overworld menu (Escape = ui_menu) — UI chrome is where
// theme fonts/symbols render, so this screenshot is the font-chain + menu
// layout regression surface. Escape (not Enter) so no NPC interaction fires.
// RETRY LOOP (v3.33.199 post-mortem): the fixed 12s prologue window busted as
// the pck grew — Escape landed mid-cutscene, did nothing, and stage 4's arrows
// walked the character into an encounter. Now we press Escape until the
// engine-side "[MENU] Overworld menu opened" line confirms, up to ~24s.
// ⛔ A TAP CANNOT SKIP A CUTSCENE, SO MORE TAPS ARE NOT MORE PROGRESS. CutsceneDirector skips on
// ui_cancel HELD for SKIP_THRESHOLD = 1.5s, accumulated in _process and reset to 0 on any frame the
// key is not down (CutsceneDirector.gd:280-295) — `keyboard.press()` is down+up in one go, so it
// contributes nothing and twelve of them contribute nothing twelve times. (@cowir-controller
// measured the threshold, @cowir-main relayed it.)
//
// ⚠️ A tap is not INERT, though, and the distinction matters for the failure text: while the
// dialogue box is up, ui_cancel reaches CutsceneDialogue._input and calls _finish_dialogue(), which
// ends the CURRENT queue (CutsceneDialogue.gd:1279). So taps walk a dialogue-only scene forward one
// step at a time and are defeated by a Director-driven one. "Never clears a cutscene" is true of the
// Director's skip and false of the box.
//
// THE ORDERING: TAPS FIRST, AND THE HOLD ONLY AFTER THEY FAIL. Two independent reasons, and the
// second outlives the first — @cowir-controller has landed `lane/a-held-escape-is-one-press`
// (df44b4476), which adds the missing `not event.is_echo()` to that Escape branch.
//
// 1. UNTIL THAT FOLDS: OverworldMenu.is_toggle_event's Escape branch has no is_echo() guard
//    (`if event is InputEventKey and event.pressed: return event.keycode == KEY_ESCAPE`), so a
//    HELD Escape re-fires the toggle at OS key-repeat rate and can open and close the menu an
//    EVEN number of times — leaving it shut with "[MENU] Overworld menu opened" already printed,
//    which stage 4 would then drive blind. Once df44b4476 is in the tree, a held Escape is one
//    toggle and this reason is gone.
// 2. AFTER IT FOLDS, THE ORDERING STAYS, because the reason that matters is not about echo at
//    all: the hold is a NEW input shape on a path that 400+ publishes have passed with taps. Put
//    it first and every green publish starts taking a code path none of them has taken. Behind
//    the taps it is reachable only where the gate was already going to RED, so it cannot cost a
//    passing publish — which is the only ordering a deploy gate should accept.
//
// ⚠️ WHAT I DO NOT KNOW, AND WHY 12 STAYS 12: how many taps the normal path actually needs. It has
// never needed a hold, so the count is somewhere in 1..12 and the log never said. Tightening the
// pre-hold budget to reach a cutscene faster would trade a known-good path for a faster failure
// path on a guess, so the count is PRINTED below instead, and the next person can tighten it with
// a number. Measuring before tuning, rather than tuning and then measuring the result.
// FIRST DATA POINT, .660 build, idle box: "menu opened after 2 Escape tap(s)". One sample, so it
// bounds nothing yet — but 2 of 12 is where the slack is, and a few more publishes make 5 a
// defensible budget. Do not tighten on this line alone.
if (booted && errors.length === 0) {
  let holds = 0, taps = 0;
  for (let tries = 0; tries < 12 && !menuOpened; tries++) {
    await page.keyboard.press('Escape');
    taps++;
    await page.waitForTimeout(2000);
  }
  // Only a cutscene (or a wedge) gets us here. HOLD past SKIP_THRESHOLD, then tap for the menu.
  for (let round = 0; round < 2 && !menuOpened; round++) {
    await page.keyboard.down('Escape');
    await page.waitForTimeout(1700);        // > 1.5s, with margin for a slow frame under load
    await page.keyboard.up('Escape');
    holds++;
    await page.waitForTimeout(1000);
    for (let tries = 0; tries < 3 && !menuOpened; tries++) {
      await page.keyboard.press('Escape');
      taps++;
      await page.waitForTimeout(1500);
    }
  }
  await page.screenshot({ path: 'tmp/web_smoke_menu.png' });
  if (!menuOpened) errors.push(`stage3: overworld menu never opened after ${taps} Escape tap(s) `
    + `and ${holds} hold(s) of 1700ms (a hold past CutsceneDirector's 1.5s skip threshold) — `
    + `input locked, a cutscene that neither a tap nor a hold dismisses, or the menu print removed`);
  else if (holds > 0) console.log(`[WEB-SMOKE] stage3 needed ${holds} Escape HOLD(s) and ${taps} tap(s) — something had the screen; a tap-only gate would have failed here`);
  else console.log(`[WEB-SMOKE] stage3: menu opened after ${taps} Escape tap(s), no hold needed`);
}

// Save files as the BROWSER holds them: { path: time written } from the engine's IndexedDB store. The game printing
// "Game saved" only means its in-memory file system has it; a tab closed before it lands here loses the save.
const storedSaves = () => page.evaluate(async () => {
  if (!(await indexedDB.databases()).some((d) => d.name === '/userfs')) return {};
  return new Promise((resolve) => {
    const open = indexedDB.open('/userfs');
    open.onerror = () => resolve({});
    open.onsuccess = () => {
      const db = open.result;
      if (!db.objectStoreNames.contains('FILE_DATA')) { db.close(); resolve({}); return; }
      const out = {};
      const st = db.transaction('FILE_DATA', 'readonly').objectStore('FILE_DATA');
      // Keys in one answer, not a cursor: a cursor takes a turn per file, seconds of its own in a slow browser.
      const keys = st.getAllKeys();
      keys.onerror = () => { db.close(); resolve(out); };
      keys.onsuccess = () => {
        for (const k of keys.result) {
          if (/\/saves\/save_\d+\.json$/.test(String(k))) st.get(k).onsuccess = (e) => { out[k] = +new Date(e.target.result.timestamp); };
        }
        st.transaction.oncomplete = () => { db.close(); resolve(out); };
      };
    };
  });
});
const SAVE_STORE_BUDGET_MS = Number(process.env.WEB_SMOKE_SAVE_STORE_BUDGET_MS || 30000);

// Stage 4: save → reload → Continue. THE web-only stakes path: user:// on
// web is IndexedDB with async flush — if the flush never lands, players
// lose their saves on tab close and no desktop test can catch it.
// Menu is open from stage 3 with the cursor on row 0; Save's row is derived above.
if (booted && errors.length === 0) {
  console.log(`[WEB-SMOKE] Save is row ${SAVE_ROW} (derived from OverworldMenu.gd)`);
  for (let i = 0; i < SAVE_ROW; i++) {
    await page.keyboard.press('ArrowDown');
    await page.waitForTimeout(120);
  }
  await page.keyboard.press('Enter');        // open the save screen
  await page.waitForTimeout(1500);
  const storedBefore = await storedSaves();
  const tSave = Date.now();
  mark('Enter on the save slot');
  await page.keyboard.press('Enter');        // save to slot 1 (empty, no confirm)
  let stored = '';
  // WEB_SMOKE_BLIND_SAVE_WAIT_MS=N reloads N ms after the press without looking: the control that brings the old failure back.
  const blind = process.env.WEB_SMOKE_BLIND_SAVE_WAIT_MS;
  if (blind !== undefined) await page.waitForTimeout(Number(blind));
  // Wait for the file itself: this was a flat 4 s, a guess about the browser's write that a loaded box can outlast.
  while (blind === undefined && !stored && Date.now() - tSave < SAVE_STORE_BUDGET_MS) {
    await page.waitForTimeout(100);
    const now = await storedSaves();
    stored = Object.keys(now).find((k) => now[k] !== storedBefore[k]) || '';
    if (!saved && Date.now() - tSave > 10000) break;
  }
  const storeMs = Date.now() - tSave;
  mark(stored ? `${stored} is in IndexedDB` : 'no save file reached IndexedDB');
  if (stored) console.log(`[WEB-SMOKE] the save reached the browser's storage ${storeMs}ms after the press (${stored})`);
  else if (blind !== undefined) console.log(`[WEB-SMOKE] blind reload ${blind}ms after the press`);
  else if (saved) errors.push(`stage4: the game printed "Game saved" but no save file reached IndexedDB in ${storeMs}ms -- `
    + 'a player who closes the tab loses the save');
  await page.screenshot({ path: 'tmp/web_smoke_save.png' });
  if (!saved) errors.push(`stage4: no "Game saved to slot" console line after ${SAVE_ROW} ArrowDowns `
    + `(row derived from OverworldMenu.gd) — check tmp/web_smoke_save.png for which screen it landed on; `
    + `if that is not the save screen the row list and the cursor disagree, otherwise the save was refused`);
}
if (booted && errors.length === 0 && saved) {
  // Stage 4b: the web build is a PWA since v3.33.334-alpha. index.service.worker.js
  // caches index.pck -- 175 MB, and chromium's per-entry HTTP cache line is 160 MiB,
  // so WITHOUT the worker a returning player re-downloads 167 MiB every single visit.
  // NOTHING gated that: the worker is not a file this suite ever looked at, so a
  // registration that silently stopped happening (shell edit, export-preset flag,
  // engine upgrade) would leave every other arm here green and cost every returning
  // player the whole pck, forever, with no red anywhere.
  //
  // The reload below is the one navigation in this suite a worker can take over, so
  // the check belongs here. Measured 2026-09-13 against the live v3.33.345-alpha web
  // build, both directions on one rig:
  //     with index.service.worker.js  -> controlled=true   pck deliveryType=cache   0 B
  //     with it removed               -> controlled=false  pck=network  175,081,884 B
  // `ready` resolves on activation, which is why it is awaited BEFORE the reload --
  // a worker only takes control of a page it did not itself start on.
  const swReady = await page.evaluate(async (budget) => {
    if (!('serviceWorker' in navigator)) return 'unsupported';
    return Promise.race([
      navigator.serviceWorker.ready.then(() => 'ready'),
      new Promise((r) => setTimeout(() => r('timeout'), budget)),
    ]);
  }, SW_BUDGET_MS);
  booted = false;
  await page.reload({ waitUntil: 'domcontentloaded' });
  const t0 = Date.now();
  while (!booted && errors.length === 0 && Date.now() - t0 < BOOT_BUDGET_MS) {
    await page.waitForTimeout(500);
  }
  // Ask the CACHE STORE whether the pck is in it. Do NOT ask resource timing: once a
  // worker controls the page, `transferSize` is 0 and `deliveryType` reads 'cache' for
  // ANYTHING the worker returns, including a straight network passthrough. Measured
  // 2026-09-13 -- a worker with index.pck deleted from CACHEABLE_FILES still reported
  // `cache 0B` to the page, so a transferSize check here is unfalsifiable: it restates
  // `controller != null` and cannot see the failure it claims to catch.
  const sw = await page.evaluate(async () => {
    const out = { controlled: !!navigator.serviceWorker.controller, pck: 'no-cache-api' };
    if (!('caches' in window)) return out;
    out.pck = 'absent';
    for (const name of await caches.keys()) {
      const cache = await caches.open(name);
      for (const req of await cache.keys()) {
        if (req.url.endsWith('index.pck')) { out.pck = 'cached'; return out; }
      }
    }
    return out;
  });
  const pckDesc = sw.pck;
  console.log('[WEB-SMOKE] service worker: ready=' + swReady + ' controls-reload=' + sw.controlled
    + ' pck=' + pckDesc);
  if (swReady !== 'ready' || !sw.controlled) {
    errors.push('stage4b: the PWA service worker did not take over the reload (ready=' + swReady
      + ', controller=' + sw.controlled + '). index.service.worker.js is what keeps the 175 MB pck '
      + 'out of every returning visit -- chromium will not hold it in the HTTP cache (160 MiB '
      + 'per-entry line), so without the worker every returning player re-downloads it. Check that '
      + 'the web export still emits index.service.worker.js and that the shell still registers it.');
  } else if (sw.pck !== 'cached') {
    // Controlled but still paying: the worker is alive and NOT holding the pck, which is
    // the only reason it exists. This arm is reachable -- it was exercised by serving the
    // real build with index.pck struck from CACHEABLE_FILES, where the worker registers,
    // activates and controls the reload exactly as normal.
    errors.push('stage4b: the service worker controls the page but index.pck is NOT in the cache '
      + 'store (' + pckDesc + '). The worker is running and not holding the one file it exists to '
      + 'hold, so returning players still pay 167 MiB a visit -- check CACHEABLE_FILES in '
      + 'index.service.worker.js.');
  }
  if (booted) {
    // The title before anything is pressed: whether it offers CONTINUE is what every other picture here cannot show.
    await page.waitForTimeout(3000);
    await page.screenshot({ path: 'tmp/web_smoke_title.png' });
    console.log('[WEB-SMOKE] saves in the browser after the reload: ' + (Object.keys(await storedSaves()).join(', ') || 'none'));
    const newGamesBefore = newGames;
    mark('first Enter after the reload');
    // RETRY THE PRESSES, don't time them. These were two flat sleeps (5 s, then 2 s) and
    // the sequence is press-start THEN continue -- so if the title is not interactive at
    // 5 s, the first Enter is swallowed, the second one merely dismisses Press Start, and
    // Continue is never activated. Measured 2026-08-22: 3 failures in 5 runs at ~1.5
    // load/core, and tmp/web_smoke_resume.png showed the title screen with BOTH the menu
    // and the "PRESS START" overlay visible -- i.e. mid-transition, save intact,
    // "CONTINUE  Slot 1 - The Beginning - Overworld" rendered right there on screen.
    // The old failure text blamed "IndexedDB persistence is broken"; the screenshot
    // disproves that -- the save had persisted and been detected every time.
    // Pressing until the load actually happens is robust to however long boot takes.
    const tPress = Date.now();
    let presses = 0;
    while (!loaded && Date.now() - tPress < LOAD_BUDGET_MS) {
      await page.keyboard.press('Enter');
      presses++;
      await page.waitForTimeout(1500);
    }
    console.log('[WEB-SMOKE] resume took ' + presses + ' Enter press(es), '
      + (Date.now() - tPress) + 'ms');
    // POLL, don't sleep. This was a flat 9 s wait, which is a wall-clock guess about how
    // long a WASM load takes -- and on a loaded box it is wrong. Measured 2026-08-22 at
    // ~1.9 load/core (ffprobe + chrome-headless from other projects on this machine):
    // 3 FAILURES IN 5 RUNS, all of them this line, on a build whose save works fine.
    // The message asserted "IndexedDB persistence is broken", so the instrument's own
    // timeout budget was reported as a specific product defect -- and deploy_web.sh
    // retries only once, so a 60%-per-run failure rate blocks a legitimate deploy ~36%
    // of the time while naming the wrong cause.
    // The boot check 10 lines up already polls against BOOT_BUDGET_MS; this now matches it.
    const tLoad = Date.now();
    while (!loaded && Date.now() - tLoad < LOAD_BUDGET_MS) {
      await page.waitForTimeout(500);
    }
    const loadWaitMs = Date.now() - tLoad;
    await page.screenshot({ path: 'tmp/web_smoke_resume.png' });
    if (loaded) {
      console.log('[WEB-SMOKE] save resumed after ' + loadWaitMs + 'ms (budget ' + LOAD_BUDGET_MS + 'ms)');
    } else {
      errors.push('stage4: no "Game loaded from slot" after ' + presses + ' Enter press(es) over '
        + LOAD_BUDGET_MS + 'ms. ' + (newGames > newGamesBefore ? 'The title started a NEW GAME, so it offered no Continue '
        + '(tmp/web_smoke_title.png): the save was not there to resume. ' : '')
        + 'Console: tmp/web_smoke_console.log. Check tmp/web_smoke_resume.png: if it shows CONTINUE with a slot '
        + 'subtitle then the save DID persist and this is an input/transition problem, not '
        + 'IndexedDB.');
    }
  } else if (errors.length === 0) {
    errors.push('stage4: engine never re-booted after page reload');
  }
}
// Stage 4c (#578, made opt-in in .879): a Tesla UA no longer gets the low-memory worker. With it the
// pck and wasm were never cached, every visit re-downloaded ~308 MB, and the car froze on the load
// screen. 4c-tesla: a Tesla UA at the plain URL gets the normal caching worker and keeps the big files.
// 4c-optin: the same UA at ?lowmem=1 still gets the ?lowmem=1 worker, which stores no pck/wasm.
const TESLA_UA = 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) '
  + 'Chrome/140.0.7339.207 Safari/537.36 Tesla/2026.26.100.1';
if (errors.length === 0 && booted && loaded) {
  await page.close();
  const optUrl = url + (url.indexOf('?') < 0 ? '?' : '&') + 'lowmem=1';
  for (const [stage, target, wantLow] of [['4c-tesla', url, false], ['4c-optin', optUrl, true]]) {
    const ctx = await browser.newContext({ viewport: { width: 1280, height: 720 }, userAgent: TESLA_UA });
    const tp = await ctx.newPage();
    if (!SEE_PADS) {
      await tp.addInitScript(() => {
        window.addEventListener('gamepadconnected', (e) => e.stopImmediatePropagation(), true);
        Object.defineProperty(navigator, 'getGamepads', { configurable: true, value: () => [] });
      });
    }
    let up = false;
    tp.on('console', (m) => { if (m.text().includes('Godot Engine v')) up = true; });
    tp.on('pageerror', (e) => errors.push(stage + ' pageerror: ' + String(e).slice(0, 300)));
    const waitUp = async () => {
      const t = Date.now();
      while (!up && Date.now() - t < BOOT_BUDGET_MS) await tp.waitForTimeout(500);
      return up;
    };
    await tp.goto(target, { waitUntil: 'domcontentloaded', timeout: 30000 });
    const first = await waitUp();
    const ready = await tp.evaluate(async (budget) => Promise.race([
      navigator.serviceWorker.ready.then(() => 'ready'),
      new Promise((r) => setTimeout(() => r('timeout'), budget)),
    ]), SW_BUDGET_MS);
    up = false;
    await tp.reload({ waitUntil: 'domcontentloaded' });
    const second = await waitUp();
    await tp.waitForTimeout(3000);
    const t = await tp.evaluate(async () => {
      const reg = await navigator.serviceWorker.getRegistration();
      const out = { controlled: !!navigator.serviceWorker.controller,
        script: (reg && reg.active && reg.active.scriptURL) || '', big: [] };
      for (const name of await caches.keys()) {
        const cache = await caches.open(name);
        for (const req of await cache.keys()) {
          if (/\.(pck|wasm)$/.test(req.url)) out.big.push(req.url.split('/').pop());
        }
      }
      return out;
    });
    await ctx.close();
    const low = /[?&]lowmem=1\b/.test(t.script);
    console.log('[WEB-SMOKE] ' + stage + ' worker: booted=' + first + '/' + second + ' ready=' + ready
      + ' controls-reload=' + t.controlled + ' lowmem=' + low + ' big-files-cached=[' + t.big.join(',') + ']');
    if (!first || !second) {
      errors.push(stage + ': the game did not boot ' + (first ? 'after the reload' : 'at all') + ' under a Tesla user agent');
    } else if (ready !== 'ready' || !t.controlled || low !== wantLow) {
      errors.push(stage + ': want a ' + (wantLow ? '?lowmem=1' : 'normal caching') + ' worker controlling the reload '
        + '(ready=' + ready + ', controlled=' + t.controlled + ', script=' + t.script + '). '
        + 'web/shell.html cowirLowMemoryDevice() decides this from the page URL before the Engine is built.');
    } else if (wantLow && t.big.length) {
      errors.push(stage + ': a ?lowmem=1 tab holds ' + t.big.join(', ') + ' in Cache Storage -- check the '
        + 'COWIR_LOW_MEMORY gate pck_split_web_music.py writes into index.service.worker.js.');
    } else if (!wantLow && t.big.indexOf('index.pck') < 0) {
      errors.push(stage + ': a Tesla tab at the plain URL did not cache index.pck, so every visit re-downloads '
        + 'it (big-files-cached=[' + t.big.join(',') + ']). That is the .878 Tesla load-screen freeze.');
    }
  }
}
await browser.close();
writeFileSync('tmp/web_smoke_console.log', consoleLines.join('\n') + '\n');

// Chrome 142+ asks a player's permission before a public page may reach their own machine, so nothing here may try to.
if (strays.size) errors.push('the page called the player\'s own machine or network: ' + [...strays].join(', '));
else console.log('[WEB-SMOKE] private-network requests: none');

if (errors.length) {
  console.log('[WEB-SMOKE] FAIL — ' + errors.length + ' fatal(s):');
  for (const e of errors) console.log('  ' + e);
  process.exit(1);
}
if (!booted) {
  console.log('[WEB-SMOKE] FAIL — engine banner never appeared within ' + BOOT_BUDGET_MS + 'ms');
  process.exit(2);
}
const softTotal = [...softErrors.values()].reduce((a, b) => a + b, 0);
if (softTotal > 0) {
  const top = [...softErrors.entries()].sort((a, b) => b[1] - a[1]).slice(0, 3);
  console.log('[WEB-SMOKE] soft-error budget: ' + softTotal + ' non-fatal console error line(s), top offenders:');
  for (const [line, n] of top) console.log('[WEB-SMOKE]   ' + n + 'x ' + line);
} else {
  console.log('[WEB-SMOKE] soft-error budget: clean (0 non-fatal console errors)');
}
console.log('[WEB-SMOKE] PASS — boot + gameplay + menu + save/reload/continue, no fatals (tmp/web_smoke{,_ingame,_menu,_save,_resume}.png)');
