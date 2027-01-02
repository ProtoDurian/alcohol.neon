import { ErrorLog } from '../core/errorLog';
import { LaunchTimeline } from '../core/launchTimeline';
import { Err, Ok, Problem, type Result } from '../core/problem';
import type { Decoder } from './decode';

type Token = () => Promise<string | null>;
type Options = {
  requiresAuth?: boolean;
  query?: Record<string, string | boolean | number | null | undefined>;
  extraHeaders?: Record<string, string>;
};
type Transport = (url: string, init: RequestInit) => Promise<Response>;
export class ApiClient {
  static readonly timeout = 20000;
  static randomBytes: (length: number) => Uint8Array = (length: number) =>
    crypto.getRandomValues(new Uint8Array(length));
  constructor(
    readonly baseUrl: string,
    private tokenProvider: Token,
    private renewToken?: (refused: string) => Promise<string | null>,
    private transport: Transport = fetch,
  ) {}
  static routeOf(path: string) {
    return path
      .split('/')
      .map(s => (/\d/.test(s) && !/^v\d/.test(s) ? '{id}' : s))
      .join('/');
  }
  static newTraceparent() {
    const hex = Array.from(ApiClient.randomBytes(24), b => b.toString(16).padStart(2, '0')).join('');
    return `00-${hex.slice(0, 32)}-${hex.slice(32)}-01`;
  }
  private async request(url: string, init: RequestInit) {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), ApiClient.timeout);
    try {
      const res = await this.transport(url, { ...init, signal: controller.signal });
      return { status: res.status, body: await res.text(), retry: res.headers.get('retry-after') };
    } catch (error) {
      if (controller.signal.aborted) throw new DOMException('Request timed out', 'TimeoutError');
      throw error;
    } finally {
      clearTimeout(timer);
    }
  }
  async warmUp() {
    try {
      await this.request(`${this.baseUrl.replace(/\/$/, '')}/`, { method: 'GET' });
    } catch {
      /* The next request can open its own connection. */
    }
  }
  get<T>(path: string, decode: Decoder<T>, options?: Options) {
    return this.send('GET', path, null, decode, options);
  }
  post<T>(path: string, body: unknown, decode: Decoder<T>, options?: Options) {
    return this.send('POST', path, body, decode, options);
  }
  put<T>(path: string, body: unknown, decode: Decoder<T>, options?: Options) {
    return this.send('PUT', path, body, decode, options);
  }
  patch<T>(path: string, body: unknown, decode: Decoder<T>, options?: Options) {
    return this.send('PATCH', path, body, decode, options);
  }
  delete(path: string, options: Options & { body?: unknown } = {}) {
    return this.send<void>('DELETE', path, options.body, () => {}, options);
  }
  private async send<T>(
    method: string,
    path: string,
    body: unknown,
    decode: Decoder<T>,
    options: Options = {},
  ): Promise<Result<T>> {
    const start = performance.now();
    const elapsed = () => Math.round(performance.now() - start);
    const request = `${method} ${ApiClient.routeOf(path.split('?')[0])}`;
    let tries = 1;
    let traceId: string | undefined;
    const fail = (problem: Problem, retryAfter?: number) => {
      const full = problem.withRequest({ traceId, request, at: new Date(), retryAfter });
      ErrorLog.record(full, elapsed(), tries);
      return new Err(full);
    };
    try {
      traceId = ApiClient.newTraceparent();
      const headers: Record<string, string> = {
        Accept: 'application/json',
        traceparent: traceId,
        ...options.extraHeaders,
      };
      const token = options.requiresAuth === false ? null : await this.tokenProvider();
      if (token === null && options.requiresAuth !== false) return fail(Problem.unauthenticated);
      if (token !== null) headers.Authorization = `Bearer ${token}`;
      const tokenMs = elapsed();
      const query = new URLSearchParams(path.split('?')[1]);
      for (const [key, value] of Object.entries(options.query ?? {})) if (value != null) query.set(key, String(value));
      const url = this.baseUrl.replace(/\/$/, '') + path.split('?')[0] + (query.toString() ? `?${query}` : '');
      const encoded = body != null ? JSON.stringify(body) : method === 'GET' || method === 'DELETE' ? undefined : '{}';
      if (encoded !== undefined) headers['Content-Type'] = 'application/json';
      const call = () => this.request(url, { method, headers: { ...headers }, body: encoded });
      let res = await call().catch(error => {
        if (method !== 'GET' || !(error instanceof TypeError)) throw error;
        tries++;
        return call();
      });
      if (res.status === 401 && token !== null) {
        const fresh = await (this.renewToken ? this.renewToken(token) : this.tokenProvider());
        if (fresh === null) return fail(Problem.unauthenticated);
        if (fresh !== token) {
          headers.Authorization = `Bearer ${fresh}`;
          tries++;
          res = await call();
        }
      }
      LaunchTimeline.mark(`${request} ${res.status} ${elapsed()}ms (token ${tokenMs}ms)`);
      if (res.status < 200 || res.status >= 300) {
        let p: Problem;
        try {
          p = Problem.fromJson(JSON.parse(res.body));
          if (!p.status) p = p.withStatus(res.status);
        } catch {
          p = Problem.local(`HTTP ${res.status}`, { status: res.status, detail: res.body.slice(0, 200) || null });
        }
        return fail(p, res.retry && /^[+-]?\d+$/.test(res.retry) ? Number(res.retry) : undefined);
      }
      try {
        return new Ok(decode(method === 'DELETE' || !res.body ? null : JSON.parse(res.body)));
      } catch (error) {
        return fail(Problem.decoding(error));
      }
    } catch (error) {
      return fail(Problem.network(error));
    }
  }
}
