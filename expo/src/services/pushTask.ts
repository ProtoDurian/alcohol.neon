import * as TaskManager from 'expo-task-manager';
import { dropSettledReminder, pushTask } from './pushService';

// Defined as the app's code loads, so it also runs when a push wakes a closed app.
TaskManager.defineTask<{ data?: Record<string, unknown> }>(pushTask, async ({ data }) => {
  await dropSettledReminder(data?.data ?? {});
});
