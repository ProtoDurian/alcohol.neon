export type Decoder<T> = (value: unknown) => T;
export function object(value: unknown): Record<string, unknown> {
  if (!value || typeof value !== 'object' || Array.isArray(value)) throw new Error('Expected object');
  return value as Record<string, unknown>;
}
export function text(value: unknown) {
  if (typeof value !== 'string') throw new Error('Expected string');
  return value;
}
export function flag(value: unknown) {
  if (typeof value !== 'boolean') throw new Error('Expected boolean');
  return value;
}
export function decimal(value: unknown) {
  if (typeof value !== 'number' || !Number.isFinite(value)) throw new Error('Expected number');
  return value;
}
export const integer = (value: unknown) => Math.trunc(decimal(value));
export const unknownValue = (value: unknown) => value;
export function instant(value: unknown) {
  const raw = text(value);
  const date = new Date(raw);
  if (!Number.isFinite(date.getTime())) throw new Error('Expected date');
  return date;
}
export function list<T>(decode: Decoder<T>): Decoder<T[]> {
  return value => {
    if (!Array.isArray(value)) throw new Error('Expected list');
    return value.map(decode);
  };
}
export function model<T>(fields: { [K in keyof T]-?: Decoder<T[K]> | [Decoder<T[K]>] }): Decoder<T> {
  return value => {
    const data = object(value);
    const decoded: Record<string, unknown> = {};
    for (const key of Object.keys(fields) as (keyof T & string)[]) {
      const field = fields[key];
      const raw = data[key];
      decoded[key] = Array.isArray(field) ? (raw == null ? null : field[0](raw)) : field(raw);
    }
    return decoded as T;
  };
}
