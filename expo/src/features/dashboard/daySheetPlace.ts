type Place = { x: number; y: number };
/** The scrolling part's own room, left and above. */
const side = 10;

/**
 * Where the butterfly rests in the sheet: on today's card. Each place is the one inside its parent, so all of them add
 * up: the sheet's room, the week part, its row of cards, and the spot on the card.
 */
export const butterflyRest = (weekTop: number, row: Place, spot: Place): Place => ({
  x: side + row.x + spot.x,
  y: weekTop + row.y + spot.y,
});
