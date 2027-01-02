import type { CausePrincipalRes, CharityPrincipalRes } from '../../api/zinc';
import type { Problem } from '../../core/problem';
import type { CauseRepository, CharityRepository } from '../../data/contracts';
export const charityCountryNames: Record<string, string> = {
  AE: 'United Arab Emirates',
  AR: 'Argentina',
  AT: 'Austria',
  AU: 'Australia',
  BE: 'Belgium',
  BG: 'Bulgaria',
  BR: 'Brazil',
  CA: 'Canada',
  CH: 'Switzerland',
  CL: 'Chile',
  CN: 'China',
  CO: 'Colombia',
  CZ: 'Czechia',
  DE: 'Germany',
  DK: 'Denmark',
  EE: 'Estonia',
  EG: 'Egypt',
  ES: 'Spain',
  FI: 'Finland',
  FR: 'France',
  GB: 'United Kingdom',
  GR: 'Greece',
  HK: 'Hong Kong',
  HR: 'Croatia',
  HU: 'Hungary',
  ID: 'Indonesia',
  IE: 'Ireland',
  IL: 'Israel',
  IN: 'India',
  IS: 'Iceland',
  IT: 'Italy',
  JP: 'Japan',
  KE: 'Kenya',
  KR: 'South Korea',
  LT: 'Lithuania',
  LU: 'Luxembourg',
  LV: 'Latvia',
  MX: 'Mexico',
  MY: 'Malaysia',
  NG: 'Nigeria',
  NL: 'Netherlands',
  NO: 'Norway',
  NZ: 'New Zealand',
  PE: 'Peru',
  PH: 'Philippines',
  PL: 'Poland',
  PT: 'Portugal',
  RO: 'Romania',
  RU: 'Russia',
  SA: 'Saudi Arabia',
  SE: 'Sweden',
  SG: 'Singapore',
  SI: 'Slovenia',
  SK: 'Slovakia',
  TH: 'Thailand',
  TR: 'Türkiye',
  UA: 'Ukraine',
  US: 'United States',
  VN: 'Vietnam',
  ZA: 'South Africa',
};

export function countryName(code: string) {
  return charityCountryNames[code] ?? code;
}
export class CharityCause {
  constructor(
    readonly key: string,
    readonly label: string,
    readonly parent: string | null,
  ) {}
  static from(c: CausePrincipalRes) {
    const parts = (c.name ?? c.key ?? '')
      .split('>')
      .map(s => s.trim())
      .filter(Boolean);
    return new CharityCause(
      c.key ?? '',
      parts.at(-1) ?? c.key ?? '',
      parts.length < 2 ? null : parts.slice(0, -1).join(' › '),
    );
  }
}
type Options = {
  charities: CharityRepository;
  causeRepository?: CauseRepository | null;
  savedId?: string | null;
  debounce?: number;
};
function compare(a: string, b: string) {
  return a < b ? -1 : a > b ? 1 : 0;
}
export class CharitySearch {
  static readonly shown = 50;
  readonly charities: CharityRepository;
  readonly causeRepository?: CauseRepository | null;
  readonly savedId?: string | null;
  readonly debounce: number;
  name = '';
  country = '';
  cause = '';
  results: CharityPrincipalRes[] | null = null;
  more = false;
  busy = false;
  error: Problem | null = null;
  countries: string[] | null = null;
  causes: CharityCause[] | null = null;
  countriesError: Problem | null = null;
  causesError: Problem | null = null;
  private timer?: ReturnType<typeof setTimeout>;
  private generation = 0;
  private disposed = false;
  private listeners = new Set<() => void>();
  constructor(options: Options) {
    this.charities = options.charities;
    this.causeRepository = options.causeRepository;
    this.savedId = options.savedId;
    this.debounce = options.debounce ?? 300;
  }
  subscribe = (listener: () => void) => {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  };
  private notify() {
    if (!this.disposed) for (const listener of this.listeners) listener();
  }
  get countriesFailed() {
    return !!this.countriesError;
  }
  get causesFailed() {
    return !!this.causesError;
  }
  get filtered() {
    return !!(this.name.trim() || this.country || this.cause);
  }
  start() {
    void this.loadCountries();
    if (this.causeRepository) void this.loadCauses();
    void this.search();
  }
  setName(value: string) {
    this.name = value;
    clearTimeout(this.timer);
    this.timer = setTimeout(() => this.search(), this.debounce);
    this.notify();
  }
  setCountry(code: string) {
    this.country = code;
    void this.search();
  }
  setCause(key: string) {
    this.cause = key;
    void this.search();
  }
  clearAll() {
    this.name = '';
    this.country = '';
    this.cause = '';
    void this.search();
  }
  async search() {
    clearTimeout(this.timer);
    const generation = ++this.generation;
    this.busy = true;
    this.error = null;
    this.notify();
    const response = await this.charities.list({
      name: this.name.trim() || null,
      country: this.country || null,
      causeKey: this.cause || null,
      limit: CharitySearch.shown + 1,
      skip: 0,
    });
    if (this.disposed || generation !== this.generation) return;
    this.busy = false;
    if (response.ok) {
      const sorted = [...response.value].sort(
        (a, b) =>
          compare((a.name ?? '').toLowerCase(), (b.name ?? '').toLowerCase()) || compare(a.id ?? '', b.id ?? ''),
      );
      this.more = sorted.length > CharitySearch.shown;
      const page = sorted.slice(0, CharitySearch.shown);
      const saved = page.findIndex(c => c.id === this.savedId);
      if (saved > 0 && !this.filtered) page.unshift(...page.splice(saved, 1));
      this.results = page;
    } else this.error = response.problem;
    this.notify();
  }
  async loadCountries() {
    this.countriesError = null;
    this.countries = null;
    this.notify();
    const response = await this.charities.supportedCountries();
    if (this.disposed) return;
    if (response.ok) this.countries = [...response.value].sort((a, b) => compare(countryName(a), countryName(b)));
    else this.countriesError = response.problem;
    this.notify();
  }
  async loadCauses() {
    const repo = this.causeRepository;
    if (!repo) return;
    this.causesError = null;
    this.causes = null;
    this.notify();
    const all: CausePrincipalRes[] = [];
    for (;;) {
      const response = await repo.list({ limit: 100, skip: all.length });
      if (this.disposed) return;
      if (!response.ok) {
        this.causesError = response.problem;
        this.notify();
        return;
      }
      all.push(...response.value);
      if (response.value.length !== 100) break;
    }
    this.causes = all
      .filter(c => c.key)
      .map(CharityCause.from)
      .sort((a, b) => compare(a.label.toLowerCase(), b.label.toLowerCase()));
    this.notify();
  }
  dispose() {
    this.disposed = true;
    clearTimeout(this.timer);
    this.listeners.clear();
  }
}
