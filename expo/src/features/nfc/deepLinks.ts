import { parseLink, tagIdFromUrl } from './ndefUri';

export class NfcDeepLinkService {
  pendingTagId: string | null = null;
  pendingInviteCode: string | null = null;
  pendingScan: string | null = null;
  pendingToday = false;
  private listeners = new Set<() => void>();
  private hosts = new Set<string>();
  onInviteOpened?: () => void;
  constructor(
    private base: string,
    inviteBase?: string,
  ) {
    for (const url of [base, inviteBase]) {
      const host = url && parseLink(url)?.host;
      if (host) this.hosts.add(host);
    }
  }
  subscribe(listener: () => void) {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  }
  private notify() {
    for (const listener of this.listeners) listener();
  }
  receive(url: string) {
    const link = parseLink(url);
    if (!link) return;
    const { host, scheme, path, query } = link;
    const web = scheme === 'http:' || scheme === 'https:';
    const trusted = scheme === 'https:' && this.hosts.has(host);
    const widget = !web && host === 'quest';
    const scan = !web && host === 'scan' && query.get('v');
    const id = widget && query.get('id');
    const code = widget ? query.get('code') : trusted && path[0] === 'c' ? path[1] : null;
    const tag = tagIdFromUrl(url, this.base);
    if (scan) this.pendingScan = scan;
    else if (id || (code && /^[A-Za-z0-9]{6,32}$/.test(code))) this.pendingToday = true;
    else if (tag) this.pendingTagId = tag;
    else if (trusted && path[0] === 'f') {
      const invite = path[1]
        ?.trim()
        .split(/[/?#\s]/)[0]
        .toLowerCase();
      if (!invite || !/^[a-z0-9]{4,32}$/.test(invite)) return;
      this.pendingInviteCode = invite;
    } else return;
    this.notify();
  }
  consumeScan() {
    const value = this.pendingScan;
    this.pendingScan = null;
    return value;
  }
  consumeDestination() {
    if (this.pendingToday) {
      this.pendingToday = false;
      return { screen: 'today' } as const;
    }
    const tagId = this.consume();
    if (tagId) return { screen: 'tap-complete', tagId } as const;
    const inviteCode = this.consumeInvite();
    if (inviteCode) return { screen: 'friends', inviteCode } as const;
    return null;
  }
  consumeInvite() {
    const code = this.pendingInviteCode;
    if (code) this.onInviteOpened?.();
    this.pendingInviteCode = null;
    return code;
  }
  consume() {
    const id = this.pendingTagId;
    this.pendingTagId = null;
    return id;
  }
}
