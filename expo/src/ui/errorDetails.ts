import { ErrorLog } from '../core/errorLog';
import type { ErrorWords } from '../core/errorWords';
import type { Problem } from '../core/problem';

const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const two = (n: number) => String(n).padStart(2, '0');

export function errorDetails(problem: Problem, words: ErrorWords) {
  const at = problem.at ?? new Date();
  const offset = -at.getTimezoneOffset();
  const zone = `${offset < 0 ? '-' : '+'}${two(Math.floor(Math.abs(offset) / 60))}:${two(Math.abs(offset) % 60)}`;
  const date = `${at.getDate()} ${months[at.getMonth()]}`;
  const minute = two(at.getMinutes());
  const code = problem.codeLabel;
  const status = problem.status;
  const label = status === 0 ? (code ?? '-') : code ? `${code}, ${status}` : String(status);
  const copyCode = status && code ? `${code} (${status})` : label;
  const text = [
    `${ErrorLog.app}, ${ErrorLog.os}`,
    `${words.headline}. ${words.line}`,
    `${date} ${at.getFullYear()}, ${two(at.getHours())}:${minute} ${zone}`,
    `Code: ${copyCode}`,
    ...(problem.traceId ? [`Reference: ${problem.traceId}`] : []),
    ...(problem.request ? [`Request: ${problem.request}`] : []),
    `Server said: ${problem.detail?.trim() ? problem.detail : problem.title}`,
  ].join('\n');
  return { label, time: `${date}, ${at.getHours()}:${minute}`, text };
}
