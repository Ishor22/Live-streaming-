import { after, NextRequest, NextResponse } from 'next/server';
import { z, ZodError } from 'zod';

export class HttpError extends Error {
  constructor(public status: number, public code: string, message: string) {
    super(message);
  }
}
export const notFound = (what = 'Not found') => new HttpError(404, 'not_found', what);

type Params = Record<string, string>;
type Handler = (req: NextRequest, params: Params) => Promise<unknown>;

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** Wraps a route: JSON in/out and one consistent error shape. */
export function route(handler: Handler, { idPattern = UUID }: { idPattern?: RegExp } = {}) {
  return async (req: NextRequest, ctx: { params: Promise<Params> }) => {
    try {
      const params = await ctx.params;
      if (params?.id !== undefined && !idPattern.test(params.id)) throw notFound();
      const out = await handler(req, params);
      if (out instanceof Response) return out;
      return NextResponse.json(out ?? { ok: true }, { headers: { 'Cache-Control': 'no-store' } });
    } catch (e) {
      if (e instanceof HttpError) return fail(e.status, e.code, e.message);
      if (e instanceof ZodError) {
        const issue = e.issues[0];
        return fail(400, 'invalid_input', `${issue.path.join('.') || 'body'}: ${issue.message}`);
      }
      console.error(e);
      return fail(500, 'server_error', 'Something went wrong. Please try again.');
    }
  };
}

const fail = (status: number, code: string, message: string) =>
  NextResponse.json({ error: { code, message } }, { status });

export async function body<S extends z.ZodType>(req: NextRequest, schema: S): Promise<z.infer<S>> {
  const raw = await req.text();
  if (raw.length > 600_000) throw new HttpError(413, 'too_large', 'Request is too large');
  let json: unknown;
  try {
    json = JSON.parse(raw || '{}');
  } catch {
    throw new HttpError(400, 'invalid_input', 'Body must be JSON');
  }
  return schema.parse(json);
}

/** Runs work after the response is sent, without failing the request. */
export function background(work: () => Promise<unknown>) {
  after(() => work().catch((e) => console.error('background task failed', e)));
}
