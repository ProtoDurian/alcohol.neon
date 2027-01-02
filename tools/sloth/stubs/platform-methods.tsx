// The browser's own methods, without its empty `setNativeProps`: Reanimated would
// write every animated style into it instead of into the page.
import UIManager from 'react-native-web/dist/exports/UIManager';

export default function setPlatformMethods(host: Record<string, unknown> | null) {
  if (!host) return;
  host.measure = (done: unknown) => UIManager.measure(host, done);
  host.measureLayout = (to: unknown, done: unknown, fail: unknown) => UIManager.measureLayout(host, to, fail, done);
  host.measureInWindow = (done: unknown) => UIManager.measureInWindow(host, done);
}
