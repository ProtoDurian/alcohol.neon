export class Changes {
  private revision = 0;
  private listeners = new Set<() => void>();
  subscribe = (listener: () => void) => {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  };
  snapshot = () => this.revision;
  protected notify() {
    this.revision++;
    for (const listener of this.listeners) listener();
  }
}
