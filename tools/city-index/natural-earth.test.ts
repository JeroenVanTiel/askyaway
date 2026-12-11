import { describe, expect, it } from "vitest";
import { coastDistance, insideAny } from "./natural-earth.ts";

describe("natural earth geometry", () => {
  it("measures distance to the nearest coastline segment, up to a limit", () => {
    // A north-south coastline along 4.5 E; 0.05 degrees of longitude at 52 N is about 3.4 km.
    const near = coastDistance([[[4.5, 51.9], [4.5, 52.1]]], 5);
    expect(near(52, 4.55)).toBeCloseTo(3.42, 1);
    expect(near(52, 4.6)).toBe(Infinity);
    expect(near(52.2, 4.5)).toBe(Infinity);
  });
  it("tests points inside polygons, holes excluded", () => {
    const square: Array<[number, number]> = [[0, 0], [10, 0], [10, 10], [0, 10], [0, 0]];
    const hole: Array<[number, number]> = [[4, 4], [6, 4], [6, 6], [4, 6], [4, 4]];
    const inside = insideAny([[square, hole]]);
    expect(inside(2, 2)).toBe(true);
    expect(inside(5, 5)).toBe(false);
    expect(inside(11, 5)).toBe(false);
  });
});
