import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { detectFaces, parseCascade } from './face_detector.mjs';
import { cropBox, exifOrientation, orientPixels, upscaleSize, worthCropping } from './face_geometry.mjs';

test('recuadro con 40 % de margen y sin salirse de la imagen', () => {
  const box = cropBox({ left: 100, top: 100, right: 200, bottom: 220 }, 1000, 800);
  assert.deepEqual(box, { x: 60, y: 52, w: 180, h: 216 });
  const edge = cropBox({ left: 5, top: 5, right: 105, bottom: 125 }, 120, 130);
  assert.deepEqual(edge, { x: 0, y: 0, w: 120, h: 130 });
});

test('agranda recortes pequeños y no toca los grandes', () => {
  assert.deepEqual(upscaleSize(800, 600), { w: 800, h: 600, scale: 1 });
  const u = upscaleSize(160, 200);
  assert.equal(u.h, 640);
  assert.equal(u.w, 512);
  const tiny = upscaleSize(40, 40);
  assert.ok(tiny.scale <= 6);
});

test('no recorta si el recuadro ya es casi toda la imagen', () => {
  assert.equal(worthCropping({ x: 0, y: 0, w: 100, h: 100 }, 100, 100), false);
  assert.equal(worthCropping({ x: 0, y: 0, w: 300, h: 200 }, 1000, 700), true);
});

function jpegWithOrientation(o, little) {
  const tiff = little
    ? [0x49, 0x49, 0x2a, 0, 8, 0, 0, 0, 1, 0, 0x12, 0x01, 3, 0, 1, 0, 0, 0, o, 0, 0, 0, 0, 0, 0, 0]
    : [0x4d, 0x4d, 0, 0x2a, 0, 0, 0, 8, 0, 1, 0x01, 0x12, 0, 3, 0, 0, 0, 1, 0, o, 0, 0, 0, 0, 0, 0];
  const body = [0x45, 0x78, 0x69, 0x66, 0, 0, ...tiff];
  const len = body.length + 2;
  return new Uint8Array([0xff, 0xd8, 0xff, 0xe1, len >> 8, len & 255, ...body, 0xff, 0xd9]);
}

test('lee la orientación EXIF', () => {
  assert.equal(exifOrientation(jpegWithOrientation(6, true)), 6);
  assert.equal(exifOrientation(jpegWithOrientation(8, false)), 8);
  assert.equal(exifOrientation(new Uint8Array([0xff, 0xd8, 0xff, 0xd9, 0, 0, 0, 0, 0, 0, 0, 0])), 1);
  assert.equal(exifOrientation(new Uint8Array([1, 2, 3])), 1);
});

test('gira los píxeles según EXIF', () => {
  // Imagen 3x2: píxel (0,0) marcado con 255 en R.
  const w = 3; const h = 2;
  const px = new Uint8ClampedArray(w * h * 4);
  px[0] = 255;
  const at = (r, x, y) => r.data[(y * r.w + x) * 4];
  const r6 = orientPixels(px, w, h, 6); // 90 horario: arriba-izquierda pasa a arriba-derecha
  assert.deepEqual([r6.w, r6.h], [2, 3]);
  assert.equal(at(r6, 1, 0), 255);
  const r8 = orientPixels(px, w, h, 8); // 90 antihorario: pasa a abajo-izquierda
  assert.deepEqual([r8.w, r8.h], [2, 3]);
  assert.equal(at(r8, 0, 2), 255);
  const r3 = orientPixels(px, w, h, 3);
  assert.equal(at(r3, 2, 1), 255);
  assert.equal(orientPixels(px, w, h, 1).data, px);
});

// Foto de prueba (3 caras, gris, 300x173) con licencia BSD de tracking.js.
const cascade = parseCascade(
  readFileSync(new URL('../../../test/fixtures/tracking_face_cascade_1.1.3.js', import.meta.url), 'utf8'),
);

test('lee la cascada y rechaza datos dañados', () => {
  assert.ok(cascade && cascade.length > 10000);
  assert.equal(parseCascade('nada'), null);
  assert.equal(parseCascade('new Float64Array([1,2,3])'), null);
});

function fixture() {
  const gray = readFileSync(new URL('../../../test/fixtures/faces_gray_300x173.bin', import.meta.url));
  const w = 300; const h = 173;
  const rgba = new Uint8ClampedArray(w * h * 4);
  for (let i = 0; i < w * h; i++) { rgba[i * 4] = rgba[i * 4 + 1] = rgba[i * 4 + 2] = gray[i]; rgba[i * 4 + 3] = 255; }
  return { rgba, w, h };
}

test('el detector local encuentra las caras de la foto de prueba', () => {
  const { rgba, w, h } = fixture();
  const faces = detectFaces(rgba, w, h, cascade);
  assert.ok(faces.length >= 2, `caras: ${faces.length}`);
  for (const f of faces) assert.ok(f.width > 20 && f.total >= 2);
});

test('encuentra la cara aunque la foto esté de lado y no inventa caras en blanco', () => {
  const { rgba, w, h } = fixture();
  const turned = orientPixels(rgba, w, h, 6); // foto girada 90° horario
  assert.equal(detectFaces(turned.data, turned.w, turned.h, cascade).length, 0);
  const back = orientPixels(turned.data, turned.w, turned.h, 8); // se endereza
  assert.ok(detectFaces(back.data, back.w, back.h, cascade).length >= 2);
  const blank = new Uint8ClampedArray(200 * 150 * 4).fill(200);
  assert.equal(detectFaces(blank, 200, 150, cascade).length, 0);
});
