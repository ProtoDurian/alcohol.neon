export function formatStandardDate(date: Date) {
  const pad = (n: number) => String(n).padStart(2, '0');
  return [pad(date.getDate()), pad(date.getMonth() + 1), String(date.getFullYear()).padStart(4, '0')].join('-');
}
export function tryParseStandardDate(value?: string | null) {
  const parts = value?.split('-');
  if (parts?.length !== 3 || parts.some(s => !/^\+?\d+$/.test(s))) return null;
  const [day, month, year] = parts.map(Number);
  const date = new Date(0);
  date.setFullYear(year, month - 1, day);
  date.setHours(0, 0, 0, 0);
  return date.getDate() === day && date.getMonth() === month - 1 && date.getFullYear() === year ? date : null;
}
