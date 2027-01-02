import { integer, object, text } from '../api/decode';
export type Result<T> = Ok<T> | Err;
export class Ok<T> {
  // fallow-ignore-next-line unused-class-member
  readonly ok = true;
  constructor(readonly value: T) {}
}
export class Err {
  // fallow-ignore-next-line unused-class-member
  readonly ok = false;
  constructor(readonly problem: Problem) {}
}
type Details = {
  type?: string;
  status?: number;
  detail?: string | null;
  instance?: string | null;
  traceId?: string | null;
  data?: Record<string, unknown> | null;
  errors?: Record<string, string[]> | null;
  retryAfter?: number | null;
  request?: string | null;
  at?: Date | null;
};
export class Problem {
  readonly type: string;
  readonly status: number;
  readonly detail: string | null;
  readonly instance: string | null;
  readonly traceId: string | null;
  readonly data: Record<string, unknown> | null;
  readonly errors: Record<string, string[]> | null;
  readonly retryAfter: number | null;
  readonly request: string | null;
  readonly at: Date | null;
  constructor(
    readonly title: string,
    options: Details = {},
  ) {
    this.type = options.type ?? 'about:blank';
    this.status = options.status ?? 0;
    this.detail = options.detail ?? null;
    this.instance = options.instance ?? null;
    this.traceId = options.traceId ?? null;
    this.data = options.data ?? null;
    this.errors = options.errors ?? null;
    this.retryAfter = options.retryAfter ?? null;
    this.request = options.request ?? null;
    this.at = options.at ?? null;
  }
  static local(title: string, options: Details = {}) {
    return new Problem(title, options);
  }
  static unauthenticated = new Problem('Not signed in', { type: 'neon:unauthenticated', status: 401 });
  static fromJson(value: unknown) {
    const j = object(value);
    const data = j.data && typeof j.data === 'object' && !Array.isArray(j.data) ? object(j.data) : null;
    const raw = j.errors ?? data?.errors;
    const errors =
      raw && typeof raw === 'object' && !Array.isArray(raw)
        ? Object.fromEntries(
            Object.entries(raw).map(([key, v]) => [key, Array.isArray(v) ? v.map(String) : [String(v)]]),
          )
        : null;
    const optional = (v: unknown) => (v == null ? null : text(v));
    return new Problem(optional(j.title) ?? 'Error', {
      type: optional(j.type) ?? undefined,
      status: j.status == null ? 0 : integer(j.status),
      detail: optional(j.detail),
      instance: optional(j.instance),
      traceId: optional(j.traceId),
      data,
      errors,
    });
  }
  static network(error: unknown) {
    const detail = error instanceof Error ? error.message : String(error);
    if (error instanceof Error && error.name === 'TimeoutError')
      return new Problem('Timeout', { type: 'neon:timeout', detail });
    const offline =
      error instanceof TypeError ||
      /SocketException|Connection closed|Failed host lookup|Network request failed|fetch failed|connect|DNS/i.test(
        detail,
      );
    return new Problem('Offline', { type: offline ? 'neon:offline' : 'neon:network', detail });
  }
  static decoding(error: unknown) {
    return new Problem('Unexpected response', { type: 'neon:decoding', detail: String(error) });
  }
  get code() {
    if (this.type.startsWith('neon:')) return this.type;
    const parts = this.type.split(/[?#]/)[0].split('/');
    const last = parts.at(-1) ?? '';
    return parts.includes('docs') && /^[a-z][a-z0-9_]*$/.test(last) ? last : '';
  }
  get codeLabel() {
    return this.code || (this.status >= 500 ? 'server_error' : null);
  }
  // fallow-ignore-next-line unused-class-member
  get noAnswer() {
    return ['neon:offline', 'neon:network', 'neon:timeout'].includes(this.type);
  }
  get reference() {
    const trace = /^[0-9a-f]{2}-([0-9a-f]{32})-/.exec(this.traceId ?? '')?.[1].toUpperCase();
    return trace ? `${trace.slice(0, 4)}-${trace.slice(4, 8)}` : null;
  }
  withRequest(options: Details) {
    return new Problem(this.title, {
      ...this,
      ...options,
      traceId: this.traceId ?? options.traceId,
      retryAfter: options.retryAfter ?? this.retryAfter,
    });
  }
  withStatus(status: number) {
    return new Problem(this.title, { ...this, status });
  }
  toString() {
    return (
      'Problem(' +
      this.status +
      ' ' +
      (this.code || this.title) +
      (this.detail === null ? '' : `: ${this.detail}`) +
      ')'
    );
  }
}
