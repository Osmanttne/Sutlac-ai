// Cuts the twelve side-view poses out of art/source, without the glow, all facing right.
const path = require('path'), png = require('./png.cjs');
const SHEETS = { walking: ['strideA', 'strideB', 'strideC', 'strideD'], action: ['crouch', 'leap', 'stretch', 'reach'], resting: ['stand', 'sniff', 'loaf', 'sleep'] };
const FACES_LEFT = ['strideA', 'strideC', 'crouch', 'stretch', 'stand', 'loaf'];
exports.load = () => {
  const out = {};
  for (const [file, names] of Object.entries(SHEETS)) {
    const im = png.read(path.join(__dirname, `../art/source/${file}.png`)), { w, h, data } = im;
    const seen = new Uint8Array(w * h), blobs = [];
    for (let i = 0; i < w * h; i++) {
      if (seen[i] || data[i * 4 + 3] < 236) continue;
      const list = [i]; seen[i] = 1;
      for (let k = 0; k < list.length; k++) { const j = list[k], x = j % w; for (const n of [x ? j - 1 : -1, x < w - 1 ? j + 1 : -1, j - w, j + w]) if (n >= 0 && n < w * h && !seen[n] && data[n * 4 + 3] >= 236) { seen[n] = 1; list.push(n); } }
      if (list.length > 20000) blobs.push(list);
    }
    if (blobs.length !== 4) throw Error(`${file}: found ${blobs.length} cats`);
    for (const list of blobs) {
      let x0 = 1e9, y0 = 1e9, x1 = 0, y1 = 0, sx = 0, sy = 0;
      for (const j of list) { const x = j % w, y = (j / w) | 0; x0 = Math.min(x0, x); x1 = Math.max(x1, x); y0 = Math.min(y0, y); y1 = Math.max(y1, y); sx += x; sy += y; }
      const name = names[(sy / list.length > h / 2 ? 2 : 0) + (sx / list.length > w / 2 ? 1 : 0)], flip = FACES_LEFT.includes(name);
      const W = x1 - x0 + 1, H = y1 - y0 + 1, px = new Uint8Array(W * H * 4);
      for (const j of list) { const x = (j % w) - x0, y = ((j / w) | 0) - y0; px.set([data[j * 4], data[j * 4 + 1], data[j * 4 + 2], 255], (y * W + (flip ? W - 1 - x : x)) * 4); }
      out[name] = { w: W, h: H, data: px };
    }
  }
  return out;
};
