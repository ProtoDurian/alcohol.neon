import type { ApiClient } from '../api/client';
import { object } from '../api/decode';
import { files, type Storage } from './storage';

export class FeatureSwitch {
  private listeners = new Set<() => void>();
  private current = false;
  private answered = false;
  constructor(
    readonly name: 'stakes' | 'quests',
    private storage: Storage = files,
  ) {}
  get known() {
    return this.answered;
  }
  get value() {
    return this.current;
  }
  subscribe = (listener: () => void) => {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  };
  answer(on: boolean) {
    if (this.answered && this.current === on) return;
    this.current = on;
    this.answered = true;
    for (const listener of this.listeners) listener();
  }
  async load() {
    try {
      const raw = await this.storage.read(`${this.name}_feature`);
      if (raw && !this.answered) this.answer(object(JSON.parse(raw))[this.name] === true);
    } catch {
      /* Off until zinc answers. */
    }
  }
  async refresh(api: ApiClient) {
    const result = await api.get('/api/v1.0/Feature', j => object(j)[this.name] === true, { requiresAuth: false });
    if (!result.ok && result.problem.status !== 404) {
      this.answer(this.current);
      return null;
    }
    const on = result.ok && result.value;
    this.answer(on);
    try {
      await this.storage.write(`${this.name}_feature`, JSON.stringify({ [this.name]: on }));
    } catch {
      /* Next launch asks again. */
    }
    return on;
  }
}
export const StakesFeature = new FeatureSwitch('stakes');
export const QuestsFeature = new FeatureSwitch('quests');
// fallow-ignore-next-line unused-export
export const NoStakeWords = {
  accountability: 'Accountability',
  tagline: 'Share it.',
  vacationPause: 'Nothing is missed.',
  vacationEmpty: 'Pause every habit for a date range. Nothing is missed while you’re away.',
  skips:
    'You choose these. Swipe a habit right, or tap its name, when you know you won’t do it today. It won’t break your streak. Limited to a monthly allowance.',
  vacationInfo:
    'Pause all habits for a date range, for longer breaks. No misses while a vacation is active. Tap Vacation to plan one.',
  freezes:
    'Automatic. If you miss a scheduled day, a freeze is spent for you. Your streak stays safe. You earn them over time, and the cap grows as your streak grows.',
};
