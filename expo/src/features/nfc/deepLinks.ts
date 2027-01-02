import { parseLink, tagIdFromUrl } from './ndefUri';

type Switch = { known: boolean; value: boolean; subscribe: (listener: () => void) => () => void };
export class NfcDeepLinkService {
  pendingTagId: string | null = null;
  pendingInviteCode: string | null = null;
  pendingScan: string | null = null;
  private questCode: string | null = null;
  private questId: string | null = null;
  private listeners = new Set<() => void>();
  private unsubscribe?: () => void;
  private hosts = new Set<string>();
  onInviteOpened?: () => void;
  constructor(
    private base: string,
    inviteBase?: string,
    private quests?: Switch,
  ) {
    for (const url of [base, inviteBase]) {
      const host = url && parseLink(url)?.host;
      if (host) this.hosts.add(host);
    }
    this.unsubscribe = quests?.subscribe(() => {
      if (this.questsOn === false) this.questCode = this.questId = null;
      this.notify();
    });
  }
  private get questsOn() {
    return this.quests ? (this.quests.known ? this.quests.value : null) : true;
  }
  get hasQuest() {
    return this.questsOn === true && !!(this.questCode || this.questId);
  }
  subscribe(listener: () => void) {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  }
  dispose() {
    this.unsubscribe?.();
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
    else if (this.questsOn !== false && id) this.questId = id;
    else if (this.questsOn !== false && code && /^[A-Za-z0-9]{6,32}$/.test(code)) this.questCode = code;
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
    const quest = this.consumeQuest();
    if (quest.id || quest.code) return { screen: 'today' } as const;
    const tagId = this.consume();
    if (tagId) return { screen: 'tap-complete', tagId } as const;
    const inviteCode = this.consumeInvite();
    if (inviteCode) return { screen: 'friends', inviteCode } as const;
    return null;
  }
  consumeQuest() {
    if (!this.hasQuest) return { code: null, id: null };
    const quest = { code: this.questCode, id: this.questId };
    if (quest.code) this.onInviteOpened?.();
    this.questCode = this.questId = null;
    return quest;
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
