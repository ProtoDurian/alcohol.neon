// STUB S4
export class HintStore {
  constructor(readonly userId: string | null) {}
  async due(_key: string, _now: Date) {
    return false;
  }
  async notNow(_key: string, _now: Date) {}
}
