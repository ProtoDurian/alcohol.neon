import type { FirebaseConfig } from '../config/appConfig';
import type { DeviceRepository } from '../data/contracts';
import { NotificationService } from './notificationService';

export const pushTask = 'neon-push';

export interface PushPlatform {
  /** False where push can't run. */
  start(
    config: NonNullable<FirebaseConfig>,
    events: { arrived: (data: Record<string, unknown>) => void; opened: () => void },
  ): Promise<boolean>;
  token(): Promise<string | null>;
  onToken(listener: (token: string) => void): () => void;
  deleteToken(): Promise<void>;
}

const expo = () => require('expo-notifications') as typeof import('expo-notifications');

const phone: PushPlatform = {
  async start(config, { arrived, opened }) {
    const { Platform } = require('react-native') as typeof import('react-native');
    // iPhone hands out an Apple token, not the Firebase one zinc stores.
    if (Platform.OS !== 'android') return false;
    const { requireNativeModule } = require('expo') as typeof import('expo');
    requireNativeModule<{ startFirebase(options: Record<string, string>): void }>('NeonDevice').startFirebase({
      apiKey: config.android.apiKey,
      appId: config.android.appId,
      senderId: config.senderId,
      projectId: config.projectId,
      storageBucket: config.storageBucket,
    });
    const n = expo();
    n.addNotificationReceivedListener(({ request }) => {
      const remote = request.trigger && 'remoteMessage' in request.trigger ? request.trigger.remoteMessage?.data : null;
      const data = remote ?? request.content.data ?? {};
      if (!data.local) arrived(data);
    });
    const tapped = (response: import('expo-notifications').NotificationResponse | null) => {
      if (response && !response.notification.request.content.data?.local) opened();
    };
    n.addNotificationResponseReceivedListener(tapped);
    tapped(n.getLastNotificationResponse());
    await n.registerTaskAsync(pushTask);
    return true;
  },
  async token() {
    return (await expo().getDevicePushTokenAsync()).data;
  },
  onToken(listener) {
    const subscription = expo().addPushTokenListener(t => listener(t.data));
    return () => subscription.remove();
  },
  async deleteToken() {
    await expo().unregisterForNotificationsAsync();
  },
};

// Strava completed a habit: its reminder for that day has nothing left to ask.
export async function dropSettledReminder(
  data: Record<string, unknown>,
  notifications: Pick<NotificationService, 'cancelDay'> = NotificationService.instance,
) {
  const { kind, habitId, localDate } = data;
  if (kind !== 'strava_done' || typeof habitId !== 'string' || typeof localDate !== 'string') return;
  try {
    await notifications.cancelDay(habitId, localDate);
  } catch (error) {
    console.info('Reminder not dropped:', error);
  }
}

function listeners() {
  const all = new Set<() => void>();
  return {
    subscribe: (listener: () => void) => {
      all.add(listener);
      return () => {
        all.delete(listener);
      };
    },
    emit: () => {
      for (const listener of all) listener();
    },
  };
}

export class PushService {
  static readonly instance = new PushService();
  private ready = false;
  private openToday = false;
  private registeredFor: string | null = null;
  private stopRefresh: (() => void) | null = null;
  private starting: Promise<void> | null = null;
  private opens = listeners();
  /** Counts pushes that came while the app was open: zinc changed something. */
  readonly arrivals = listeners();
  readonly subscribe = this.opens.subscribe;

  constructor(private readonly platform: PushPlatform = phone) {}

  takeOpenToday() {
    const open = this.openToday;
    this.openToday = false;
    return open;
  }

  init(config: FirebaseConfig | null) {
    this.starting ??= this.start(config);
    return this.starting;
  }

  private async start(config: FirebaseConfig | null) {
    // A build without the key has no push.
    if (!config?.android.apiKey) return;
    try {
      this.ready = await this.platform.start(config, {
        arrived: data => {
          this.arrivals.emit();
          void dropSettledReminder(data);
        },
        opened: () => {
          this.openToday = true;
          this.opens.emit();
        },
      });
    } catch (error) {
      console.info('Push is off:', error);
    }
  }

  async register(userId: string, devices: DeviceRepository) {
    await this.starting;
    if (!this.ready) return;
    const send = async (token: string) => {
      const res = await devices.register(userId, token, 'android');
      if (res.ok) this.registeredFor = userId;
    };
    try {
      const token = await this.platform.token();
      if (token) await send(token);
      this.stopRefresh?.();
      this.stopRefresh = this.platform.onToken(t => void send(t));
    } catch (error) {
      console.info('No push token yet:', error);
    }
  }

  /** On sign-out, so no push for the old account reaches this phone. */
  async forget() {
    this.stopRefresh?.();
    this.stopRefresh = null;
    this.openToday = false;
    if (!this.ready || this.registeredFor === null) return;
    this.registeredFor = null;
    try {
      await this.platform.deleteToken();
    } catch {
      // zinc drops a dead token on its next send.
    }
  }
}
