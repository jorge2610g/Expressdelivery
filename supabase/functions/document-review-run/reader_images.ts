// Prepara las fotos para el lector SIN decodificarlas: solo revisa el formato y las pasa a base64.
// Antes se decodificaban (dos veces cada una) con una librería de imágenes, y con el carnet (dos fotos)
// la función se pasaba del límite de CPU/memoria de Supabase y moría a mitad (código 546), dejando el
// trabajo «running» sin cerrar. Las fotos que sube la app ya vienen reducidas (<= ~0,5 MB) y el lector
// acepta fotos grandes y giradas, así que no hace falta tocarlas. Todo en memoria; no se guarda nada.

// Tope por foto (el lector admite 20 MB por pedido; frente + reverso en base64 quedan muy por debajo).
export const MAX_BYTES = 5 * 1024 * 1024;

export function sniffImage(bytes: Uint8Array): 'image/jpeg' | 'image/png' | null {
  if (bytes.length > 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) return 'image/jpeg';
  if (bytes.length > 4 && bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e && bytes[3] === 0x47) return 'image/png';
  return null;
}

export function toBase64(bytes: Uint8Array): string {
  const parts: string[] = [];
  const chunk = 0x8000;
  for (let i = 0; i < bytes.length; i += chunk) parts.push(String.fromCharCode(...bytes.subarray(i, i + chunk)));
  return btoa(parts.join(''));
}
