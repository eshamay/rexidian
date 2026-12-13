import { expect, test } from "vitest";

// Temporary: proves a failing check blocks merging. Never merged.
test("ruleset probe fails on purpose", () => {
  expect(1).toBe(2);
});
