// Tiny PNG reader (8-bit palette or RGBA) and writer (RGBA), so drawing needs no packages.
const fs = require('fs'), z = require('zlib');
exports.read = (f) => {
  const b = fs.readFileSync(f); let p = 8, w, h, ct, pal, tr = []; const d = [];
  while (p < b.length) {
    const n = b.readUInt32BE(p), t = b.toString('latin1', p + 4, p + 8), c = b.subarray(p + 8, p + 8 + n); p += 12 + n;
    if (t === 'IHDR') { w = c.readUInt32BE(0); h = c.readUInt32BE(4); ct = c[9]; if (c[8] !== 8 || c[12]) throw Error('unsupported PNG'); }
    if (t === 'PLTE') pal = c; if (t === 'tRNS') tr = c; if (t === 'IDAT') d.push(c);
  }
  const N = { 3: 1, 6: 4 }[ct]; if (!N) throw Error('expected a palette or RGBA PNG');
  const r = z.inflateSync(Buffer.concat(d)), row = w * N, o = new Uint8Array(row * h);
  for (let y = 0; y < h; y++) {
    const ft = r[y * (row + 1)], s = y * (row + 1) + 1, q = y * row;
    for (let x = 0; x < row; x++) {
      const a = x >= N ? o[q + x - N] : 0, u = y ? o[q - row + x] : 0, c = x >= N && y ? o[q - row + x - N] : 0;
      let v = 0;
      if (ft === 1) v = a; else if (ft === 2) v = u; else if (ft === 3) v = (a + u) >> 1;
      else if (ft === 4) { const k = a + u - c, pa = Math.abs(k - a), pb = Math.abs(k - u), pc = Math.abs(k - c); v = pa <= pb && pa <= pc ? a : pb <= pc ? u : c; }
      o[q + x] = r[s + x] + v;
    }
  }
  if (N === 4) return { w, h, data: o };
  const data = new Uint8Array(w * h * 4);
  for (let i = 0; i < w * h; i++) data.set([pal[o[i] * 3], pal[o[i] * 3 + 1], pal[o[i] * 3 + 2], tr[o[i]] ?? 255], i * 4);
  return { w, h, data };
};
exports.write = (f, w, h, rgba) => {
  const raw = Buffer.alloc(h * (w * 4 + 1));
  for (let y = 0; y < h; y++) Buffer.from(rgba.buffer, rgba.byteOffset + y * w * 4, w * 4).copy(raw, y * (w * 4 + 1) + 1);
  const chunk = (t, d) => { const b = Buffer.alloc(12 + d.length); b.writeUInt32BE(d.length); b.write(t, 4, 'latin1'); d.copy(b, 8); b.writeUInt32BE(z.crc32(b.subarray(4, 8 + d.length)), 8 + d.length); return b; };
  const head = Buffer.alloc(13); head.writeUInt32BE(w); head.writeUInt32BE(h, 4); head[8] = 8; head[9] = 6;
  fs.writeFileSync(f, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', head), chunk('IDAT', z.deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]));
};
