// node tools/make-gif.cjs <folder of PNG frames> <out.gif>: a small looping GIF writer.
const fs = require('fs'), path = require('path'), png = require('./png.cjs');
const [, , dir, out] = process.argv, DELAY = 8; // hundredths of a second
const files = fs.readdirSync(dir).filter((f) => /^\d+\.png$/.test(f)).sort();
const load = (f) => png.read(path.join(dir, f)), first = load(files[0]), W = first.w, H = first.h;

// Shared palette: count colours across the film, then split the busiest box until 255 remain.
const count = new Map();
for (let k = 0; k < files.length; k += 6) { const d = load(files[k]).data; for (let i = 0; i < d.length; i += 4) { const c = (d[i] << 16) | (d[i + 1] << 8) | d[i + 2]; count.set(c, (count.get(c) || 0) + 1); } }
const ch = (c, k) => (c >> (16 - 8 * k)) & 255;
const box = (list) => { const lo = [255, 255, 255], hi = [0, 0, 0]; let n = 0; for (const [c, w] of list) { n += w; for (let k = 0; k < 3; k++) { const v = ch(c, k); if (v < lo[k]) lo[k] = v; if (v > hi[k]) hi[k] = v; } } const r = hi.map((v, k) => v - lo[k]), axis = r.indexOf(Math.max(...r)); return { list, axis, score: r[axis] ** 1.5 * Math.pow(n, 0.35) }; };
let boxes = [box([...count].map(([c, n]) => [c, Math.min(n, 4000)]))];
while (boxes.length < 255) {
  boxes.sort((a, b) => b.score - a.score); const b = boxes[0]; if (!b.score) break;
  b.list.sort((p, q) => ch(p[0], b.axis) - ch(q[0], b.axis)); const half = b.list.reduce((s, e) => s + e[1], 0) / 2; let s = 0, i = 0; while (i < b.list.length - 1 && (s += b.list[i][1]) < half) i++;
  i = Math.max(1, i); boxes.splice(0, 1, box(b.list.slice(0, i)), box(b.list.slice(i)));
}
const pal = boxes.map((b) => { let n = 0; const s = [0, 0, 0]; for (const [c, w] of b.list) { n += w; for (let k = 0; k < 3; k++) s[k] += ch(c, k) * w; } return s.map((v) => Math.round(v / n)); });
const cache = new Map(), index = (c) => { let i = cache.get(c); if (i === undefined) { let m = 1e9; for (let k = 0; k < pal.length; k++) { const p = pal[k], d = (p[0] - ch(c, 0)) ** 2 + (p[1] - ch(c, 1)) ** 2 + (p[2] - ch(c, 2)) ** 2; if (d < m) { m = d; i = k; } } cache.set(c, i); } return i; };

function lzw(px) {
  const bytes = []; let bits = 0, n = 0, size = 9, next = 258, table = new Map();
  const put = (c) => { bits |= c << n; n += size; while (n >= 8) { bytes.push(bits & 255); bits >>>= 8; n -= 8; } };
  put(256); let cur = px[0];
  for (let i = 1; i < px.length; i++) {
    const key = cur * 256 + px[i], hit = table.get(key);
    if (hit !== undefined) { cur = hit; continue; }
    put(cur);
    if (next < 4096) { table.set(key, next); if (next === 1 << size) size++; next++; } else { put(256); table = new Map(); size = 9; next = 258; }
    cur = px[i];
  }
  put(cur); put(257); if (n) bytes.push(bits & 255);
  const o = [8]; for (let i = 0; i < bytes.length; i += 255) { const s = bytes.slice(i, i + 255); o.push(s.length, ...s); } o.push(0); return Buffer.from(o);
}
const u16 = (v) => [v & 255, v >> 8], parts = [Buffer.from('GIF89a'), Buffer.from([...u16(W), ...u16(H), 0xf7, 0, 0])];
const table = Buffer.alloc(768); pal.forEach((p, i) => table.set(p, i * 3)); parts.push(table, Buffer.from([0x21, 0xff, 11, ...Buffer.from('NETSCAPE2.0'), 3, 1, 0, 0, 0]));
let prev = null, wait = 0, held = null; const flush = () => { if (held) { held.gce.writeUInt16LE(wait, 4); parts.push(held.gce, held.head, held.data); } };
for (const f of files) {
  const d = load(f).data, cur = new Uint8Array(W * H); for (let i = 0; i < W * H; i++) cur[i] = index((d[i * 4] << 16) | (d[i * 4 + 1] << 8) | d[i * 4 + 2]);
  let x0 = W, y0 = H, x1 = -1, y1 = -1; for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) if (!prev || prev[y * W + x] !== cur[y * W + x]) { if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y; }
  if (x1 < 0) { wait += DELAY; continue; }
  flush(); const w = x1 - x0 + 1, h = y1 - y0 + 1, px = new Uint8Array(w * h);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const i = (y + y0) * W + x + x0; px[y * w + x] = prev && prev[i] === cur[i] ? 255 : cur[i]; }
  held = { gce: Buffer.from([0x21, 0xf9, 4, 0x05, 0, 0, 255, 0]), head: Buffer.from([0x2c, ...u16(x0), ...u16(y0), ...u16(w), ...u16(h), 0]), data: lzw(px) }; wait = DELAY; prev = cur;
}
flush(); parts.push(Buffer.from([0x3b])); fs.writeFileSync(out, Buffer.concat(parts));
console.log(`${files.length} frames, ${W}x${H}, ${(files.length * DELAY / 100).toFixed(1)}s, ${(fs.statSync(out).size / 1e6).toFixed(1)} MB`);
