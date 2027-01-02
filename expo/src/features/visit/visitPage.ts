// Places on the visit sheet, from lib/features/visit/visit_sheet.dart. All in points.
/** The calendar page, its tilt, and the stage it stands on with the sloth. */
export const page = { left: 14, top: 22, width: 214, height: 246, tilt: -3 };
export const stage = { height: 292, wisp: 196, out: 14 };
/** The box the number must fit in, and the room around the number for the butterfly. */
export const fit = { width: 182, height: 129, top: 72 };
const bug = { width: 54, height: (54 * 31) / 36 };
/** From 3 digits the butterfly sits on the last digit, not beside it. */
export const room = (long: boolean) => (long ? { side: 24, top: 36 } : { side: 38, top: 12 });
type Size = { width: number; height: number };

/** How much the number shrinks to fit; it never grows. */
export function numberScale({ width, height }: Size, long: boolean) {
  const { side, top } = room(long);
  return Math.min(1, fit.width / (width + 2 * side), fit.height / (height + top));
}

/** From the butterfly's place on the number to the sloth's head, where its flight starts. */
export function flightStart(stageWidth: number, number: Size, long: boolean) {
  const { side, top } = room(long);
  const scale = numberScale(number, long);
  const x = scale * (number.width / 2 + side - bug.width / 2);
  const y = fit.top + fit.height / 2 + scale * (bug.height / 2 - (number.height + top) / 2) - page.height / 2;
  const a = (page.tilt * Math.PI) / 180;
  const rest = {
    x: page.left + page.width / 2 + x * Math.cos(a) - y * Math.sin(a),
    y: page.top + page.height / 2 + x * Math.sin(a) + y * Math.cos(a),
  };
  return {
    x: stageWidth + stage.out - stage.wisp * (1 - 551 / 720) - rest.x,
    y: stage.height - stage.wisp * (1 - 290 / 720) - rest.y,
  };
}
