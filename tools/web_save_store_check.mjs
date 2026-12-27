// Runs the JS inside src/save/WebSaveStore.gd against a small stand-in for IndexedDB: no browser, no engine.
// Usage: node tools/web_save_store_check.mjs --selftest   (exit 0 = every case held)
import { readFileSync } from 'node:fs';

const gd = readFileSync(new URL('../src/save/WebSaveStore.gd', import.meta.url), 'utf8');
const JS = /const JS := """([\s\S]*?)"""/.exec(gd)[1];
const PATH = '/userfs/godot/app_userdata/Game/saves/save_00.json';
const wait = (ms) => new Promise((r) => setTimeout(r, ms));

// `rows` is what survives the tab; a transaction reaches it only when it commits. `fault(kind, key)` may throw or name an abort.
function page(fault = () => {}, rows = new Map([['/userfs/engine', {}]]), nav = {}) {
  const win = { opens: 0 };
  let txs = 0;
  win.indexedDB = { open: () => {
    const rq = {};
    const n = ++win.opens;
    setTimeout(() => {
      const why = fault('open', n);
      if (why) { rq.error = { name: why }; rq.onerror({ preventDefault() {} }); return; }
      rq.result = { close() {}, transaction: () => {
        if (fault('transaction', n)) throw Object.assign(new Error('x'), { name: 'InvalidStateError' });
        const ops = []; let ended = false; const no = ++txs;
        const tx = { abort() { ended = true; }, commit() { if (fault('commit', n)) throw Object.assign(new Error('x'), { name: 'InvalidStateError' }); },
          objectStore: () => ({
            put(v, k) { if (fault('put', k)) throw Object.assign(new Error('x'), { name: 'DataError' }); ops.push(() => rows.set(k, v)); },
            delete(k) { ops.push(() => rows.delete(k)); },
            get(k) { const r = {}; ops.push(() => { r.result = rows.get(k); if (r.onsuccess) r.onsuccess(); }); return r; } }) };
        setTimeout(() => {
          if (ended) return;
          const abort = fault('end', n, no);
          if (abort) { tx.error = { name: abort }; if (tx.onabort) tx.onabort(); return; }
          ops.forEach((f) => f()); if (tx.oncomplete) tx.oncomplete();
        }, 5);
        return tx;
      } };
      rq.onsuccess();
    }, n === 1 ? 1 : 12);  // a reopen is slower than a commit, so a wrong early answer shows
    return rq;
  } };
  win.console = { log: (t) => win.logged.push(t) }; win.logged = [];
  win.navigator = nav;
  new Function('window', 'TextEncoder', 'console', JS)(win, TextEncoder, win.console);
  const said = [];
  win.cowirSaves.done = (id, ok, why) => said.push([id, ok, why]);
  return { win, rows, said, save: (id, text) => win.cowirSaves.store(id, PATH, text),
    text: () => (rows.has(PATH) ? new TextDecoder().decode(rows.get(PATH).contents) : null) };
}

const cases = {
  async 'a save is stored, in the engine row shape, before it is confirmed'() {
    const p = page(); p.save(1, '{"a":1}'); const early = p.said.length; await wait(30);
    const r = p.rows.get(PATH);
    return early === 0 && String(p.said) === '1,true,' && p.text() === '{"a":1}' && r.timestamp instanceof Date
      && r.mode === 33206 && r.contents instanceof Int8Array && p.rows.get('/userfs/godot/app_userdata/Game/saves').mode === 16895 && !p.rows.has('/userfs');
  },
  async 'a file row that cannot be put is never called saved'() {
    const p = page((k, key) => k === 'put' && key === PATH); p.save(1, 'x'); await wait(60);
    return p.said.length === 1 && p.said[0][1] === false && p.win.opens === 2 && p.text() === null;
  },
  async 'a commit that throws is never called saved'() {
    const p = page((k) => k === 'commit'); p.save(1, 'x'); await wait(60);
    return p.said.length === 1 && p.said[0][1] === false && p.text() === null;
  },
  async 'a dropped connection is reopened once'() {
    const p = page((k, n) => k === 'transaction' && n === 1); p.save(1, 'x'); await wait(60);
    return String(p.said) === '1,true,' && p.win.opens === 2 && p.text() === 'x';
  },
  async 'an aborted transaction is tried once more'() {
    const p = page((k, n) => (k === 'end' && n === 1 ? 'UnknownError' : '')); p.save(1, 'x'); await wait(60);
    return String(p.said) === '1,true,' && p.text() === 'x';
  },
  async 'a full storage is refused at once and the old save stays'() {
    const p = page((k) => (k === 'end' ? 'QuotaExceededError' : ''), new Map([[PATH, { contents: new TextEncoder().encode('old') }]]));
    p.save(1, 'new'); await wait(60);
    return String(p.said) === '1,false,QuotaExceededError' && p.win.opens === 1 && p.text() === 'old';
  },
  async 'no storage at all is refused'() {
    const p = page((k) => (k === 'open' ? 'SecurityError' : '')); p.save(1, 'x'); await wait(30);
    return String(p.said) === '1,false,SecurityError';
  },
  async 'an old save retried late does not replace a newer one'() {
    const p = page((k, n, no) => (k === 'end' && no === 1 ? 'UnknownError' : '')); p.save(1, 'old'); await wait(3); p.save(2, 'new'); await wait(80);
    return p.text() === 'new';
  },
  async 'quick writes to one file end with the newest'() {
    const p = page((k, n, no) => (k === 'end' && no % 3 === 0 ? 'UnknownError' : ''));  // every third one breaks and is retried
    for (let i = 1; i <= 20; i++) { p.save(i, 'v' + i); if (i % 4 === 0) await wait(2); }
    await wait(200);
    return p.text() === 'v20' && p.said.length === 20 && p.said.every((s) => s[1]);
  },
  async 'the browser is asked once to keep saves, after the first one is stored'() {
    let asks = 0;
    const nav = { storage: { persisted: async () => false, persist: async () => { asks++; return true; } } };
    const p = page(undefined, undefined, nav); const before = asks;
    p.save(1, 'a'); await wait(30); p.save(2, 'b'); await wait(30);
    return before === 0 && asks === 1 && p.win.logged.length === 1 && p.win.logged[0].includes('will keep');
  },
  async 'a browser that already keeps them is not asked again'() {
    let asks = 0;
    const p = page(undefined, undefined, { storage: { persisted: async () => true, persist: async () => { asks++; return true; } } });
    p.save(1, 'a'); await wait(30);
    return asks === 0 && p.win.logged[0].includes('will keep');
  },
  async 'Firefox is never asked, a refusal and a failure change nothing'() {
    let asks = 0;
    const st = { persisted: async () => false, persist: async () => { asks++; throw new Error('no'); } };
    const failing = page(undefined, undefined, { storage: st }); failing.save(1, 'a'); await wait(30);
    const none = page(); none.save(1, 'a'); await wait(30);
    const fox = page(undefined, undefined, { storage: st }); fox.win.mozInnerScreenX = 0; fox.save(1, 'a'); await wait(30);
    return asks === 1 && [failing, none, fox].every((p) => String(p.said) === '1,true,' && p.text() === 'a');
  },
  async 'a refused save asks for nothing'() {
    let asks = 0;
    const p = page((k) => (k === 'end' ? 'QuotaExceededError' : ''), undefined, { storage: { persisted: async () => false, persist: async () => { asks++; return true; } } });
    p.save(1, 'a'); await wait(30);
    return asks === 0;
  },
  async 'a deleted save stays deleted'() {
    const p = page(); p.save(1, 'x'); await wait(30); p.win.cowirSaves.forget(PATH); await wait(600);
    return p.text() === null;
  },
};

if (process.argv[2] === '--selftest') {
  let bad = 0, threw = '';
  const caught = (e) => { threw = threw || String((e && e.message) || e); };
  process.on('uncaughtException', caught).on('unhandledRejection', caught);  // the store's own timers and promises
  for (const [name, run] of Object.entries(cases)) {
    threw = '';
    const ok = await run().catch((e) => { caught(e); return false; });
    await wait(0);  // a late rejection belongs to this case, not the next
    if (!ok || threw) bad++;
    console.log(`  ${ok && !threw ? 'ok   ' : 'FAIL '} ${name}${threw ? ` (threw: ${threw})` : ''}`);
  }
  console.log(`[web-save-store] ${Object.keys(cases).length - bad} ok / ${bad} FAIL`);
  process.exit(bad ? 1 : 0);
}
console.log('usage: node tools/web_save_store_check.mjs --selftest');
process.exit(2);
