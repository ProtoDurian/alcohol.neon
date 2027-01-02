import { expect, test } from 'bun:test';
import { DashboardController } from '../src/features/dashboard/dashboardController';
import { Summary } from '../src/features/dashboard/summary';
import { measureOverview } from '../src/measureFixture';

test('Measure uses a local Today plan and only ticks the first open habit', async () => {
  const controller = new DashboardController(null, measureOverview(false));
  const summary = new Summary(null);
  const plan = controller.plan;
  expect(controller.phase).toBe('ready');
  expect(plan.scheduled).toBe(12);
  expect(plan.done).toHaveLength(3);
  expect(plan.next?.habit.name).toBe('Stretch');
  controller.setFixture(measureOverview(true));
  const ticked = controller.plan;
  expect(ticked.done.map(row => row.habit.id)).toEqual([...plan.done.map(row => row.habit.id), plan.next?.habit.id]);
  expect(ticked.todo).toHaveLength(plan.todo.length - 1);

  controller.setFixture(measureOverview(false));
  controller.startDeviceSync();
  await controller.load();
  await controller.act(plan.todo[0].habit, 'tick');
  await summary.load();
  await summary.circle();
  expect(controller.phase).toBe('ready');
  expect(controller.plan.done).toEqual(plan.done);
  expect(summary.loading).toBeFalse();
});
