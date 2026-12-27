// Paints the Practice Bay floor, walls and backdrop pixel by pixel.
const D2R = Math.PI / 180;
const lerp = (a, b, k) => a + (b - a) * k;
const mk = (w, h) => {
  const c = document.createElement("canvas");
  c.width = w;
  c.height = h;
  return c;
};
const hs = (x, y, s = 0) => {
  let n = (Math.imul(x | 0, 374761393) + Math.imul(y | 0, 668265263) + Math.imul(s | 0, 1274126177)) | 0;
  n = Math.imul(n ^ (n >>> 13), 1274126177);
  return ((n ^ (n >>> 16)) >>> 0) / 4294967296;
};
const vn = (x, y, s = 0) => {
  const i = Math.floor(x),
    j = Math.floor(y),
    f = x - i,
    g = y - j,
    u = f * f * (3 - 2 * f),
    v = g * g * (3 - 2 * g);
  return lerp(lerp(hs(i, j, s), hs(i + 1, j, s), u), lerp(hs(i, j + 1, s), hs(i + 1, j + 1, s), u), v);
};
const fb = (x, y, s) =>
  vn(x, y, s) * 0.55 + vn(x * 2.1, y * 2.1, s + 1) * 0.3 + vn(x * 4.3, y * 4.3, s + 2) * 0.15;
const BY = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5].map((v) => v / 16 - 0.47);
const hx = (h) => {
  const n = parseInt(h.slice(1), 16);
  return [n >> 16, (n >> 8) & 255, n & 255];
};
const TH = {
  steel: {
    fa: ["#1d2026", "#2d3138", "#3c4149", "#4a5059", "#5d646d", "#7a8189"],
    fb: ["#1a1c22", "#282b32", "#353941", "#434850", "#555b64", "#70767e"],
    wall: ["#16181d", "#24272e", "#353941", "#4b5059", "#666c74", "#8a9096"],
    strip: ["#6e3a18", "#c47a34", "#eec07a"],
    ring: ["#20455e", "#4a8fae", "#b0d8e4"],
    out: ["#0e1016", "#171a22", "#20242e", "#2b303c", "#3a404d", "#4f5664"],
    win: ["#c99a58", "#6f9fb4"],
    grime: "#241c16",
    sky: ["#2a2f3a", "#4a4e58"],
    lit: 0.8,
    tint: null,
  },
  day: {
    fa: ["#3c4258", "#566080", "#77839f", "#929fb6", "#b6c1cf", "#d8e0e4"],
    fb: ["#353a50", "#4a5473", "#687492", "#8290aa", "#a4b0c2", "#c8d1d9"],
    wall: ["#2b2c40", "#454860", "#666b84", "#8a90a4", "#b2b8c4", "#dadfe2"],
    strip: ["#c2541c", "#ff9a2e", "#ffd98a"],
    ring: ["#1c5fae", "#38a8f0", "#c4f2ff"],
    out: ["#22253a", "#2f3450", "#3f4768", "#525d82", "#6a779c", "#8795b4"],
    win: ["#ffc46a", "#8fe0ff"],
    grime: "#4a4638",
    sky: ["#8fc6e8", "#dff0f2"],
    lit: 1.0,
    tint: null,
  },
  gold: {
    fa: ["#4a3440", "#73505a", "#9c7268", "#bf9478", "#dfb98c", "#f6deaa"],
    fb: ["#402e3c", "#644654", "#8a6461", "#ab8470", "#cda682", "#ebcf9e"],
    wall: ["#33223a", "#553a52", "#7d5866", "#a67c78", "#cda28a", "#f0cd9e"],
    strip: ["#c23c1c", "#ff7a2e", "#ffd08a"],
    ring: ["#1f5f8e", "#4ab8dc", "#d4f6f2"],
    out: ["#2c1f3c", "#432e52", "#604266", "#835a76", "#a87882", "#cf9c8c"],
    win: ["#ffe08a", "#ffb05a"],
    grime: "#5a3a34",
    sky: ["#f28a5a", "#ffd79a"],
    lit: 1,
    tint: null,
  },
  night: {
    fa: ["#10142a", "#1a2140", "#273158", "#354370", "#495a8a", "#6a7ea8"],
    fb: ["#0d1024", "#151b36", "#20294b", "#2c385f", "#3d4c78", "#5a6c94"],
    wall: ["#0e1022", "#1a1e38", "#2b3152", "#40496e", "#5b668c", "#8490b0"],
    strip: ["#e05a1c", "#ffa23a", "#ffe6a0"],
    ring: ["#1f7ad0", "#4cc8ff", "#e0fbff"],
    out: ["#070915", "#0d1122", "#151b34", "#1f2846", "#2d385c", "#414e76"],
    win: ["#ffb84a", "#5ad0ff"],
    grime: "#0a0c18",
    sky: ["#0b0f28", "#2a2350"],
    lit: 1.6,
    tint: null,
  },
  moss: {
    fa: ["#3a4038", "#545c4c", "#737a62", "#8f967a", "#aeb394", "#cfd2b2"],
    fb: ["#333a34", "#4a5344", "#666e58", "#808870", "#9da388", "#bfc3a4"],
    wall: ["#2a302c", "#434a40", "#626a58", "#828a72", "#a4aa8e", "#c8ccac"],
    strip: ["#a8521e", "#e88a30", "#ffcf80"],
    ring: ["#22687a", "#3fa8b0", "#b8f0dc"],
    out: ["#17301e", "#22482a", "#336638", "#4c8544", "#6fa650", "#9ac866"],
    win: ["#ffd06a", "#8fe0c0"],
    grime: "#3f4a26",
    sky: ["#9fd0b0", "#eef4cf"],
    lit: 1,
    tint: null,
    green: 1,
  },
  ink: {
    fa: ["#17151c", "#3c3a44", "#8d8a90", "#c9c5c0", "#e6e2d8", "#f6f3ea"],
    fb: ["#17151c", "#34323c", "#77747c", "#b4b0ae", "#d5d0c8", "#ece8de"],
    wall: ["#100e14", "#17151c", "#3c3a44", "#8d8a90", "#d5d0c8", "#f6f3ea"],
    strip: ["#8a1c1c", "#d8342c", "#ff8a6a"],
    ring: ["#17151c", "#d8342c", "#f6f3ea"],
    out: ["#100e14", "#17151c", "#24222a", "#3c3a44", "#5c5a64", "#8d8a90"],
    win: ["#d8342c", "#f6f3ea"],
    grime: "#17151c",
    sky: ["#c9c5c0", "#f6f3ea"],
    lit: 1,
    tint: null,
  },
};
function arena(W, H, v) {
  const T = TH[v.th],
    c = mk(W, H),
    g = c.getContext("2d", { willReadFrequently: true }),
    im = g.createImageData(W, H),
    D = im.data,
    U = v.U,
    ks = Math.sin(v.tilt * D2R),
    kc = Math.cos(v.tilt * D2R),
    B = v.back,
    R = v.right,
    px = 1 / U,
    py = 1 / (U * ks),
    wh = 0.95 * U * kc;
  const RP = {};
  for (const k of ["fa", "fb", "wall", "strip", "ring", "out", "win", "sky"]) RP[k] = T[k].map(hx);
  const gr = hx(T.grime);
  const gx0 = (x) => (x - v.cx) / U,
    gy0 = (y) => (y - v.cy) / (U * ks);
  const yB = v.cy - B * U * ks,
    xR = v.cx + R * U;
  const tone = (rp, t, x, y, d = 0.9) =>
    rp[Math.max(0, Math.min(rp.length - 1, Math.round(t + BY[(y & 3) * 4 + (x & 3)] * d)))];
  const towers = [];
  {
    let s = 1;
    for (const dz of [15, 10.5, 7, 4.2])
      for (let x = -12; x < 15; x += 2.2 + hs(s, 3) * 2.2) {
        s++;
        const w = 2 + hs(s, 1) * 2.2;
        towers.push({
          x,
          w,
          gy: -B - dz - hs(s, 2) * 1.6,
          h: (2.2 + hs(s, 5) * 5.5) * (dz > 9 ? 1.7 : 1),
          s,
          far: dz,
        });
      }
  }
  const skyY = v.cy - (B + 17) * U * ks;
  for (let y = 0; y < H; y++)
    for (let x = 0; x < W; x++) {
      const X = gx0(x + 0.5),
        Y = gy0(y + 0.5);
      let p,
        glow = 0,
        done = 0;
      const onFloor = Y > -B && X < R && (!v.full || (X > -R && Y < B));
      if (onFloor) {
        const tx = Math.floor(X / 2),
          ty = Math.floor(Y / 2),
          u = X - tx * 2,
          w = Y - ty * 2,
          ch = (tx + ty) & 1,
          rp = ch ? RP.fb : RP.fa,
          ty2 = hs(tx, ty, 9);
        let t = 3;
        const n = fb(X * 1.3, Y * 1.3, 4),
          e = Math.min(u, 2 - u) / px,
          ew = Math.min(w, 2 - w) / py;
        t += ((n - 0.5) * 1.7 + (hs(x, y, 2) - 0.5) * 0.35) * (v.nz || 1);
        if (u < px * 1.01 || w < py * 1.01) t = 0.3;
        else if (u < px * 2.01 || w < py * 2.01) t += 1.25;
        else if (2 - u < px * 1.01 || 2 - w < py * 1.01) t -= 1.4;
        // tile faces
        const iu = u - 1,
          iw = w - 1;
        if (e > 3 && ew > 3) {
          if (ty2 < 0.26) {
            const a = Math.floor((u + w) / (px * 5)),
              b = Math.floor((u - w) / (px * 5));
            if ((x + (a & 1) * 3) % 6 < 3 && Math.abs((((u + w) / (px * 6)) % 1) - 0.5) < 0.16) t += 0.95;
            else if ((x + (a & 1) * 3) % 6 < 3 && Math.abs((((u + w) / (px * 6)) % 1) - 0.34) < 0.1) t -= 0.7;
          } else if (ty2 < 0.36 && Math.abs(iu) < 0.62 && Math.abs(iw) < 0.62) {
            const q = (w / (py * 4)) % 1;
            t = q < 0.45 ? 0.4 : q < 0.7 ? 3.6 : 2.2;
            if (Math.abs(iu) > 0.62 - px * 1.5 || Math.abs(iw) > 0.62 - py * 1.5) t = 4.4;
          } else if (ty2 < 0.58) {
            if (
              (Math.abs(Math.abs(iu) - 0.7) < px * 0.6 && Math.abs(iw) < 0.7) ||
              (Math.abs(Math.abs(iw) - 0.7) < py * 0.6 && Math.abs(iu) < 0.7)
            )
              t -= 1.2;
            if (Math.abs(Math.abs(iu) - 0.7 + px) < px * 0.55 && Math.abs(iw) < 0.7) t += 0.5;
          } else if (ty2 < 0.68 && Math.abs(iu) < px * 0.8) t -= 1.3;
        }
        const ru = Math.min(u, 2 - u) - 0.17,
          rw = Math.min(w, 2 - w) - 0.2;
        const rr = Math.hypot(ru / px, rw / py);
        if (rr < 1.5) t = ru + rw < 0 ? 4.6 : 1.1;
        // scratches, wear and rust
        const sc = vn(X * 0.8 + Y * 2.6, Y * 0.7 - X * 0.4, 7);
        if (sc > 0.79 && hs(x >> 1, y, 5) > 0.4) t += 0.8;
        if (hs(Math.floor(X * 3), Math.floor(Y * 3), 11) > 0.93 && hs(x, y, 12) > 0.55) t -= 1;
        const wd = Y + B;
        if (wd < 1.1) {
          t -= (1.1 - wd) * 2.1;
          glow = Math.max(glow, (1.1 - wd) * 0.42);
        }
        const wr = R - X;
        if (wr < 0.9) glow = Math.max(glow, (0.9 - wr) * 0.5);
        p = tone(rp, t, x, y, 0.55 * (v.dt ?? 1)).slice();
        const st = fb(X * 0.55 + 3, Y * 0.55, 21);
        if (st > 0.56) {
          const k = Math.min(0.45, (st - 0.56) * 3) * (hs(x, y, 31) > 0.3 ? 1 : 0.5);
          p = p.map((q, i) => lerp(q, gr[i], k));
        }
        // hazard band by the back wall
        if (wd > 0.34 && wd < 0.7) {
          const q = ((((X + Y * 0.8) / 0.55) % 1) + 1) % 1;
          const yb = v.th == "ink" ? [216, 52, 44] : [236, 178, 52];
          if (hs(x >> 1, y >> 1, 41) > 0.12) {
            const s = 0.62 + Math.min(1, wd) * 0.35;
            p = q < 0.5 ? yb.map((z) => z * s * (v.th == "night" ? 0.55 : 1)) : p.map((z) => z * 0.42);
          }
        }
        // centre ring
        const r = Math.hypot(X, Y),
          dr = (Math.abs(r - 3) / px) * Math.min(1, (Math.hypot(X, Y * ks) / r) * 1.02);
        if (dr < 2.6) {
          p = RP.ring[dr < 1 ? 2 : dr < 1.9 ? 1 : 0];
          if (hs(x >> 2, y >> 1, 51) > 0.95) p = RP.ring[0];
        } else if (Math.abs(r - 3) < 0.55)
          p = p.map((q, i) => q + (RP.ring[1][i] - q) * (0.55 - Math.abs(r - 3)) * 0.6 * T.lit);
        if (Math.abs(r - 2.55) < px * 0.9 && (((Math.atan2(Y, X) * 11) % 1) + 1) % 1 < 0.55)
          p = RP.ring[0].map((q, i) => lerp(q, p[i], 0.35));
        if (r < 1.15) {
          const a = Math.atan2(Y, X),
            k =
              Math.abs(r - 1.05) < 0.07 ||
              (r < 0.85 && r > 0.34 && ((((a / (Math.PI * 2)) * 6) % 1) + 1) % 1 < 0.62) ||
              r < 0.2;
          if (k && hs(x, y, 52) > 0.1) p = p.map((q, i) => lerp(q, RP.ring[1][i], 0.5));
        }
        if (T.green) {
          const m =
            fb(X * 0.45 + 9, Y * 0.6 + 2, 61) +
            Math.max(0, 1.6 - wd) * 0.13 +
            Math.max(0, 1.4 - wr) * 0.13 +
            (e < 3 || ew < 3 ? 0.05 : 0);
          if (m > 0.545) {
            const gt = 2.6 + (vn(x * 0.33, y * 0.5, 62) - 0.5) * 3.2 + (m - 0.6) * 4;
            p = tone(RP.out, Math.min(5, gt), x, y, 1.1);
            if (m < 0.565) p = RP.out[1];
          }
        }
        if (glow) p = p.map((q, i) => Math.min(255, q + RP.strip[1][i] * glow * 0.55 * T.lit));
        done = 1;
      }
      if (!done) {
        // outside ground
        const n = fb(X * 0.7, Y * 0.7, 71);
        let t = 1.2 + (n - 0.5) * 2;
        const a = Math.abs(((((X / 3.2) % 1) + 1) % 1) - 0.5),
          b = Math.abs(((((Y / 3.2) % 1) + 1) % 1) - 0.5);
        if (a > 0.5 - px * 0.6 || b > 0.5 - py * 0.6) t = 0.2;
        else if (a > 0.5 - px * 1.4) t += 0.7;
        p = tone(RP.out, t, x, y, 0.8);
        if (T.green) {
          const gt = 2.4 + (vn(x * 0.35, y * 0.5, 62) - 0.5) * 3 + (n - 0.5) * 2;
          p = tone(RP.out, gt, x, y, 1.1);
        }
        if (y < skyY) {
          const k = y / Math.max(1, skyY);
          const d = BY[(y & 3) * 4 + (x & 3)] * 0.16;
          const kk = Math.round((k + d) * 7) / 7;
          p = RP.sky[0].map((q, i) => lerp(q, RP.sky[1][i], Math.max(0, Math.min(1, kk))));
          if (v.th == "night" && hs(x, y, 81) > 0.996) p = [230, 240, 255];
        }
        if (Y < -B - 0.6)
          for (const o of towers) {
            const x0 = v.cx + o.x * U,
              x1 = x0 + o.w * U,
              yb = v.cy + o.gy * U * ks,
              hh = o.h * U * kc,
              dp = 1.4 * U * ks;
            if (x < x0 || x >= x1 || y > yb || y < yb - hh - dp) continue;
            const lx = (x - x0) | 0,
              ly = yb - y;
            const fz = o.far > 12 ? 0.8 : o.far > 9 ? 0.5 : o.far > 6 ? 0.25 : 0;
            let q;
            if (ly > hh) {
              let t = 3.4;
              if (x - x0 < 1 || x1 - x <= 1 || ly > hh + dp - 1) t = 4.6;
              else if (hs(lx >> 2, ly >> 2, o.s) > 0.8) t = 2.2;
              q = tone(RP.out, t, x, y, 0.5);
            } else {
              let t = 2 - (lx > o.w * U * 0.72 ? 0.9 : 0) + (lx < 1 ? 1 : 0);
              if (ly > hh - 1.1) t = 4.4;
              q = tone(RP.out, t, x, y, 0.4);
              const fl = Math.max(4, Math.round(0.62 * U * kc)),
                fy = ly % fl;
              if (fy > fl * 0.35 && fy < fl * 0.72 && lx > 2 && lx < o.w * U - 3 && ly < hh - 3) {
                if (hs(o.s, (ly / fl) | 0, 3) > 0.32 && lx % 5 < 4)
                  q = RP.win[hs(o.s, (ly / fl) | 0, 7) > 0.6 ? 1 : 0].map((z, i) =>
                    lerp(z, q[i], v.th == "night" ? 0.05 : 0.35),
                  );
                else q = RP.out[0];
              }
            }
            p = q.map((z, i) => lerp(z, RP.sky[1][i], fz * (v.th == "night" ? 0.35 : 0.62)));
          }
      }
      // back wall
      if (X < R + 0.42) {
        const top = yB - wh,
          td = 0.42 * U * ks;
        if (y < yB && y >= top - td) {
          if (y >= top) {
            const l = (((X / 2) % 1) + 1) % 1,
              z = (yB - y) / wh;
            let t = 2.6 - z * 0.2 + (vn(X * 4, z * 3, 91) - 0.5) * 0.8;
            if (l < ((px * 0.8) / 2) * 1.2) t = 0.2;
            else if (l < ((px * 1.6) / 2) * 1.2) t += 1.3;
            if (l > 0.2 && l < 0.8 && z > 0.24 && z < 0.62) {
              t -= 1.2;
              if (z > 0.62 - 1.2 / wh) t -= 0.8;
              if (z < 0.24 + 1.2 / wh) t += 1.8;
              if (((x >> 1) & 3) < 2 && z < 0.55 && z > 0.32) t -= 0.6;
            }
            if (
              Math.min(Math.abs(l - 0.1), Math.abs(l - 0.9)) < 0.018 &&
              (Math.abs(z - 0.2) < 0.06 || Math.abs(z - 0.66) < 0.06)
            )
              t = 4.6;
            p = tone(RP.wall, t, x, y, 0.4);
            if (z > 0.78) {
              const q = (z - 0.78) / 0.22;
              p = RP.strip[q > 0.55 ? 2 : 1];
              if (q < 0.18) p = RP.strip[0];
            } else if (z > 0.5)
              p = p.map((q, i) => Math.min(255, q + RP.strip[1][i] * (z - 0.5) * 0.6 * T.lit));
          } else {
            let t = 4.1;
            if (y < top - td + 1) t = 5;
            if ((((X / 2) % 1) + 1) % 1 < px * 0.6) t = 2;
            p = tone(RP.wall, t + (hs(x, y, 92) - 0.5) * 0.6, x, y, 0.3);
          }
          if (T.green && fb(X * 1.4, y * 0.05, 95) > 0.57)
            p = tone(RP.out, 2.6 + (vn(x * 0.4, y * 0.5, 96) - 0.5) * 3.4, x, y, 1.1);
        }
      }
      // right wall, seen from above
      if (x >= xR && x < xR + 0.42 * U && y >= yB - wh - 0.42 * U * ks) {
        const l = x - xR;
        let t = 4;
        if (l < 1) t = 5;
        const yy = Y + (0.95 * kc) / ks;
        if ((((yy / 2) % 1) + 1) % 1 < py * 0.6) t = 2;
        p = tone(RP.wall, t + (hs(x, y, 93) - 0.5) * 0.6, x, y, 0.3);
        if (l < Math.max(2, 0.09 * U)) p = RP.strip[l < 1 ? 1 : 2];
        if (l > 0.42 * U - 2) p = RP.wall[1];
        if (T.green && fb(X * 1.4, Y * 1.2, 97) > 0.6)
          p = tone(RP.out, 2.8 + (vn(x * 0.4, y * 0.5, 96) - 0.5) * 3.4, x, y, 1.1);
      }
      // corner pylons
      for (const qx of [R + 1.05, ...(v.left != null ? [-v.left - 1.05] : [])]) {
        const pcx = v.cx + qx * U,
          pr = 0.62 * U,
          yb = v.cy - (B + 0.55) * U * ks,
          ph = 4.6 * U * kc,
          dx = (x - pcx) / pr;
        if (Math.abs(dx) < 1) {
          const cap = Math.sqrt(1 - dx * dx) * pr * ks,
            z = yb + cap - y;
          if (z >= 0 && z < ph) {
            const zz = z / (U * kc);
            let t = 3.6 - Math.pow(dx + 0.35, 2) * 3.1;
            if (dx > 0.82) t += 0.8;
            const s = zz % 1.15;
            if (s < 0.05) t = 0.3;
            else if (s < 0.12) t += 1;
            if (zz < 0.35) t += 0.7;
            if (Math.abs(dx + 0.1) < 0.16 && zz > 0.5 && zz < 3) t -= 1.1;
            p = tone(RP.wall, t, x, y, 0.5);
            if (zz > 3.2 && zz < 3.62)
              p = RP.strip[Math.abs(dx + 0.2) < 0.35 ? 2 : Math.abs(dx) < 0.8 ? 1 : 0];
          } else if (z >= ph && y > yb - ph - cap) {
            p = tone(RP.wall, 4.3, x, y, 0.3);
          }
        }
      }
      const i = (y * W + x) * 4;
      D[i] = p[0];
      D[i + 1] = p[1];
      D[i + 2] = p[2];
      D[i + 3] = 255;
    }
  g.putImageData(im, 0, 0);
  if (T.green) {
    // leafy bushes: many small lit leaves, back to front
    const bush = (bx, by, r, s) => {
      const q = [];
      for (let i = 0; i < r * r * 1.15; i++) {
        const a = hs(i, s, 1) * 6.283,
          d = Math.sqrt(hs(i, s, 2));
        q.push([Math.cos(a) * d, Math.sin(a) * d, i]);
      }
      q.sort((a, b) => b[1] - a[1] || a[2] - b[2]);
      g.fillStyle = "rgba(12,26,20,.5)";
      g.beginPath();
      g.ellipse(bx + r * 0.18, by + r * 0.42, r * 1.05, r * 0.55, 0, 0, 7);
      g.fill();
      g.fillStyle = T.out[0];
      g.beginPath();
      g.ellipse(bx, by - r * 0.1, r * 1.03, r * 0.93, 0, 0, 7);
      g.fill();
      const L = q
        .map(([u, w, i]) => [u, w, i, hs(i, s, 9)])
        .sort((a, b) => (b[1] - a[1]) * 0.7 + (a[3] - b[3]) * 0.9);
      for (const [u, w, i] of L) {
        const l = 1.2 - (u * 0.6 + w * 1.0) * 1.35 + (hs(i, s, 3) - 0.5) * 1.5 + 1.2,
          X = Math.round(bx + u * r),
          Y = Math.round(by - r * 0.1 + w * r * 0.9);
        const rp = T.out,
          t = Math.max(1, Math.min(5, Math.round(l)));
        g.fillStyle = rp[t];
        g.fillRect(X - 1, Y, 3, 1);
        g.fillRect(X, Y - 1, 2, 2);
        g.fillStyle = rp[Math.max(0, t - 2)];
        g.fillRect(X - 1, Y + 1, 3, 1);
      }
    };
    for (const b of v.bush || []) bush(...b);
  }
  return c;
}
