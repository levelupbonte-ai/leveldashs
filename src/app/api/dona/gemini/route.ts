import { NextResponse, type NextRequest } from 'next/server';
import * as z from 'zod';
import { geminiRotator } from '@/lib/ai/gemini';
import { createAnonClient } from '@/lib/supabase/anon';
import { readJsonBody } from '@/lib/validation/http';

// Gemini for Dona's relay on levelup-ecosystem.com (photos, PDFs, web search),
// called by that site's SERVER only: `Authorization: Bearer <DONA_RELAY_KEY>`,
// checked by the database (dona_relay_ok). The Gemini keys stay here. Nothing
// is stored or logged: the question and the file are only passed to Gemini.
//
//   POST { system, prompt, web, file?, maxTokens? } -> { text, chunks }
//   502 { error: 'no_answer' } when no model answers.

export const maxDuration = 60;

const KEY = /^dona_[0-9a-f]{64}$/;
const MODELS = (process.env.DONA_WEB_MODELS || 'gemini-3.5-flash,gemini-3.1-flash-lite')
  .split(',')
  .map((m) => m.trim())
  .filter(Boolean);

const Body = z.strictObject({
  system: z.string().min(1).max(40_000),
  prompt: z.string().min(1).max(30_000),
  web: z.boolean(),
  file: z
    .strictObject({
      mimeType: z.enum(['image/jpeg', 'image/png', 'image/webp', 'application/pdf']),
      data: z
        .string()
        .max(3_500_000)
        .regex(/^[A-Za-z0-9+/]+={0,2}$/)
    })
    .nullable()
    .optional(),
  maxTokens: z.number().int().min(100).max(1200).optional()
});

const json = (status: number, body: unknown) =>
  NextResponse.json(body, { status, headers: { 'Cache-Control': 'no-store' } });

export async function POST(request: NextRequest) {
  const key = request.headers.get('authorization')?.replace(/^Bearer\s+/i, '') ?? '';
  if (!KEY.test(key)) return json(401, { error: 'unauthorized' });
  // Server-to-server: no browser origin; the relay key is the proof.
  const parsed = await readJsonBody(request, Body, { maxBytes: 3_800_000, allowCrossOrigin: true });
  if (!parsed.ok) return parsed.response;
  const { data: ok, error } = await createAnonClient().rpc('dona_relay_ok', { p_key: key });
  if (error) return json(503, { error: 'unavailable' });
  if (ok !== true) return json(401, { error: 'unauthorized' });

  const { system, prompt, web, file, maxTokens } = parsed.data;
  // Why each model failed (no question, no file): returned to the relay only, which logs it
  // (this app strips console output in production).
  const reasons: string[] = [];
  for (const model of MODELS) {
    try {
      const result = await geminiRotator.executeWithRotation(async (ai) => {
        const resp = await ai.models.generateContent({
          model,
          contents: [
            {
              role: 'user',
              parts: [
                ...(file ? [{ inlineData: { mimeType: file.mimeType, data: file.data } }] : []),
                { text: prompt }
              ]
            }
          ],
          config: {
            systemInstruction: system,
            ...(web ? { tools: [{ googleSearch: {} }] } : {}),
            temperature: 0.3,
            maxOutputTokens: maxTokens ?? 900,
            abortSignal: AbortSignal.timeout(file ? 35_000 : 25_000)
          }
        });
        const chunks = (resp.candidates?.[0]?.groundingMetadata?.groundingChunks ?? [])
          .slice(0, 10)
          .map((c) => ({ web: { uri: c.web?.uri ?? '', title: c.web?.title ?? '' } }));
        return { text: (resp.text ?? '').trim(), chunks };
      }, 2);
      if (result.text) return json(200, result);
      reasons.push(`${model}: empty answer`);
    } catch (err) {
      reasons.push(`${model}: ${err instanceof Error ? err.message.slice(0, 160) : 'error'}`);
    }
  }
  return json(502, { error: 'no_answer', reasons });
}
