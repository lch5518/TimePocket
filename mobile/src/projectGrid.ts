export type Cell = { x: number; y: number; width: number; height: number };

// A lone tile spans the last row. Once lifted, use the column under the finger.
export function dragOffset(
  cells: Cell[],
  from: number,
  startX: number,
  pageX: number,
  viewportWidth: number,
) {
  return cells[from].width > cells[0].width * 1.5
    ? pageX - viewportWidth / 2
    : pageX - startX;
}

// Measure actual rows: a wrapped name or larger accessibility text can change a row's height.
export function dropSlot(cells: Cell[], from: number, dx: number, dy: number) {
  const origin = cells[from];
  const x = origin.x + origin.width / 2 + dx;
  const y = origin.y + origin.height / 2 + dy;
  let best = from,
    distance = Infinity;
  cells.forEach((cell, i) => {
    const gapX = Math.max(0, cell.x - x, x - cell.x - cell.width);
    const gapY = Math.max(0, cell.y - y, y - cell.y - cell.height);
    const d = gapX ** 2 + gapY ** 2;
    if (d < distance) {
      best = i;
      distance = d;
    }
  });
  return best;
}

// The destination stays vacant while its neighbours slide into the gap left by the lifted tile.
export function previewSlot(index: number, from: number, to: number) {
  if (index === from) return to;
  if (from < index && index <= to) return index - 1;
  if (to <= index && index < from) return index + 1;
  return index;
}
