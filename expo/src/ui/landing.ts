// The daily landing of the visit butterfly: landingAt in lib/features/visit/visit_card.dart.
type Point = { x: number; y: number };
type Box = Point & { width: number; height: number };

export const landingTime = 2500;
/** The share of the flight at which it touches the count: the number steps here. */
export const touchdown = 0.96;

function smooth(t: number, start: number, end: number) {
  'worklet';
  const u = Math.min(1, Math.max(0, (t - start) / (end - start)));
  return u * u * (3 - 2 * u);
}

/**
 * Its middle, size, wing beat and tilt (radians) at `t`, 0 to 1: from `from` out to an ellipse just round `box`, over
 * the top first, about 1½ loops, then in to `to`.
 */
export function landingAt(t: number, from: Point, to: Point, box: Box) {
  'worklet';
  if (t >= touchdown) return { ...to, scale: 1, flap: 1, tilt: 0 };
  const turn = 2 * Math.PI;
  const cx = box.x + box.width / 2,
    cy = box.y + box.height / 2,
    rx = box.width / 2 + 12,
    ry = box.height / 2 + 22;
  const sx = (from.x - cx) / rx,
    sy = (from.y - cy) / ry,
    ex = (to.x - cx) / rx,
    ey = (to.y - cy) / ry;
  const start = Math.atan2(sy, sx);
  const sweep = turn + ((start - Math.atan2(ey, ex) + turn) % turn);
  const a = start - sweep * (0.5 - Math.cos(Math.PI * t) / 2);
  const r0 = Math.hypot(sx, sy);
  const r = r0 + (1 - r0) * smooth(t, 0, 0.22) + (Math.hypot(ex, ey) - 1) * smooth(t, 0.72, touchdown);
  return {
    x: cx + rx * r * Math.cos(a),
    y: cy + ry * r * Math.sin(a),
    scale: 0.64 + 0.36 * smooth(t, 0, 0.3) + 0.15 * Math.sin(Math.PI * t),
    flap: 1 - 0.42 * Math.abs(Math.sin(8 * Math.PI * t)),
    tilt: 0.14 * Math.sin(a),
  };
}

/** Round the branch of Today: `width` is the page's, from the branch area's own corner. */
export function branchLanding(width: number) {
  const r = width - 390,
    a = (1.5 * Math.PI) / 180;
  // The mark's middle, from the middle of its sign, which is a little crooked.
  const mx = -9 + 17 - 62,
    my = -19 + (34 * 31) / 72 - 2 - 29;
  return {
    box: { x: 16, y: -6, width: width - 32, height: 182 },
    from: { x: -27 + r / 2 + 284 * 0.447, y: -6 + ((284 * 484) / 776) * 0.517 },
    to: {
      x: 252 + r + 62 + mx * Math.cos(a) - my * Math.sin(a),
      y: 60 + 29 + mx * Math.sin(a) + my * Math.cos(a),
    },
  };
}

/** Pages that leave the one below in sight. */
export const sheetPages = [
  'day',
  'visit',
  'tag-check-in',
  'stake',
  'activity-chooser',
  'friend-watchers',
  'invite',
  'invite-code',
  'upgrade',
];
/** A page is in sight when it is on top, or when what is on top is a sheet. */
export const inSight = (focused: boolean, over: string) => focused || sheetPages.includes(over.slice(1));
