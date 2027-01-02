import { type ErrorLevel, ErrorWords } from './errorWords';
import type { Problem } from './problem';

// fallow-ignore-next-line unused-export
export class ErrorEntry {
  shown?: string;
  constructor(
    readonly problem: Problem,
    readonly level: ErrorLevel,
    readonly ms?: number,
    readonly tries = 1,
  ) {}
  static safeData(data: Record<string, unknown>) {
    return Object.fromEntries(
      Object.entries(data).map(([key, value]) => [
        key,
        /(id|identifier|email|name|token|errors)$/i.test(key) ? '…' : value,
      ]),
    );
  }
  line(w: ErrorWords) {
    const p = this.problem;
    return [
      `${this.level.toUpperCase()} ${w.headline}: ${w.line}`,
      `code=${p.codeLabel ?? '-'} status=${p.status} scenario=${w.scenario}`,
      p.request ? `request="${p.request}" ms=${this.ms ?? '-'} try=${this.tries}` : '',
      p.traceId ? `trace=${p.traceId} ref=${p.reference}` : '',
      `app="${ErrorLog.app}" os="${ErrorLog.os}"`,
      `server_title=${JSON.stringify(p.title)}`,
      p.detail ? `server_detail=${JSON.stringify(p.detail)}` : '',
      p.data ? `server_data=${JSON.stringify(ErrorEntry.safeData(p.data))}` : '',
      p.errors ? `server_errors=${JSON.stringify(Object.keys(p.errors))}` : '',
    ]
      .filter(Boolean)
      .join(' ');
  }
}
const entries: ErrorEntry[] = [];
export const ErrorLog = {
  keep: 20,
  app: 'LazyTax',
  os: 'web',
  init(version: string, os: string) {
    this.app = `LazyTax ${version}`;
    this.os = os;
  },
  get entries() {
    return entries.slice();
  },
  clear() {
    entries.length = 0;
  },
  record(problem: Problem, ms?: number, tries = 1) {
    const words = ErrorWords.of(problem);
    const entry = new ErrorEntry(problem, words.level, ms, tries);
    entries.push(entry);
    if (entries.length > this.keep) entries.shift();
    // Server text can include private values. Only the local summary goes to the console.
    console.info(
      words.level.toUpperCase(),
      problem.codeLabel,
      problem.status,
      problem.request,
      problem.reference,
      ms,
      tries,
    );
    return entry;
  },
  of(problem: Problem) {
    return entries
      .slice()
      .reverse()
      .find(e => e.problem === problem || (problem.traceId !== null && e.problem.traceId === problem.traceId));
  },
};
