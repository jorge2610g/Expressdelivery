// Prepara la foto del carnet para el lector: valida el formato y, solo si es grande, la reduce
// (lado largo 1600 px) corrigiendo la orientación EXIF. Todo en memoria; no se guarda nada.
import { Image } from 'https://deno.land/x/imagescript@1.3.0/mod.ts';
import { exifOrientation, orientPixels } from './face_geometry.mjs';

export const MAX_BYTES = 6 * 1024 * 1024;
const RESIZE_OVER_SIDE = 2000;
const RESIZE_OVER_BYTES = 3 * 1024 * 1024;
const TARGET_SIDE = 1600;

export function sniffImage(bytes: Uint8Array): 'image/jpeg' | 'image/png' | null {
  if (bytes.length > 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) return 'image/jpeg';
  if (bytes.length > 4 && bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e && bytes[3] === 0x47) return 'image/png';
  return null;
}

export function decodeBase64(b64: string): Uint8Array | null {
  try {
    const bin = atob(b64.replace(/^data:[^,]*,/, '').replace(/\s+/g, ''));
    const out = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
    return out;
  } catch {
    return null;
  }
}

export function toBase64(bytes: Uint8Array): string {
  let s = '';
  const chunk = 0x8000;
  for (let i = 0; i < bytes.length; i += chunk) s += String.fromCharCode(...bytes.subarray(i, i + chunk));
  return btoa(s);
}

export async function prepareForReader(
  bytes: Uint8Array,
  mime: 'image/jpeg' | 'image/png',
): Promise<{ bytes: Uint8Array; mime: 'image/jpeg' | 'image/png'; resized: boolean }> {
  if (bytes.length <= RESIZE_OVER_BYTES) {
    // Pequeña: se manda tal cual salvo que el lado largo sea enorme (se decide al decodificar).
    try {
      const img: any = await Image.decode(bytes);
      if (Math.max(img.width, img.height) <= RESIZE_OVER_SIDE) return { bytes, mime, resized: false };
    } catch {
      return { bytes, mime, resized: false };
    }
  }
  try {
    let img: any = await Image.decode(bytes);
    const longest = Math.max(img.width, img.height);
    if (longest > TARGET_SIDE) {
      const f = TARGET_SIDE / longest;
      img = img.resize(Math.round(img.width * f), Math.round(img.height * f));
    }
    const o = exifOrientation(bytes);
    if (o > 1) {
      const r = orientPixels(img.bitmap, img.width, img.height, o);
      const turned = new Image(r.w, r.h);
      turned.bitmap.set(r.data);
      img = turned;
    }
    return { bytes: await img.encodeJPEG(85), mime: 'image/jpeg', resized: true };
  } catch {
    return { bytes, mime, resized: false };
  }
}
