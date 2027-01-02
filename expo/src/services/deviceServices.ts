import { AppConfig } from '../config/appConfig';
import type { SessionController } from '../session/controller';
import { LiveActivityService } from './liveActivityService';
import { NotificationService } from './notificationService';
import { PushService } from './pushService';
import { WidgetService } from './widgetService';

async function signedOut() {
  await WidgetService.instance.clear();
  await LiveActivityService.instance.end();
  await PushService.instance.forget();
  await NotificationService.instance.cancelAll();
}

/** Starts push, registers this phone once per sign-in and clears the phone on sign-out. */
export function startDeviceServices(session: SessionController) {
  const stopCleanup = session.registerDeviceCleanup(signedOut);
  let registered: number | null = null;
  const register = () => {
    const { userId, generation } = session;
    if (!session.todayShown || session.phase !== 'ready' || !userId || registered === generation) return;
    void PushService.instance.init(AppConfig.current.firebase);
    registered = generation;
    void session.syncDevice(generation, () => PushService.instance.register(userId, session.devices));
  };
  const stop = session.subscribe(register);
  register();
  return () => {
    stop();
    stopCleanup();
  };
}
