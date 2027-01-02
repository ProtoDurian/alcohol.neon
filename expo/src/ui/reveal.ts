type Span = { top: number; bottom: number };
/**
 * Where a list must scroll so that a part of it shows, as Flutter's Scrollable.ensureVisible.
 * 'end' scrolls down until the part's bottom shows, 'start' up until its top shows; neither goes the other way.
 */
export function revealOffset(offset: number, view: Span, part: Span, edge: 'start' | 'end', max: number) {
  const moved = edge === 'end' ? Math.max(0, part.bottom - view.bottom) : Math.min(0, part.top - view.top);
  return Math.min(Math.max(0, offset + moved), Math.max(offset, max));
}
