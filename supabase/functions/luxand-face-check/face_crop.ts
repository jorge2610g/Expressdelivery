// Recorte automático de la cara del carnet (piloto Luxand). Todo en memoria y SIN llamadas
// extra a Luxand: un detector local (Haar/Viola-Jones, librería pura) busca la cara pequeña,
// probando el carnet derecho y girado 90°/270°/180° (fotos de carnet de lado). Después se
// recorta con ~40 % de margen y se agranda si queda pequeña; ese recorte es lo que se compara.
// Esta copia es idéntica en luxand-face-check y luxand-stored-photos-check (lo verifica una prueba).
import { Image } from 'https://deno.land/x/imagescript@1.3.0/mod.ts';
import { detectFaces, parseCascade } from './face_detector.mjs';
import { cropBox, exifOrientation, orientPixels, upscaleSize, worthCropping } from './face_geometry.mjs';

const CASCADE_URL = 'https://cdn.jsdelivr.net/npm/tracking@1.1.3/build/data/face-min.js';
const MAX_SIDE = 1800; // tamaño máximo de trabajo de la foto (límite de CPU de la función)
const WORK_SIDE = 720; // la búsqueda de la cara se hace en una copia pequeña
const ROTATIONS = [1, 6, 8, 3]; // sin girar, 90° horario, 90° antihorario, 180° (códigos EXIF)
const FINE_SIDE = 900; // segunda pasada: copia más grande para caras pequeñas
const FINE_ROTATIONS = [1]; // solo derecho: cada pasada fina cuesta unos 450 ms de CPU

export type Prepared = { img: any; width: number; height: number };
export type Found = { rot: number; face: { left: number; top: number; right: number; bottom: number }; neighbors: number };

// Decodifica, reduce y corrige la orientación EXIF. null si no se puede leer.
export async function prepareForDetection(bytes: Uint8Array): Promise<Prepared | null> {
  try {
    let img: any = await Image.decode(bytes);
    const longest = Math.max(img.width, img.height);
    if (longest > MAX_SIDE) {
      const f = MAX_SIDE / longest;
      img = img.resize(Math.round(img.width * f), Math.round(img.height * f));
    }
    const o = exifOrientation(bytes);
    if (o > 1) {
      const r = orientPixels(img.bitmap, img.width, img.height, o);
      const turned = new Image(r.w, r.h);
      turned.bitmap.set(r.data);
      img = turned;
    }
    return { img, width: img.width, height: img.height };
  } catch {
    return null;
  }
}

let cascadeCache: Float64Array | null = null;
// Descarga (una vez) los datos del detector. null si no se pudo: entonces no se recorta.
export async function loadCascade(): Promise<Float64Array | null> {
  if (cascadeCache) return cascadeCache;
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), 10_000);
  try {
    const res = await fetch(CASCADE_URL, { signal: ctrl.signal });
    if (!res.ok) return null;
    cascadeCache = parseCascade(await res.text());
    return cascadeCache;
  } catch {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

// Busca la cara más probable. Devuelve su rectángulo en la foto ya girada `rot` (tamaño completo).
// Se prueban varios tamaños de trabajo: el detector (Haar) es sensible a la escala y la cara pequeña de un
// carnet sostenido en la mano se le escapa en un tamaño y aparece en otro. Se corta en cuanto una pasada
// halla una cara con 2 o más aciertos; si solo hubo hallazgos dudosos (1 acierto) se usa el mejor al final.
// Todo con tope de tiempo (límite de CPU de la función). Un recorte equivocado no aprueba a nadie: la
// similitud decide después.
const FIRST_PASS = { stepSize: 2, scaleFactor: 1.25 };
const FINE_PASS = { stepSize: 1.5, scaleFactor: 1.15, minNeighbors: 1, maxWindows: 500_000 };
const SCALE_PASSES: { side: number; opts: Record<string, number> }[] = [
  { side: 640, opts: FIRST_PASS },
  { side: 560, opts: FINE_PASS },
  { side: 480, opts: FINE_PASS },
  { side: 800, opts: FIRST_PASS },
  { side: 400, opts: FINE_PASS },
  { side: FINE_SIDE, opts: FINE_PASS },
];

export function findDocumentFace(p: Prepared, cascade: Float64Array, budgetMs = 450): Found | null {
  const started = Date.now();
  let weak: Found | null = null;
  const scan = (workSide: number, rotations: number[], opts: Record<string, number>, until: number): Found | null => {
    const f = Math.min(1, workSide / Math.max(p.width, p.height));
    const work = f < 1 ? p.img.clone().resize(Math.max(1, Math.round(p.width * f)), Math.max(1, Math.round(p.height * f))) : p.img;
    for (const rot of rotations) {
      if (Date.now() - started > until) break;
      const r = orientPixels(work.bitmap, work.width, work.height, rot);
      const faces = detectFaces(r.data, r.w, r.h, cascade, opts);
      if (faces.length === 0) continue;
      faces.sort((a: any, b: any) => b.total * b.width - a.total * a.width);
      const best = faces[0];
      const k = 1 / f;
      const found: Found = {
        rot,
        neighbors: best.total,
        face: { left: best.x * k, top: best.y * k, right: (best.x + best.width) * k, bottom: (best.y + best.height) * k },
      };
      if (best.total >= 2) return found;
      if (!weak || found.neighbors > weak.neighbors) weak = found;
    }
    return null;
  };
  // Primera pasada: el carnet derecho y girado (fotos de lado).
  const first = scan(WORK_SIDE, ROTATIONS, FIRST_PASS, budgetMs);
  if (first) return first;
  // Siguientes: derecho, en otros tamaños.
  for (const pass of SCALE_PASSES) {
    if (Date.now() - started > budgetMs * 3) break;
    const hit = scan(pass.side, FINE_ROTATIONS, pass.opts, budgetMs * 3);
    if (hit) return hit;
  }
  return weak;
}

export type Cropped = { jpeg: Uint8Array; cropped: boolean; rot: number; box: { x: number; y: number; w: number; h: number }; out: { w: number; h: number } };

// Recorta la cara con margen, la endereza si el carnet estaba de lado y la agranda si quedó pequeña.
export async function cropToFace(p: Prepared, found: Found): Promise<Cropped> {
  let img: any = p.img;
  if (found.rot !== 1) {
    const r = orientPixels(p.img.bitmap, p.width, p.height, found.rot);
    img = new Image(r.w, r.h);
    img.bitmap.set(r.data);
  }
  const box = cropBox(found.face, img.width, img.height, 0.4);
  if (!worthCropping(box, img.width, img.height) && found.rot === 1) {
    return { jpeg: await img.encodeJPEG(90), cropped: false, rot: 1, box, out: { w: img.width, h: img.height } };
  }
  let c: any = img.clone().crop(box.x, box.y, box.w, box.h);
  const up = upscaleSize(c.width, c.height);
  if (up.scale > 1) c = c.resize(up.w, up.h);
  return { jpeg: await c.encodeJPEG(92), cropped: true, rot: found.rot, box, out: { w: c.width, h: c.height } };
}
