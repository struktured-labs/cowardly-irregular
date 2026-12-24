// Names every request a web build makes to the player's own machine or home network.
// Chrome 142+ asks the player's permission for those, so a boot must make none (#1059 stopped one to localhost:11434).
// Usage: import { watchPrivateRequests }; or `node tools/web_private_requests.mjs --selftest`.
import { realpathSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

export function isPrivateHost(host) {
  const h = host.toLowerCase().replace(/^\[|\]$/g, '').replace(/\.$/, '');
  if (h === 'localhost' || h.endsWith('.localhost') || h.endsWith('.local')) return true;
  if (h === '::1' || /^f[cd][0-9a-f]{2}:/.test(h) || /^fe[89ab][0-9a-f]:/.test(h)) return true;
  const m = h.match(/^(\d+)\.(\d+)\.(\d+)\.(\d+)$/);
  if (!m) return false;
  const [a, b] = [Number(m[1]), Number(m[2])];
  return a === 127 || a === 10 || a === 0 || (a === 192 && b === 168) || (a === 172 && b >= 16 && b <= 31) || (a === 169 && b === 254);
}

// True for a private address that is not the server the game itself came from.
export function isStray(requestUrl, gameUrl) {
  let u;
  try { u = new URL(requestUrl); } catch { return false; }
  if (!/^(https?|wss?):$/.test(u.protocol)) return false;
  return u.host !== new URL(gameUrl).host && isPrivateHost(u.hostname);
}

// Call before goto(); returns the Set it fills. Works on a page or a browser context.
export function watchPrivateRequests(target, gameUrl) {
  const seen = new Set();
  target.on('request', (r) => { if (isStray(r.url(), gameUrl)) seen.add(r.url().split('?')[0]); });
  return seen;
}

// Real paths, so a symlink or a space in the path cannot skip the selftest and exit 0.
if (process.argv[2] === '--selftest' && import.meta.url === pathToFileURL(realpathSync(process.argv[1])).href) {
  const game = 'http://127.0.0.1:8371';
  const cases = [
    ['http://localhost:11434/api/tags', true], ['http://127.0.0.1:11434/x', true], ['http://[::1]:80/', true],
    ['http://192.168.1.5/', true], ['http://10.0.0.2:9/', true], ['http://172.16.0.1/', true], ['http://172.31.9.9/', true],
    ['http://169.254.1.1/', true], ['ws://box.local/', true], ['http://[fd00::1]/', true], ['http://[fe80::1]/', true],
    ['http://127.0.0.1:8371/index.pck', false], ['https://html-classic.itch.zone/x', false], ['http://172.32.0.1/', false],
    ['http://192.169.1.1/', false], ['http://11.0.0.1/', false], ['https://localhost.example.com/', false], ['https://fdic.gov/', false],
    ['blob:http://127.0.0.1:8371/abc', false], ['data:text/plain,hi', false], ['not a url', false],
  ];
  let bad = 0;
  for (const [u, want] of cases) if (isStray(u, game) !== want) { bad++; console.log(`FAIL ${u}: want ${want}`); }
  const handlers = [];
  const seen = watchPrivateRequests({ on: (e, f) => e === 'request' && handlers.push(f) }, game);
  for (const u of ['http://localhost:11434/api/tags?a=1', 'http://localhost:11434/api/tags?a=2', game + '/index.js']) handlers[0]({ url: () => u });
  if ([...seen].join() !== 'http://localhost:11434/api/tags') { bad++; console.log('FAIL watch: ' + [...seen].join()); }
  console.log(`[web-private-requests] selftest ${cases.length + 1 - bad} ok / ${bad} FAIL`);
  process.exit(bad ? 1 : 0);
}
