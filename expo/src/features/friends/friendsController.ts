import type { FriendCandidateRes, FriendInviteRes } from '../../api/zinc';
import type { Problem, Result } from '../../core/problem';
import type { Friend, FriendDecision, FriendRepository, FriendRequests } from '../../data/contracts';
import { isRequestResolved } from '../../data/friend';

export type FriendsPhase = 'loading' | 'ready' | 'error';

export class FriendsController {
  private _phase: FriendsPhase = 'loading';
  private _error: Problem | null = null;
  private _actionError: Problem | null = null;
  private _actionDoing: string | null = null;
  private _retry: (() => Promise<void>) | null = null;
  private _friends: Friend[] = [];
  private _requests: FriendRequests = { incoming: [], outgoing: [] };
  private busy = new Set<string>();
  private listeners = new Set<() => void>();
  private _query = '';
  private _searching = false;
  private _searchError: Problem | null = null;
  private _results: FriendCandidateRes[] = [];
  private debounce: ReturnType<typeof setTimeout> | undefined;
  private searchSeq = 0;
  private _invite: FriendInviteRes | null = null;
  private _inviting = false;

  constructor(
    private repo: FriendRepository,
    private userId: string,
  ) {}

  get phase() {
    return this._phase;
  }
  get error() {
    return this._error;
  }
  get actionError() {
    return this._actionError;
  }
  get actionDoing() {
    return this._actionDoing;
  }
  get retry() {
    return this._retry;
  }
  get friends() {
    return this._friends;
  }
  get requests() {
    return this._requests;
  }
  isBusy(userId: string) {
    return this.busy.has(userId);
  }
  get query() {
    return this._query;
  }
  get searching() {
    return this._searching;
  }
  get searchError() {
    return this._searchError;
  }
  get results() {
    return this._results;
  }
  get invite() {
    return this._invite;
  }
  get inviting() {
    return this._inviting;
  }

  subscribe(listener: () => void) {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  }

  dispose() {
    clearTimeout(this.debounce);
    this.listeners.clear();
  }

  private notify() {
    for (const listener of this.listeners) listener();
  }

  clearActionError() {
    this._actionError = null;
    this.notify();
  }

  private fail(problem: Problem, doing: string, retry: () => Promise<unknown>) {
    this._actionError = problem;
    this._actionDoing = doing;
    this._retry = async () => {
      this.clearActionError();
      await retry();
    };
  }

  /** `quiet`: a check after a failed action, which shows that action's error instead of its own. */
  async load({ quiet = false } = {}) {
    this._error = null;
    if (this._phase === 'error') this._phase = 'loading';
    this.notify();
    const [friends, requests] = await Promise.all([this.repo.friends(this.userId), this.repo.requests(this.userId)]);
    if (friends.ok && requests.ok) {
      this._friends = friends.value;
      this._requests = requests.value;
      this._phase = 'ready';
    } else {
      const problem = !friends.ok ? friends.problem : !requests.ok ? requests.problem : null;
      if (problem && this._phase === 'loading') {
        this._phase = 'error';
        this._error = problem;
      } else if (problem && !quiet) this.fail(problem, 'refresh Friends', () => this.load());
    }
    this.notify();
  }

  search(q: string) {
    this._query = q.trim();
    clearTimeout(this.debounce);
    if (this._query.length < 2) {
      this.searchSeq++;
      this._results = [];
      this._searching = false;
      this._searchError = null;
      this.notify();
      return;
    }
    this._searching = true;
    this.notify();
    this.debounce = setTimeout(() => void this.runSearch(), 300);
  }

  private async runSearch() {
    const seq = ++this.searchSeq;
    const res = await this.repo.search(this.userId, this._query);
    if (seq !== this.searchSeq) return;
    this._searching = false;
    if (res.ok) {
      this._results = res.value;
      this._searchError = null;
    } else this._searchError = res.problem;
    this.notify();
  }

  async retrySearch() {
    if (this._query.length < 2) return;
    this._searching = true;
    this._searchError = null;
    this.notify();
    await this.runSearch();
  }

  /** A failed action may still have worked: reload first, and keep the error only when `worked` says it didn't. */
  private async act(
    userId: string,
    call: () => Promise<Result<unknown>>,
    { doing, worked, again }: { doing: string; worked: () => boolean; again: () => Promise<boolean> },
  ) {
    this.busy.add(userId);
    this._actionError = null;
    this.notify();
    const res = await call();
    if (!res.ok && !isRequestResolved(res.problem)) {
      await this.load({ quiet: true });
      this.busy.delete(userId);
      if (!worked()) {
        this.fail(res.problem, doing, again);
        this.notify();
        return false;
      }
      this.notify();
    } else {
      this.busy.delete(userId);
      await this.load();
    }
    if (this._query.length >= 2) await this.runSearch();
    return true;
  }

  private isFriend(userId: string) {
    return this._friends.some(f => f.userId === userId);
  }

  sendRequest(userId: string): Promise<boolean> {
    return this.act(userId, () => this.repo.sendRequest(this.userId, userId), {
      doing: 'send the request',
      worked: () => this.isFriend(userId) || this._requests.outgoing.some(r => r.userId === userId),
      again: () => this.sendRequest(userId),
    });
  }

  accept(userId: string) {
    return this.resolve(userId, 'accept');
  }
  decline(userId: string) {
    return this.resolve(userId, 'decline');
  }
  cancel(userId: string) {
    return this.resolve(userId, 'cancel');
  }

  /** Search results carry no request ID, so it comes from the loaded requests, reloading once. */
  private async resolve(userId: string, decision: FriendDecision): Promise<boolean> {
    const find = () =>
      (decision === 'cancel' ? this._requests.outgoing : this._requests.incoming).find(r => r.userId === userId);
    let request = find();
    if (!request) {
      await this.load();
      request = find();
      if (!request) return false;
    }
    const { requestId, username } = request;
    return this.act(userId, () => this.repo.resolve(this.userId, requestId, decision), {
      doing: decision === 'cancel' ? 'cancel the request' : `${decision} ${username}`,
      worked: () => !find(),
      again: () => this.resolve(userId, decision),
    });
  }

  remove(userId: string): Promise<boolean> {
    const friend = this._friends.find(f => f.userId === userId);
    return this.act(userId, () => this.repo.remove(this.userId, userId), {
      doing: `remove ${friend?.username ?? 'your friend'}`,
      worked: () => !this.isFriend(userId),
      again: () => this.remove(userId),
    });
  }

  async createInvite() {
    this._inviting = true;
    this.notify();
    const res = await this.repo.createInvite(this.userId);
    this._inviting = false;
    if (res.ok) this._invite = res.value;
    this.notify();
    return res;
  }

  /** Reloads on a failure too, as the code may have worked. */
  async acceptInvite(code: string) {
    const res = await this.repo.acceptInvite(this.userId, code);
    await this.load({ quiet: !res.ok });
    return res;
  }
}

export function inviteResultMessage(res: Result<string>) {
  if (res.ok) {
    return res.value === 'friend' ? 'You’re now friends.' : 'Friend request sent. You’ll be friends once they accept.';
  }
  return res.problem.status === 400 && !res.problem.errors
    ? 'That’s your own invite. Send it to a friend instead.'
    : null;
}

const days = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

export function friendSince(since: Date) {
  return `Friends since ${days[since.getDay()]}, ${months[since.getMonth()]} ${since.getDate()}`;
}
