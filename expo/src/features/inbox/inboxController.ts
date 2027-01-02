import type { Problem } from '../../core/problem';
import type { FriendRepository, InboxItem, InboxRepository } from '../../data/contracts';
import { isRequestResolved } from '../../data/friend';

export type InboxPhase = 'loading' | 'ready' | 'error';
export type RequestAnswer = 'accepted' | 'declined';

export class InboxController {
  static readonly pageSize = 20;
  phase: InboxPhase = 'loading';
  error: Problem | null = null;
  actionError: Problem | null = null;
  actionDoing: string | null = null;
  retry: (() => Promise<void>) | null = null;
  items: InboxItem[] = [];
  hasMore = false;
  loadingMore = false;
  private busy = new Set<string>();
  private answers = new Map<string, RequestAnswer>();
  private listeners = new Set<() => void>();
  private revision = 0;

  constructor(
    private inbox: InboxRepository,
    private friends: FriendRepository,
    private userId: string,
  ) {}

  subscribe = (listener: () => void) => {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  };
  snapshot = () => this.revision;
  private notify() {
    this.revision++;
    for (const listener of this.listeners) listener();
  }

  get hasUnread() {
    return this.items.some(n => !n.read);
  }
  isBusy(id: string) {
    return this.busy.has(id);
  }
  answerFor(id: string) {
    return this.answers.get(id) ?? null;
  }
  clearActionError() {
    this.actionError = null;
    this.notify();
  }
  private fail(problem: Problem, doing: string, retry: () => Promise<void>) {
    this.actionError = problem;
    this.actionDoing = doing;
    this.retry = async () => {
      this.clearActionError();
      await retry();
    };
  }

  load = async (): Promise<void> => {
    this.error = null;
    this.notify();
    const res = await this.inbox.list(this.userId, { limit: InboxController.pageSize, skip: 0 });
    if (res.ok) {
      this.items = res.value;
      this.hasMore = res.value.length === InboxController.pageSize;
      this.phase = 'ready';
    } else if (this.phase === 'ready') {
      this.fail(res.problem, 'refresh the inbox', this.load);
    } else {
      this.phase = 'error';
      this.error = res.problem;
    }
    this.notify();
  };

  loadMore = async (): Promise<void> => {
    if (this.loadingMore || !this.hasMore) return;
    this.loadingMore = true;
    this.notify();
    const res = await this.inbox.list(this.userId, { limit: InboxController.pageSize, skip: this.items.length });
    this.loadingMore = false;
    if (res.ok) {
      const seen = new Set(this.items.map(n => n.id));
      this.items = [...this.items, ...res.value.filter(n => !seen.has(n.id))];
      this.hasMore = res.value.length === InboxController.pageSize;
    } else {
      this.fail(res.problem, 'load more', this.loadMore);
    }
    this.notify();
  };

  private setRead(id: string) {
    const now = new Date();
    this.items = this.items.map(n => (n.id === id && !n.read ? { ...n, readAtUtc: now, read: true } : n));
  }

  async markRead(n: InboxItem) {
    if (n.read) return;
    this.setRead(n.id);
    this.notify();
    await this.sendRead(n.id);
  }

  markAllRead = async (): Promise<void> => {
    const res = await this.inbox.markAllRead(this.userId);
    if (res.ok) for (const n of this.items) this.setRead(n.id);
    else this.fail(res.problem, 'mark all read', this.markAllRead);
    this.notify();
  };

  private async sendRead(id: string) {
    const res = await this.inbox.markRead(this.userId, id);
    if (res.ok) return;
    this.fail(res.problem, 'mark it read', () => this.sendRead(id));
    this.notify();
  }

  async answer(n: InboxItem, requestId: string, { accept }: { accept: boolean }): Promise<void> {
    this.busy.add(n.id);
    this.actionError = null;
    this.notify();
    const res = await this.friends.resolve(this.userId, requestId, accept ? 'accept' : 'decline');
    if (!res.ok && (res.problem.noAnswer || res.problem.status >= 500)) {
      // It may have worked: a request that is no longer open was answered, with no error.
      const open = await this.friends.requests(this.userId);
      if (open.ok && !open.value.incoming.some(r => r.requestId === requestId)) {
        this.busy.delete(n.id);
        await this.load();
        return;
      }
    }
    this.busy.delete(n.id);
    if (res.ok) {
      this.answers.set(n.id, accept ? 'accepted' : 'declined');
      await this.markRead(n);
    } else if (isRequestResolved(res.problem)) {
      await this.load();
      return;
    } else {
      this.fail(res.problem, accept ? 'accept the request' : 'decline the request', () =>
        this.answer(n, requestId, { accept }),
      );
    }
    this.notify();
  }
}
