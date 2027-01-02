// STUB S4
import type { SessionController } from '../../session/controller';
export class CharitySearch {
  constructor(
    readonly options: {
      charities: SessionController['charities'];
      causeRepository?: SessionController['causes'];
      savedId?: string | null;
      debounce?: number;
    },
  ) {}
  start() {}
  dispose() {}
}
