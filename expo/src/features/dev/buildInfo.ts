/** What scripts/ci/expo-publish.sh writes into app.json: absent on a local build. */
type Stamp = { commit?: string; branch?: string; time?: string };
type App = { version: string | null; build: string | null; id: string | null };
type Row = { label: string; value: string; copied?: string };

/** Which build this is. What nobody knows has no row, except the commit. */
export function buildRows(app: App, stamp: Stamp = {}, timeZone?: string): Row[] {
  const at = new Date(stamp.time ?? '');
  const time = Number.isNaN(at.getTime())
    ? ''
    : at.toLocaleString(undefined, {
        day: 'numeric',
        month: 'short',
        year: 'numeric',
        hour: 'numeric',
        minute: '2-digit',
        timeZoneName: 'short',
        timeZone,
      });
  const landscape = app.id?.split('.')[2] ?? '';
  return [
    { label: 'Made with', value: 'Expo' },
    { label: 'Version', value: app.version ?? '' },
    { label: 'Build', value: app.build ?? '' },
    { label: 'App', value: landscape, copied: `${landscape} (${app.id})` },
    { label: 'Branch', value: stamp.branch ?? '' },
    { label: 'Commit', value: stamp.commit?.slice(0, 7) || 'local build', copied: stamp.commit },
    { label: 'Built at', value: time },
  ].filter(row => row.value);
}
export function buildText(rows: Row[]) {
  return rows.map(row => `${row.label}: ${row.copied || row.value}`).join('\n');
}
