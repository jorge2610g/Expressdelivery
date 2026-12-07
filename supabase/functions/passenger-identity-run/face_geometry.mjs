// Geometría pura (sin dependencias) para recortar la cara de un carnet.
// Se usa tanto en Deno (Edge Functions) como en Node (pruebas). No toca imágenes.

// Recuadro de recorte: cara + margen (40 % del tamaño de la cara por lado), dentro de la imagen.
export function cropBox(face, imgW, imgH, margin = 0.4) {
  const fw = face.right - face.left;
  const fh = face.bottom - face.top;
  const left = Math.max(0, Math.floor(face.left - fw * margin));
  const top = Math.max(0, Math.floor(face.top - fh * margin));
  const right = Math.min(imgW, Math.ceil(face.right + fw * margin));
  const bottom = Math.min(imgH, Math.ceil(face.bottom + fh * margin));
  return { x: left, y: top, w: Math.max(1, right - left), h: Math.max(1, bottom - top) };
}

// Si el recorte queda pequeño lo agranda (lado mayor mínimo 640 px; nunca más de 1600 ni más de 6x).
export function upscaleSize(w, h, minSide = 640, maxSide = 1600, maxFactor = 6) {
  const longest = Math.max(w, h);
  if (longest >= minSide) return { w, h, scale: 1 };
  const scale = Math.min(minSide / longest, maxFactor, maxSide / longest);
  return { w: Math.round(w * scale), h: Math.round(h * scale), scale };
}

// ¿Vale la pena recortar? No si el recuadro ya es casi toda la imagen.
export function worthCropping(box, imgW, imgH) {
  return (box.w * box.h) / (imgW * imgH) < 0.85;
}

// Orientación EXIF (1-8) de un JPEG; 1 si no hay.
export function exifOrientation(bytes) {
  if (!bytes || bytes.length < 12 || bytes[0] !== 0xff || bytes[1] !== 0xd8) return 1;
  let i = 2;
  while (i + 4 < bytes.length) {
    if (bytes[i] !== 0xff) return 1;
    const marker = bytes[i + 1];
    const len = (bytes[i + 2] << 8) | bytes[i + 3];
    if (marker === 0xe1 && len >= 14 &&
        bytes[i + 4] === 0x45 && bytes[i + 5] === 0x78 && bytes[i + 6] === 0x69 && bytes[i + 7] === 0x66) {
      const t = i + 10;
      const little = bytes[t] === 0x49;
      const u16 = (o) => (little ? bytes[t + o] | (bytes[t + o + 1] << 8) : (bytes[t + o] << 8) | bytes[t + o + 1]);
      const u32 = (o) => (little
        ? (bytes[t + o] | (bytes[t + o + 1] << 8) | (bytes[t + o + 2] << 16) | (bytes[t + o + 3] << 24)) >>> 0
        : ((bytes[t + o] << 24) | (bytes[t + o + 1] << 16) | (bytes[t + o + 2] << 8) | bytes[t + o + 3]) >>> 0);
      const ifd = u32(4);
      const count = u16(ifd);
      for (let k = 0; k < count && k < 64; k++) {
        const e = ifd + 2 + k * 12;
        if (t + e + 12 > bytes.length) return 1;
        if (u16(e) === 0x0112) {
          const v = u16(e + 8);
          return v >= 1 && v <= 8 ? v : 1;
        }
      }
      return 1;
    }
    if (marker === 0xda || marker === 0xd9) return 1;
    i += 2 + len;
  }
  return 1;
}

// Aplica la orientación EXIF (1-8) a píxeles RGBA (4 bytes por píxel). Devuelve datos nuevos.
export function orientPixels(data, w, h, o) {
  if (!o || o === 1) return { data, w, h };
  const swap = o >= 5;
  const dw = swap ? h : w;
  const dh = swap ? w : h;
  const out = new Uint8ClampedArray(dw * dh * 4);
  for (let dy = 0; dy < dh; dy++) {
    for (let dx = 0; dx < dw; dx++) {
      let sx; let sy;
      switch (o) {
        case 2: sx = w - 1 - dx; sy = dy; break;
        case 3: sx = w - 1 - dx; sy = h - 1 - dy; break;
        case 4: sx = dx; sy = h - 1 - dy; break;
        case 5: sx = dy; sy = dx; break;
        case 6: sx = dy; sy = h - 1 - dx; break;
        case 7: sx = w - 1 - dy; sy = h - 1 - dx; break;
        case 8: sx = w - 1 - dy; sy = dx; break;
        default: sx = dx; sy = dy;
      }
      const s = (sy * w + sx) * 4;
      const d = (dy * dw + dx) * 4;
      out[d] = data[s]; out[d + 1] = data[s + 1]; out[d + 2] = data[s + 2]; out[d + 3] = data[s + 3];
    }
  }
  return { data: out, w: dw, h: dh };
}
