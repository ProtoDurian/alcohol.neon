// STUB S5
export class PushService {
  static readonly instance = new PushService();
  readonly arrivals = { subscribe: this.subscribe };

  subscribe(_listener: () => void) {
    return () => {};
  }

  takeOpenToday() {
    return false;
  }
}
