// Detector local de caras frontales (Viola-Jones, cascada Haar de OpenCV). Sin llamadas externas.
// Adaptado de tracking.js v1.1.3 (Eduardo Lundgren, licencia BSD). Trabaja sobre píxeles RGBA.
// La cascada (datos) se descarga una vez por arranque de cdn.jsdelivr.net (tracking@1.1.3, versión fija).

// Convierte el archivo data/face-min.js de tracking.js en la tabla numérica del detector.
export function parseCascade(text) {
  const m = /new Float64Array\(\[([^\]]*)\]\)/.exec(String(text));
  if (!m) return null;
  const arr = Float64Array.from(m[1].split(',').map(Number));
  if (arr.length < 10000 || arr[0] !== 20 || arr[1] !== 20 || arr.some((v) => !Number.isFinite(v))) return null;
  return arr;
}

function integrals(rgba, w, h) {
  const sat = new Float64Array(w * h);
  const sq = new Float64Array(w * h);
  const tilt = new Float64Array(w * h);
  for (let i = 0; i < h; i++) {
    for (let j = 0; j < w; j++) {
      const p4 = (i * w + j) * 4;
      const px = ~~(rgba[p4] * 0.299 + rgba[p4 + 1] * 0.587 + rgba[p4 + 2] * 0.114);
      const k = i * w + j;
      sat[k] = (sat[k - w] || 0) + (sat[k - 1] || 0) + px - (sat[k - w - 1] || 0);
      sq[k] = (sq[k - w] || 0) + (sq[k - 1] || 0) + px * px - (sq[k - w - 1] || 0);
      let above = 0;
      if (i > 0) {
        const a4 = p4 - w * 4;
        above = ~~(rgba[a4] * 0.299 + rgba[a4 + 1] * 0.587 + rgba[a4 + 2] * 0.114);
      }
      tilt[k] = (tilt[k - w - 1] || 0) + (tilt[k - w + 1] || 0) - (tilt[k - w - w] || 0) + px + above;
    }
  }
  return { sat, sq, tilt };
}

function evalStages(data, I, i, j, w, bw, bh, scale) {
  const inv = 1.0 / (bw * bh);
  const a = i * w + j;
  const b = a + bw;
  const d = a + bh * w;
  const c = d + bw;
  const mean = (I.sat[a] - I.sat[b] - I.sat[d] + I.sat[c]) * inv;
  const variance = (I.sq[a] - I.sq[b] - I.sq[d] + I.sq[c]) * inv - mean * mean;
  const sd = variance > 0 ? Math.sqrt(variance) : 1;
  const length = data.length;
  for (let p = 2; p < length;) {
    let stageSum = 0;
    const stageThreshold = data[p++];
    let nodes = data[p++];
    while (nodes--) {
      let rectsSum = 0;
      const tilted = data[p++];
      const rl = data[p++];
      for (let r = 0; r < rl; r++) {
        const left = (j + data[p++] * scale + 0.5) | 0;
        const top = (i + data[p++] * scale + 0.5) | 0;
        const rw = (data[p++] * scale + 0.5) | 0;
        const rh = (data[p++] * scale + 0.5) | 0;
        const weight = data[p++];
        if (tilted) {
          const w1 = (left - rh + rw) + (top + rw + rh - 1) * w;
          const w2 = left + (top - 1) * w;
          const w3 = (left - rh) + (top + rh - 1) * w;
          const w4 = (left + rw) + (top + rw - 1) * w;
          rectsSum += (I.tilt[w1] + I.tilt[w2] - I.tilt[w3] - I.tilt[w4]) * weight;
        } else {
          const w1 = top * w + left;
          const w2 = w1 + rw;
          const w3 = w1 + rh * w;
          const w4 = w3 + rw;
          rectsSum += (I.sat[w1] - I.sat[w2] - I.sat[w3] + I.sat[w4]) * weight;
        }
      }
      const nodeThreshold = data[p++];
      const nodeLeft = data[p++];
      const nodeRight = data[p++];
      stageSum += rectsSum * inv < nodeThreshold * sd ? nodeLeft : nodeRight;
    }
    if (stageSum < stageThreshold) return false;
  }
  return true;
}

// Agrupa ventanas que se solapan; devuelve {x,y,width,height,total}.
function merge(rects) {
  const parent = rects.map((_, i) => i);
  const find = (x) => { while (parent[x] !== x) { parent[x] = parent[parent[x]]; x = parent[x]; } return x; };
  for (let i = 0; i < rects.length; i++) {
    for (let j = i + 1; j < rects.length; j++) {
      const a = rects[i]; const b = rects[j];
      const x1 = Math.max(a.x, b.x); const y1 = Math.max(a.y, b.y);
      const x2 = Math.min(a.x + a.width, b.x + b.width); const y2 = Math.min(a.y + a.height, b.y + b.height);
      if (x2 <= x1 || y2 <= y1) continue;
      const ov = (x2 - x1) * (y2 - y1);
      if (ov / (a.width * a.height) >= 0.5 && ov / (b.width * b.height) >= 0.5) parent[find(i)] = find(j);
    }
  }
  const groups = new Map();
  rects.forEach((r, i) => {
    const k = find(i);
    const g = groups.get(k) ?? { total: 0, x: 0, y: 0, width: 0, height: 0 };
    g.total++; g.x += r.x; g.y += r.y; g.width += r.width; g.height += r.height;
    groups.set(k, g);
  });
  return [...groups.values()].map((g) => ({
    total: g.total,
    x: Math.round(g.x / g.total), y: Math.round(g.y / g.total),
    width: Math.round(g.width / g.total), height: Math.round(g.height / g.total),
  }));
}

// cascade: tabla de parseCascade. rgba: píxeles RGBA de w*h. Devuelve caras {x,y,width,height,total} en esas coordenadas.
// maxWindows evita gastar demasiado tiempo (límite de CPU de la función).
export function detectFaces(rgba, w, h, cascade, opts = {}) {
  const FACE_CASCADE = cascade;
  const { initialScale = 1.0, scaleFactor = 1.25, stepSize = 1.5, minNeighbors = 2, maxWindows = 4_000_000 } = opts;
  const I = integrals(rgba, w, h);
  const rects = [];
  let scale = initialScale * scaleFactor;
  let bw = (scale * FACE_CASCADE[0]) | 0;
  let bh = (scale * FACE_CASCADE[1]) | 0;
  let windows = 0;
  while (bw < w && bh < h) {
    const step = (scale * stepSize + 0.5) | 0;
    for (let i = 0; i < h - bh; i += step) {
      for (let j = 0; j < w - bw; j += step) {
        if (++windows > maxWindows) return merge(rects).filter((f) => f.total >= minNeighbors);
        if (evalStages(FACE_CASCADE, I, i, j, w, bw, bh, scale)) rects.push({ x: j, y: i, width: bw, height: bh });
      }
    }
    scale *= scaleFactor;
    bw = (scale * FACE_CASCADE[0]) | 0;
    bh = (scale * FACE_CASCADE[1]) | 0;
  }
  return merge(rects).filter((f) => f.total >= minNeighbors);
}
