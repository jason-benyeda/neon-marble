// Seeded arena layouts. This is a line-for-line port of NeonMarble/Level.swift: the same
// seed must give the same layout in the browser and on the iPhone. Any change to the order
// or range of random draws has to be made in both files, and changes every existing seed.
const NeonLevel = (() => {
  "use strict";

  const SIZE = { width: 1024, height: 768 };
  const MARBLE_RADIUS = 17;
  const HAZARD_HIT_SCALE = 0.72; // The part of a hazard's radius that actually hurts.
  const MAX_SEED_LENGTH = 8;

  const COLUMNS = 6;
  const ROWS = 4;
  const CELLS = COLUMNS * ROWS;
  const INTERIOR = { x: 45, y: 45, width: 934, height: 678 };
  const CELL_WIDTH = INTERIOR.width / COLUMNS;
  const CELL_HEIGHT = INTERIOR.height / ROWS;
  const WALL_THICKNESS = 24;

  // SplitMix64 seeded with an FNV-1a hash of the text.
  class SeededRandom {
    constructor(text) {
      this.state = 0xcbf29ce484222325n;
      for (const byte of new TextEncoder().encode(text)) {
        this.state = BigInt.asUintN(64, (this.state ^ BigInt(byte)) * 0x100000001b3n);
      }
    }

    next() {
      this.state = BigInt.asUintN(64, this.state + 0x9e3779b97f4a7c15n);
      let value = this.state;
      value = BigInt.asUintN(64, (value ^ (value >> 30n)) * 0xbf58476d1ce4e5b9n);
      value = BigInt.asUintN(64, (value ^ (value >> 27n)) * 0x94d049bb133111ebn);
      return value ^ (value >> 31n);
    }

    int(low, high) {
      return low + Number(this.next() % BigInt(high - low + 1));
    }

    shuffle(items) {
      for (let index = items.length - 1; index >= 1; index -= 1) {
        const other = this.int(0, index);
        [items[index], items[other]] = [items[other], items[index]];
      }
    }
  }

  const columnOf = cell => cell % COLUMNS;
  const rowOf = cell => Math.floor(cell / COLUMNS);
  const distance = (a, b) => Math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y));
  const distanceToRect = (point, rect) => distance(point, {
    x: Math.min(Math.max(point.x, rect.x), rect.x + rect.width),
    y: Math.min(Math.max(point.y, rect.y), rect.y + rect.height)
  });

  function neighbors(cell) {
    const result = [];
    if (columnOf(cell) > 0) result.push(cell - 1);
    if (columnOf(cell) < COLUMNS - 1) result.push(cell + 1);
    if (rowOf(cell) > 0) result.push(cell - COLUMNS);
    if (rowOf(cell) < ROWS - 1) result.push(cell + COLUMNS);
    return result;
  }

  function attempt(seed, random, withHazards) {
    const cellList = Array.from({ length: CELLS }, (_, cell) => cell);

    // Carve a maze that reaches every cell, then knock out walls to open it up.
    const closedRight = cellList.map(cell => columnOf(cell) < COLUMNS - 1);
    const closedUp = cellList.map(cell => rowOf(cell) < ROWS - 1);
    const visited = cellList.map(() => false);
    const stack = [random.int(0, CELLS - 1)];
    visited[stack[0]] = true;
    while (stack.length) {
      const cell = stack[stack.length - 1];
      const options = neighbors(cell).filter(next => !visited[next]);
      if (!options.length) {
        stack.pop();
        continue;
      }
      const next = options[random.int(0, options.length - 1)];
      (Math.abs(next - cell) === 1 ? closedRight : closedUp)[Math.min(cell, next)] = false;
      visited[next] = true;
      stack.push(next);
    }

    const remaining = [
      ...cellList.filter(cell => closedRight[cell]).map(cell => ({ cell, edges: closedRight })),
      ...cellList.filter(cell => closedUp[cell]).map(cell => ({ cell, edges: closedUp }))
    ];
    random.shuffle(remaining);
    remaining.slice(random.int(8, 11)).forEach(wall => { wall.edges[wall.cell] = false; });

    // Spawn in a corner, with the exit in the cell that is the longest walk away.
    const spawnCell = [0, COLUMNS - 1, CELLS - COLUMNS, CELLS - 1][random.int(0, 3)];
    const distances = cellList.map(() => -1);
    distances[spawnCell] = 0;
    const queue = [spawnCell];
    for (let head = 0; head < queue.length; head += 1) {
      const cell = queue[head];
      for (const next of neighbors(cell)) {
        const edges = Math.abs(next - cell) === 1 ? closedRight : closedUp;
        if (distances[next] < 0 && !edges[Math.min(cell, next)]) {
          distances[next] = distances[cell] + 1;
          queue.push(next);
        }
      }
    }
    const exitCell = cellList.reduce((best, cell) => (distances[cell] > distances[best] ? cell : best), spawnCell);

    // Spread the uplinks out, so they never share a neighborhood.
    const cells = cellList.filter(cell => cell !== spawnCell && cell !== exitCell);
    random.shuffle(cells);
    const uplinkCells = [];
    for (const cell of cells) {
      if (uplinkCells.length === 3) break;
      const isClear = [spawnCell, exitCell, ...uplinkCells].every(other =>
        Math.abs(columnOf(other) - columnOf(cell)) + Math.abs(rowOf(other) - rowOf(cell)) >= 2);
      if (isClear) uplinkCells.push(cell);
    }
    if (uplinkCells.length !== 3) return null;
    uplinkCells.sort((a, b) => distances[a] - distances[b] || a - b);

    const center = cell => ({
      x: INTERIOR.x + (columnOf(cell) + 0.5) * CELL_WIDTH,
      y: INTERIOR.y + (rowOf(cell) + 0.5) * CELL_HEIGHT
    });
    const jittered = (cell, rangeX, rangeY) => {
      const point = center(cell);
      const dx = random.int(-rangeX, rangeX);
      const dy = random.int(-rangeY, rangeY);
      return { x: point.x + dx, y: point.y + dy };
    };

    const spawn = center(spawnCell);
    const exit = center(exitCell);
    const uplinks = uplinkCells.map(cell => jittered(cell, 20, 20));
    const walls = mergedWalls(closedRight, closedUp);

    const hazards = [];
    if (withHazards) {
      const target = random.int(4, 6);
      const keepClear = [spawn, exit, ...uplinks];
      for (const cell of cells) {
        if (hazards.length >= target || uplinkCells.includes(cell)) continue;
        const position = jittered(cell, 30, 34);
        const radius = random.int(24, 35);
        if (keepClear.every(point => distance(point, position) >= 110) &&
            walls.every(wall => distanceToRect(position, wall) >= radius + 8)) {
          hazards.push({ x: position.x, y: position.y, radius });
        }
      }
      if (hazards.length < 3) return null;
    }
    return { seed, spawn, exit, uplinks, walls, hazards };
  }

  // Joins neighboring wall segments into single long walls.
  function mergedWalls(closedRight, closedUp) {
    const half = WALL_THICKNESS / 2;
    const walls = [];

    // Ends reach half a thickness further so corners meet, but stop at the frame.
    function runs(count, isClosed, origin, step, add) {
      let start = null;
      for (let index = 0; index <= count; index += 1) {
        if (index < count && isClosed(index)) {
          if (start === null) start = index;
        } else if (start !== null) {
          const low = origin + start * step - (start === 0 ? 0 : half);
          const high = origin + index * step + (index === count ? 0 : half);
          add(low, high - low);
          start = null;
        }
      }
    }

    for (let column = 0; column < COLUMNS - 1; column += 1) {
      const x = INTERIOR.x + (column + 1) * CELL_WIDTH;
      runs(ROWS, row => closedRight[row * COLUMNS + column], INTERIOR.y, CELL_HEIGHT, (y, height) => {
        walls.push({ x: x - half, y, width: WALL_THICKNESS, height });
      });
    }
    for (let row = 0; row < ROWS - 1; row += 1) {
      const y = INTERIOR.y + (row + 1) * CELL_HEIGHT;
      runs(COLUMNS, column => closedUp[row * COLUMNS + column], INTERIOR.x, CELL_WIDTH, (x, width) => {
        walls.push({ x, y: y - half, width, height: WALL_THICKNESS });
      });
    }
    return walls;
  }

  // Floods outward from the spawn and checks that the marble can reach everything
  // with room to spare around walls and hazards.
  function isSolvable(level) {
    const step = 10;
    const columns = Math.floor(INTERIOR.width / step);
    const rows = Math.floor(INTERIOR.height / step);
    const clearance = MARBLE_RADIUS + 7;

    const isOpen = (column, row) => {
      const point = { x: INTERIOR.x + column * step, y: INTERIOR.y + row * step };
      return point.x >= INTERIOR.x + clearance && point.x < INTERIOR.x + INTERIOR.width - clearance &&
        point.y >= INTERIOR.y + clearance && point.y < INTERIOR.y + INTERIOR.height - clearance &&
        level.walls.every(wall => distanceToRect(point, wall) >= clearance) &&
        level.hazards.every(hazard => distance(point, hazard) >= hazard.radius * HAZARD_HIT_SCALE + clearance);
    };
    const indexOf = point =>
      Math.round((point.y - INTERIOR.y) / step) * columns + Math.round((point.x - INTERIOR.x) / step);

    const reached = new Uint8Array(columns * rows);
    const stack = [indexOf(level.spawn)];
    reached[stack[0]] = 1;
    while (stack.length) {
      const cell = stack.pop();
      const column = cell % columns;
      const row = Math.floor(cell / columns);
      for (const [nextColumn, nextRow] of [[column - 1, row], [column + 1, row], [column, row - 1], [column, row + 1]]) {
        if (nextColumn < 0 || nextColumn >= columns || nextRow < 0 || nextRow >= rows) continue;
        const next = nextRow * columns + nextColumn;
        if (!reached[next] && isOpen(nextColumn, nextRow)) {
          reached[next] = 1;
          stack.push(next);
        }
      }
    }
    return [...level.uplinks, level.exit].every(point => reached[indexOf(point)]);
  }

  // Generation works in the iPhone app's coordinates, where y points up. Canvas y points down.
  function flipped(level) {
    const flip = point => ({ ...point, y: SIZE.height - point.y });
    return {
      seed: level.seed,
      spawn: flip(level.spawn),
      exit: flip(level.exit),
      uplinks: level.uplinks.map(flip),
      hazards: level.hazards.map(flip),
      walls: level.walls.map(wall => ({ ...wall, y: SIZE.height - wall.y - wall.height }))
    };
  }

  function generate(seed) {
    const random = new SeededRandom(seed);
    for (let tries = 0; tries < 200; tries += 1) {
      const level = attempt(seed, random, true);
      if (level && isSolvable(level)) return flipped(level);
    }
    // The walls never seal off a cell, so a layout without hazards is always solvable.
    for (;;) {
      const level = attempt(seed, random, false);
      if (level) return flipped(level);
    }
  }

  // Six characters, leaving out ones that are easy to misread (0/O, 1/I/L).
  function randomSeed() {
    const letters = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";
    return Array.from({ length: 6 }, () => letters[Math.floor(Math.random() * letters.length)]).join("");
  }

  // Accepts any letters and digits, so words work as seeds too. Returns null if none remain.
  function normalizedSeed(text) {
    return text.toUpperCase().replace(/[^A-Z0-9]/g, "").slice(0, MAX_SEED_LENGTH) || null;
  }

  return { SIZE, MARBLE_RADIUS, HAZARD_HIT_SCALE, MAX_SEED_LENGTH, generate, randomSeed, normalizedSeed };
})();

if (typeof module !== "undefined") module.exports = NeonLevel;
