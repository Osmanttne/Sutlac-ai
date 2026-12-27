// Turns the drawings in art/source into animation frames in art/frames.
// Every pixel comes from the original drawings; this only bends legs and tails.
// Each file is one row of 432x256 frames (twice the on-screen size), facing right.
const fs = require('fs'), path = require('path'), png = require('./png.cjs');
const P = require('./poses.cjs').load();
const ROOT = path.join(__dirname, '..'), OUT = path.join(ROOT, 'art/frames');
const FW = 432, FH = 256, FLOOR = 243, K = 0.52; // frame size, paw line, drawing-to-frame scale
const SW = Math.round(FW / K), SH = Math.round(FH / K), SF = Math.round(FLOOR / K); // the same in drawing pixels
const LINE = [92, 58, 50];

const lerp = (a, b, t) => a + (b - a) * t, clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const smooth = (t) => { t = clamp(t, 0, 1); return t * t * (3 - 2 * t); };
const inside = (poly, x, y) => { let c = false; for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) { const [a, b] = poly[i], [p, q] = poly[j]; if (b > y !== q > y && x < ((p - a) * (y - b)) / (q - b) + a) c = !c; } return c; };
const layer = (im, keep) => { const d = new Uint8Array(im.data); for (let y = 0; y < im.h; y++) for (let x = 0; x < im.w; x++) { const i = (y * im.w + x) * 4 + 3; if (d[i]) d[i] = Math.round(255 * clamp(Number(keep(x, y)), 0, 1)); } return { w: im.w, h: im.h, data: d }; };
function sample(im, x, y) { // smooth lookup, colour weighted by coverage
  const x0 = Math.floor(x), y0 = Math.floor(y), f = x - x0, g = y - y0; let r = 0, gr = 0, b = 0, a = 0;
  for (const [i, j, w] of [[0, 0, (1 - f) * (1 - g)], [1, 0, f * (1 - g)], [0, 1, (1 - f) * g], [1, 1, f * g]]) {
    const X = x0 + i, Y = y0 + j; if (X < 0 || Y < 0 || X >= im.w || Y >= im.h) continue;
    const k = (Y * im.w + X) * 4, v = (w * im.data[k + 3]) / 255; r += im.data[k] * v; gr += im.data[k + 1] * v; b += im.data[k + 2] * v; a += v;
  }
  return a > 0.004 ? [r / a, gr / a, b / a, a] : null;
}

// A canvas in drawing pixels, then shrunk to a frame.
const canvas = () => new Float32Array(SW * SH * 4);
const over = (c, x, y, q, shade = 0) => {
  const i = (y * SW + x) * 4, a = q[3], A = c[i + 3], n = a + A * (1 - a); if (n <= 0) return;
  const s = [q[0] * (1 - shade), q[1] * (1 - shade * 1.12), q[2] * (1 - shade * 0.95)];
  for (let k = 0; k < 3; k++) c[i + k] = (s[k] * a + c[i + k] * A * (1 - a)) / n;
  c[i + 3] = n;
};
const paste = (c, im, ox, oy, warp = (x, y) => [x, y]) => { for (let y = 0; y < SH; y++) for (let x = 0; x < SW; x++) { const [a, b] = warp(x - ox, y - oy); if (a < -1 || b < -1 || a > im.w || b > im.h) continue; const q = sample(im, a, b); if (q) over(c, x, y, q); } };

// Bend a limb: `rest` and `pose` are the same joints before and after. The drawing is laid on a
// fine mesh; each corner follows the bones nearest to it, so fur stretches but never tears.
function bend(c, im, rest, pose, ox, oy, { shade = 0 } = {}) {
  const n = rest.length - 1, bones = [];
  for (let i = 0; i < n; i++) {
    const [a, b] = [rest[i], rest[i + 1]], [p, q] = [pose[i], pose[i + 1]], l = Math.hypot(b[0] - a[0], b[1] - a[1]), m = Math.hypot(q[0] - p[0], q[1] - p[1]);
    bones.push({ a, p, l, k: m / l, ux: (b[0] - a[0]) / l, uy: (b[1] - a[1]) / l, vx: (q[0] - p[0]) / m, vy: (q[1] - p[1]) / m });
  }
  const move = (x, y) => {
    let X = 0, Y = 0, W = 0;
    for (const b of bones) {
      const dx = x - b.a[0], dy = y - b.a[1], u = dx * b.ux + dy * b.uy, v = -dx * b.uy + dy * b.ux, t = clamp(u, 0, b.l);
      const w = 1 / (Math.hypot(u - t, v) + 4) ** 3, U = u < 0 ? u : u > b.l ? b.l * b.k + u - b.l : u * b.k;
      X += w * (b.p[0] + U * b.vx - v * b.vy); Y += w * (b.p[1] + U * b.vy + v * b.vx); W += w;
    }
    return [X / W + ox, Y / W + oy];
  };
  const G = 5, cols = Math.ceil(im.w / G), rows = Math.ceil(im.h / G), used = (gx, gy) => { for (let y = gy * G; y <= gy * G + G && y < im.h; y++) for (let x = gx * G; x <= gx * G + G && x < im.w; x++) if (im.data[(y * im.w + x) * 4 + 3]) return true; return false; };
  const done = new Uint8Array(SW * SH);
  const tri = (A, B, C) => { // A, B, C: [x, y, drawing x, drawing y]
    const D = (B[0] - A[0]) * (C[1] - A[1]) - (C[0] - A[0]) * (B[1] - A[1]); if (Math.abs(D) < 0.01) return;
    for (let y = Math.max(0, Math.floor(Math.min(A[1], B[1], C[1]))); y <= Math.max(A[1], B[1], C[1]) && y < SH; y++) for (let x = Math.max(0, Math.floor(Math.min(A[0], B[0], C[0]))); x <= Math.max(A[0], B[0], C[0]) && x < SW; x++) {
      const f = ((x - A[0]) * (C[1] - A[1]) - (C[0] - A[0]) * (y - A[1])) / D, g = ((B[0] - A[0]) * (y - A[1]) - (x - A[0]) * (B[1] - A[1])) / D;
      if (f < -0.001 || g < -0.001 || f + g > 1.001 || done[y * SW + x]) continue;
      const q = sample(im, A[2] + f * (B[2] - A[2]) + g * (C[2] - A[2]), A[3] + f * (B[3] - A[3]) + g * (C[3] - A[3]));
      if (q) { if (q[3] > 0.6) done[y * SW + x] = 1; over(c, x, y, q, shade); }
    }
  };
  for (let gy = rows - 1; gy >= 0; gy--) for (let gx = 0; gx < cols; gx++) {
    if (!used(gx, gy)) continue;
    const at = (i, j) => { const x = (gx + i) * G, y = (gy + j) * G; return [...move(x, y), x, y]; }, a = at(0, 0), b = at(1, 0), d = at(0, 1), e = at(1, 1);
    tri(a, b, d); tri(b, e, d);
  }
}

function shrink(c, buf, at, stride) {
  const w = new Float32Array(FW * FH * 4);
  for (let y = 0; y < FH; y++) for (let x = 0; x < FW; x++) {
    let r = 0, g = 0, b = 0, a = 0, n = 0; const x0 = x / K, x1 = (x + 1) / K, y0 = y / K, y1 = (y + 1) / K;
    for (let Y = Math.floor(y0); Y < y1 && Y < SH; Y++) for (let X = Math.floor(x0); X < x1 && X < SW; X++) {
      const k = (Math.min(X + 1, x1) - Math.max(X, x0)) * (Math.min(Y + 1, y1) - Math.max(Y, y0)), i = (Y * SW + X) * 4, v = k * c[i + 3];
      r += c[i] * v; g += c[i + 1] * v; b += c[i + 2] * v; a += v; n += k;
    }
    if (a) w.set([r / a, g / a, b / a, a / n], (y * FW + x) * 4);
  }
  const A = (x, y) => (x < 0 || y < 0 || x >= FW || y >= FH ? 0 : w[(y * FW + x) * 4 + 3]);
  for (let y = 0; y < FH; y++) for (let x = 0; x < FW; x++) {
    const i = (y * FW + x) * 4; if (w[i + 3] < 0.12) continue;
    let q = [w[i], w[i + 1], w[i + 2]];
    // Where bending exposed a bare edge, continue the drawn outline.
    if (w[i + 3] > 0.5 && Math.min(A(x - 1, y), A(x + 1, y), A(x, y - 1), A(x, y + 1)) < 0.5) q = q.map((v, k) => Math.min(v, lerp(v, LINE[k], 0.85)));
    buf.set([...q.map(Math.round), Math.round(255 * w[i + 3])], (y * stride + at + x) * 4);
  }
}
function save(name, frames) {
  const W = FW * frames.length, buf = new Uint8Array(W * FH * 4);
  frames.forEach((draw, i) => { const c = canvas(); draw(c); shrink(c, buf, i * FW, W); });
  png.write(path.join(OUT, `${name}.png`), W, FH, buf);
}
const loop = (n, f) => Array.from({ length: n }, (_, i) => f(i / n));
const TAU = 2 * Math.PI;

// Swing a chain of joints from its base: later joints swing more.
const swing = (pts, deg, t, lag = 0.9) => {
  const out = [pts[0]];
  for (let i = 1, turn = 0; i < pts.length; i++) { turn += ((deg * Math.PI) / 180 / (pts.length - 1)) * Math.sin(TAU * t - i * lag) * 1.6; const dx = pts[i][0] - pts[i - 1][0], dy = pts[i][1] - pts[i - 1][1]; out.push([out[i - 1][0] + dx * Math.cos(turn) - dy * Math.sin(turn), out[i - 1][1] + dx * Math.sin(turn) + dy * Math.cos(turn)]); }
  return out;
};
// How far along a tail a point is (0 at the base), or -1 if it is not on the tail.
const along = (pts, r) => (x, y) => { let best = -1, m = r, s = 0; for (let i = 0; i < pts.length - 1; i++) { const dx = pts[i + 1][0] - pts[i][0], dy = pts[i + 1][1] - pts[i][1], l = Math.hypot(dx, dy), t = clamp(((x - pts[i][0]) * dx + (y - pts[i][1]) * dy) / (l * l), 0, 1), d = Math.hypot(x - pts[i][0] - t * dx, y - pts[i][1] - t * dy); if (d < m) { m = d; best = s + t * l; } s += l; } return best; };

// ---- walking: the "strideB" drawing ----
const walkArt = P.strideB, OX = Math.round(SW / 2) - 392, OY = SF - 304;
const TAIL = [[186, 112], [120, 119], [62, 112], [20, 80]], onTail = along(TAIL, 34);
const HIND = [[185, 150], [204, 178], [226, 203], [235, 230], [222, 250], [228, 268], [272, 306], [326, 306], [326, 279], [300, 277], [276, 258], [302, 224], [312, 200], [308, 160], [285, 130], [235, 120], [198, 132]];
const FORE = [[498, 150], [560, 140], [580, 160], [578, 198], [612, 238], [648, 272], [676, 280], [676, 306], [628, 306], [598, 291], [548, 262], [514, 232], [490, 208], [480, 185]];
const hindRest = [[236, 95], [240, 150], [290, 212], [240, 254], [303, 294]], foreRest = [[528, 100], [534, 165], [576, 230], [645, 294]];
const hindArt = layer(walkArt, (x, y) => inside(HIND, x, y) && smooth((y - 134) / 45));
const foreArt = layer(walkArt, (x, y) => inside(FORE, x, y) && smooth((y - 156) / 38));
const tailArt = layer(walkArt, (x, y) => x < 200 && y < 136 && onTail(x, y) >= 0);
const belly = (x) => (x < 228 ? 205 : x < 480 ? 214 : x < 520 ? 206 : lerp(206, 150, clamp((x - 520) / 56, 0, 1) ** 1.6));
const bodyArt = layer(walkArt, (x, y) => {
  if (x < 176 || y > belly(x)) return false;
  if (x < 228 && y > 125) return y < 125 + ((x - 176) / 52) * 80 + 3; // back of the thigh; the far leg behind it is drawn separately
  return true;
});
for (let x = 232; x < 306; x++) for (let d = 0; d < 5; d++) { // soft crease where the thigh was lifted off
  const i = ((belly(x) - d) * bodyArt.w + x) * 4; if (bodyArt.data[i + 3]) for (let k = 0; k < 3; k++) bodyArt.data[i + k] = lerp([150, 112, 104][k], bodyArt.data[i + k], d / 5);
}
const reachTo = (a, b, l1, l2, side) => { // middle joint, squashing the bones slightly rather than folding too far
  const d = Math.hypot(b[0] - a[0], b[1] - a[1]), k = clamp((d * 1.05) / (l1 + l2), 0.82, 1.25); l1 *= k; l2 *= k;
  const D = Math.min(d, l1 + l2 - 0.01), m = (l1 * l1 - l2 * l2 + D * D) / (2 * D), h = Math.sqrt(Math.max(0, l1 * l1 - m * m)), ux = (b[0] - a[0]) / d, uy = (b[1] - a[1]) / d;
  return [a[0] + ux * m - uy * h * side, a[1] + uy * m + ux * h * side];
};
const STEP = 128, DOWN = 0.64; // a paw's travel on the ground, and the share of the cycle it is down
const foot = (mid, t) => { t = ((t % 1) + 1) % 1; if (t < DOWN) return [mid + STEP / 2 - (STEP * t) / DOWN, 0, 0]; const s = (t - DOWN) / (1 - DOWN); return [mid - STEP / 2 + STEP * smooth(s), Math.sin(Math.PI * s) * 26, Math.sin(Math.PI * s)]; };
const hindLeg = (c, t, dx, bob, far) => {
  const [fx, up, air] = foot(258 + dx, t), hip = [240 + dx, 150 + bob], toe = [fx, 294 - up], push = clamp((258 + dx - fx) / 64, 0, 1); // heel rises as the leg trails
  const hock = [toe[0] - lerp(63, 42, Math.max(push, air * 0.6)), toe[1] - lerp(40, 62, Math.max(push, air * 0.5))];
  bend(c, hindArt, hindRest, [[236 + dx, 95 + bob], hip, reachTo(hip, hock, 80, 65, -1), hock, toe], OX, OY, { shade: far ? 0.1 : 0 });
};
const foreLeg = (c, t, dx, bob, far) => {
  const [fx, up] = foot(570 + dx, t), top = [534 + dx, 165 + bob], toe = [fx, 294 - up * 1.1];
  bend(c, foreArt, foreRest, [[528 + dx, 100 + bob], top, reachTo(top, toe, 77, 94, 1), toe], OX, OY, { shade: far ? 0.1 : 0 });
};
const walk = loop(16, (t) => (c) => {
  const bob = Math.sin(2 * TAU * t) * 2, nod = Math.sin(2 * TAU * t + 1) * 2.5;
  bend(c, tailArt, TAIL, swing(TAIL, 16, t), OX, OY + bob);
  hindLeg(c, t - 0.5, 14, bob, true); foreLeg(c, t - 0.75, 12, -bob, true);
  paste(c, bodyArt, OX, OY, (x, y) => [x, y - lerp(bob, -bob, smooth((x - 240) / 290)) - nod * smooth((x - 520) / 70)]);
  hindLeg(c, t, 0, bob, false); foreLeg(c, t - 0.25, 0, -bob, false);
});

// ---- still poses with a living tail, breath and paw ----
function pose(name, middle, { tail, sway = 14, breath = 0, paw, blink } = {}) {
  const im = P[name], ox = Math.round(SW / 2) - middle, oy = SF - im.h, on = tail && along(tail, 31), wide = tail && along(tail, 40);
  const tailOnly = tail && layer(im, (x, y) => on(x, y) >= 0);
  const pawOnly = paw && layer(im, (x, y) => inside(paw.area, x, y));
  const rest = layer(im, (x, y) => !(tail && wide(x, y) > 40) && !(paw && inside(paw.area, x, y) && x > paw.from) && !(paw && ((x > 548 && y > 74) || (x > 532 && y > 104))));
  const lids = blink && layer(rest, () => true);
  if (blink) { // eyelid: the fur from just above the eye, with a dark lash line
    const [ex, ey] = blink;
    for (let y = -11; y <= 11; y++) for (let x = -13; x <= 13; x++) if ((x / 13) ** 2 + (y / 11) ** 2 <= 1) { const i = ((ey + y) * im.w + ex + x) * 4, j = ((ey - 14 - Math.abs(y % 5)) * im.w + ex + x) * 4; lids.data.set(Math.abs(y - 4 + (x / 13) ** 2 * 4) < 2 ? [70, 42, 34, 255] : rest.data.subarray(j, j + 4), i); }
  }
  return (t, shut = false) => (c) => {
    if (tail) bend(c, tailOnly, tail, swing(tail, sway, t), ox, oy);
    if (paw) bend(c, pawOnly, paw.joints, swing(paw.joints, paw.wave, t, 0.3), ox, oy);
    const puff = 1 + breath * Math.sin(TAU * t);
    paste(c, shut ? lids : rest, ox, oy, (x, y) => [x, im.h - (im.h - y) / puff]);
  };
}
const stand = pose('stand', 340, { tail: [[160, 185], [127, 290], [78, 338], [25, 310]], breath: 0.006 });
const sniff = pose('sniff', 330, { tail: [[104, 178], [27, 127], [20, 60], [80, 14], [120, 34]] });
const loaf = pose('loaf', 380, { tail: [[172, 240], [100, 277], [42, 273], [18, 245]], sway: 18, breath: 0.01, blink: [593, 93] });
const reach = pose('reach', 330, { tail: [[116, 220], [33, 160], [20, 100], [73, 56]], paw: { joints: [[478, 188], [560, 150], [628, 100]], wave: 17, from: 512, area: [[470, 160], [520, 142], [548, 130], [588, 76], [646, 76], [646, 122], [600, 162], [540, 205], [488, 228], [470, 215]] } });
const stretch = pose('stretch', 330, { tail: [[60, 142], [20, 80], [53, 20], [125, 50]], sway: 12 });
const crouch = pose('crouch', 370, { tail: [[190, 98], [127, 144], [53, 149], [20, 122]], sway: 18 });
const leap = pose('leap', 380), sleep = pose('sleep', 282, { breath: 0.018 });

fs.mkdirSync(OUT, { recursive: true });
save('walk', walk); if (process.argv[2] === 'walk') process.exit();
save('stand', loop(8, (t) => stand(t)));
save('sniff', loop(8, (t) => sniff(t)));
save('loaf', loop(16, (t) => loaf(t * 2, t > 0.68 && t < 0.72)));
save('reach', loop(8, (t) => reach(t)));
save('stretch', loop(8, (t) => stretch(t)));
save('crouch', loop(4, (t) => crouch(t)));
save('sleep', loop(6, (t) => sleep(t)));
save('leap', [leap(0)]);

// ---- seated views: open eyes, closed eyes, and each breathing out ----
const EYES = { front: [[54, 29, 60, 34], [71, 29, 77, 34]], 'front-right': [[80, 31, 86, 37], [94, 31, 97, 36]], right: [[91, 28, 95, 33]], left: [[31, 28, 35, 33]], 'front-left': [[31, 31, 34, 36], [45, 31, 51, 36]], back: [] };
const FILES = { front: '01-front', 'front-right': '02-front-right', right: '03-right', back: '05-back', left: '07-left', 'front-left': '08-front-left' };
const Z = 4, PAD = (FW - 256) / 2; // drawing pixels per sprite pixel; margin that centres a 256-wide view
const seated = (im, warp) => (buf, at, stride) => {
  for (let y = 0; y < 256; y++) for (let x = 0; x < 256; x++) {
    let r = 0, g = 0, b = 0, a = 0;
    for (const [i, j] of [[0, 0], [1, 0], [0, 1], [1, 1]]) { const [X, Y] = warp(x * 2 + i, y * 2 + j), q = sample(im, X, Y); if (q) { r += q[0] * q[3]; g += q[1] * q[3]; b += q[2] * q[3]; a += q[3]; } }
    if (a > 0.3) buf.set([r / a, g / a, b / a, (a / 4) * 255].map(Math.round), (y * stride + at + PAD + x) * 4);
  }
};
const saveSeated = (name, frames) => { const W = FW * frames.length, buf = new Uint8Array(W * FH * 4); frames.forEach((f, i) => f(buf, i * FW, W)); png.write(path.join(OUT, `${name}.png`), W, FH, buf); };
const same = (x, y) => [x, y], out = (x, y) => [x, y - 4 * smooth((86 * Z - y) / 60)];
for (const [view, file] of Object.entries(FILES)) {
  const im = png.read(path.join(ROOT, `art/source/${file}.png`)), shut = { ...im, data: new Uint8Array(im.data) };
  for (const [x0, y0, x1, y1] of EYES[view]) {
    const cx = ((x0 + x1 + 1) * Z) / 2, cy = ((y0 + y1 + 1) * Z) / 2, rx = ((x1 - x0 + 1) * Z) / 2 + 3, ry = ((y1 - y0 + 1) * Z) / 2 + 2;
    for (let y = Math.floor(cy - ry); y <= cy + ry; y++) for (let x = Math.floor(cx - rx); x <= cx + rx; x++) {
      const u = (x - cx) / rx, v = (y - cy) / ry; if (u * u + v * v > 1) continue;
      const lash = Math.abs(y - (cy + ry * 0.45 - u * u * ry * 0.5)) < 1.8, j = ((Math.floor(cy - ry) - 2 - (Math.abs(y) % 5)) * im.w + x) * 4;
      shut.data.set(lash ? [70, 42, 34, 255] : im.data.subarray(j, j + 4), (y * im.w + x) * 4);
    }
  }
  saveSeated(`seat-${view}`, [seated(im, same), seated(shut, same), seated(im, out), seated(shut, out)]);
  if (view === 'front') {
    saveSeated('ear', [seated(im, same), seated(im, (x, y) => (x > 280 && y < 76 ? [x - (76 - y) * 0.26, y - (76 - y) * 0.14] : [x, y]))]);
    saveSeated('flick', [0, 1, 2, 1].map((k) => seated(im, (x, y) => [x, y + (y > 340 ? k * 9 * smooth((170 - x) / 80) : 0)])));
  }
}
