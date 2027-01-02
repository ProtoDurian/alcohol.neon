const prefixes = [
  '',
  'http://www.',
  'https://www.',
  'http://',
  'https://',
  'tel:',
  'mailto:',
  'ftp://anonymous:anonymous@',
  'ftp://ftp.',
  'ftps://',
  'sftp://',
  'smb://',
  'nfs://',
  'ftp://',
  'dav://',
  'news:',
  'telnet://',
  'imap:',
  'rtsp://',
  'urn:',
  'pop:',
  'sip:',
  'sips:',
  'tftp:',
  'btspp://',
  'btl2cap://',
  'btgoep://',
  'tcpobex://',
  'irdaobex://',
  'file://',
  'urn:epc:id:',
  'urn:epc:tag:',
  'urn:epc:pat:',
  'urn:epc:raw:',
  'urn:epc:',
  'urn:nfc:',
];
export function decodeNdefUriPayload(payload: Uint8Array) {
  if (!payload.length) return null;
  return (prefixes[payload[0]] ?? '') + new TextDecoder().decode(payload.subarray(1)) || null;
}
// React Native's URL implementation lacks pathname on some Android versions.
export function parseLink(url: string) {
  const match = /^([a-z][a-z0-9+.-]*:)?\/\/([^/?#]+)([^?#]*)(?:\?([^#]*))?(?:#.*)?$/i.exec(url);
  if (!match) return null;
  const host = match[2].split('@').pop()?.replace(/:\d+$/, '').toLowerCase();
  if (!host) return null;
  try {
    const path = match[3].slice(1).split('/').map(decodeURIComponent);
    return { scheme: match[1]?.toLowerCase(), host, path, query: new URLSearchParams(match[4]) };
  } catch {
    return null;
  }
}
export function tagIdFromUrl(url: string, base: string) {
  const link = parseLink(url);
  const root = parseLink(base);
  if (!link || !root || link.host.replace(/^www\./, '') !== root.host.replace(/^www\./, '')) return null;
  const path = link.path.filter(Boolean);
  const prefix = root.path.filter(Boolean);
  if (path.length !== prefix.length + 1 || prefix.some((part, i) => part !== path[i])) return null;
  const id = path[prefix.length];
  return /^[A-Za-z0-9-]{8,64}$/.test(id) ? id : null;
}
