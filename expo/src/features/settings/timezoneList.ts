import { zones } from './zones';

/** Offline IANA choices when platform discovery is unavailable. */
export const bundledTimezones = () => zones.trim().split(/\s+/);

export const timezoneDiscoveryNotice =
  'Device timezone discovery is unavailable. Choose your region from the bundled timezone list, or retry discovery. Your selection is kept.';

/** The last part of an IANA id, as people say it: `America/New_York` -> "New York". */
export const timezoneCity = (id: string) => id.split('/').at(-1)?.replaceAll('_', ' ') ?? id;

/** Matching zones by region, in the list's order. A zone without a region, such as `UTC`, goes under Other. */
export function timezoneGroups(timezones: string[], query: string) {
  const q = query.trim().toLowerCase().replaceAll(' ', '_');
  const groups = new Map<string, string[]>();
  for (const id of timezones) {
    if (q && !id.toLowerCase().includes(q)) continue;
    const slash = id.indexOf('/');
    const region = slash < 0 ? 'Other' : id.slice(0, slash);
    const ids = groups.get(region);
    if (ids) ids.push(id);
    else groups.set(region, [id]);
  }
  return [...groups];
}
