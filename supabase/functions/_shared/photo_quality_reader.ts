import { MAX_BYTES, sniffImage, toBase64 } from '../document-review-run/reader_images.ts';
import { PHOTO_PROMPT, PHOTO_SCHEMA, readPhotoQuality } from './photo_quality.mjs';

export type PhotoQuality = { status: 'accepted' | 'rejected' | 'error'; reasons: string[] };

// Gemini mira una foto de perfil de «driver-onboarding». Nunca lanza: si no responde, «error» (no se decide nada).
export async function readPhoto(admin: any, path: string): Promise<PhotoQuality> {
  const failed: PhotoQuality = { status: 'error', reasons: [] };
  const key = Deno.env.get('GEMINI_API_KEY');
  if (!key) return failed;
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), 15000);
  try {
    const { data } = await admin.storage.from('driver-onboarding').download(path);
    if (!data) return failed;
    const bytes = new Uint8Array(await data.arrayBuffer());
    const mime = bytes.length <= MAX_BYTES ? sniffImage(bytes) : null;
    if (!mime) return failed;
    const model = Deno.env.get('GEMINI_DOCUMENT_MODEL') || 'gemini-3.1-flash-lite';
    const res = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'x-goog-api-key': key },
      body: JSON.stringify({
        contents: [{ role: 'user', parts: [{ text: PHOTO_PROMPT }, { inlineData: { mimeType: mime, data: toBase64(bytes) } }] }],
        generationConfig: { temperature: 0, responseMimeType: 'application/json', responseSchema: PHOTO_SCHEMA, maxOutputTokens: 600 },
      }),
      signal: ctrl.signal,
    });
    if (!res.ok) {
      console.error('photo quality reader failed', res.status);
      await res.body?.cancel();
      return failed;
    }
    return readPhotoQuality(await res.json()) as PhotoQuality;
  } catch (e) {
    console.error('photo quality reader error', e instanceof Error ? e.name : 'unknown');
    return failed;
  } finally {
    clearTimeout(timer);
  }
}
