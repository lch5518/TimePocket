import test from "node:test";
import assert from "node:assert/strict";
import { DatabaseSync } from "node:sqlite";
import { empty, parseBackup, repository } from "../src/data.ts";
import { homeProjects, moveHomeProject, recordName } from "../src/projects.ts";
import { dragOffset, dropSlot, previewSlot } from "../src/projectGrid.ts";
import { startAtHome, finish, pause, resume, focus } from "../src/actions.ts";
import { elapsed } from "../src/plan.ts";
import { instant, hms } from "../src/clock.ts";
import { homeUsage } from "../src/usage.ts";

const t = instant("2026-12-19", 840, "Asia/Qatar");
function fixture() {
  const s = empty("Asia/Qatar");
  s.projects = ["a", "b", "c", "d", "e"].map((id) => ({
    id,
    title: id.toUpperCase(),
    archived: id === "b",
  }));
  return s;
}
const cards = (s) => homeProjects(s.projects, s.homeOrder);
const ids = (s) =>
  cards(s)
    .map((p) => p.id)
    .join("");
const reopen = (s) => parseBackup(JSON.stringify(s));

test("Reorder only the home buttons. Keep project indices, history and archived slots through backup and restore", () => {
  let s = reopen(fixture());
  assert.equal(ids(s), "acde");
  startAtHome(s, t, { id: "e" });
  finish(s, t + 60);
  const original = structuredClone(s);
  moveHomeProject(s, "e", "a");
  assert.equal(ids(s), "eacd");
  assert.deepEqual(
    cards(s).map((p) => p.index),
    [4, 0, 2, 3],
  );
  assert.deepEqual(s.projects, original.projects);
  assert.deepEqual(s.sessions, original.sessions);
  s = reopen(s);
  assert.equal(ids(s), "eacd");
  moveHomeProject(s, "a", "d");
  assert.equal(ids(s), "ecda");
  s.projects[1].archived = false;
  assert.equal(ids(s), "ebcda");
  s.projects[4].title = "최우선";
  startAtHome(s, t + 180, { title: "새 프로젝트" });
  const added = focus(s).project;
  finish(s, t + 210);
  assert.deepEqual(
    cards(reopen(s)).map((p) => p.id),
    ["e", "b", "c", "d", "a", added],
  );
  assert.equal(cards(s)[0].title, "최우선");
});

test("No-op, stale and archived drag targets preserve all data. Malformed saved orders are rejected", () => {
  const s = fixture();
  for (const pair of [
    ["a", "a"],
    ["a", "gone"],
    ["gone", "a"],
    ["b", "c"],
    ["e", "b"],
  ])
    moveHomeProject(s, ...pair);
  assert.deepEqual(s, fixture());
  for (const homeOrder of [
    ["a", "a"],
    ["a", "absent"],
  ])
    assert.throws(() => reopen({ ...s, homeOrder }));
});

test("Dropping on actual grid slots inserts in either direction, with variable row heights and single-column layout", () => {
  const cells = [
    { x: 0, y: 0, width: 150, height: 80 },
    { x: 160, y: 0, width: 150, height: 80 },
    { x: 0, y: 90, width: 150, height: 64 },
    { x: 160, y: 90, width: 150, height: 64 },
    { x: 0, y: 164, width: 150, height: 64 },
  ];
  assert.equal(dropSlot(cells, 3, -160, -82), 0);
  assert.equal(dropSlot(cells, 1, 0, 82), 3);
  assert.equal(dropSlot(cells, 0, 5, 3), 0);
  assert.equal(dropSlot(cells, 2, 300, 0), 3);
  assert.equal(dropSlot([cells[0], cells[2], cells[4]], 2, 0, -180), 0);
  assert.deepEqual(
    cells.map((_, i) => previewSlot(i, 3, 0)),
    [1, 2, 3, 0, 4],
  );
  assert.deepEqual(
    cells.map((_, i) => previewSlot(i, 0, 3)),
    [3, 0, 1, 2, 4],
  );
});

test("Reopen SQLite after direct and paused finishes. Preserve just the timed segments and the project with no form data", (ctx) => {
  const db = new DatabaseSync(":memory:");
  ctx.after(() => db.close());
  const open = () =>
    repository({
      execSync: (sql) => db.exec(sql),
      runSync: (sql, ...params) => db.prepare(sql).run(...params),
      getFirstSync: (sql) => db.prepare(sql).get(),
    });
  const repo = open();
  repo.restore(JSON.stringify(fixture()));
  repo.change((s) => moveHomeProject(s, "d", "a"));
  repo.change((s) => startAtHome(s, t, { id: cards(s)[0].id }));
  repo.change((s) => finish(s, t + 130));
  let s = open().get();
  assert.equal(ids(s), "dace");
  assert.equal(s.focus, null);
  assert.equal(s.sessions[0].project, "d");
  assert.equal(recordName(s, s.sessions[0]), "D 몰입");
  assert.equal(s.sessions[0].memo, "");
  assert.equal(elapsed(s.sessions[0], t + 900), 130);
  repo.change((s) => startAtHome(s, t + 200));
  repo.change((s) => pause(s, t + 220));
  repo.change((s) => resume(s, t + 255));
  repo.change((s) => pause(s, t + 270));
  repo.change((s) => finish(s, t + 290));
  s = open().get();
  assert.equal(s.focus, null);
  assert.equal(s.sessions.length, 2);
  assert.equal(s.sessions[1].project, null);
  assert.equal(elapsed(s.sessions[1], t + 900), 35);
});

test("A drag from either half of the full-width last project follows that column", () => {
  const cells = [
    { x: 0, y: 0, width: 170, height: 66 },
    { x: 180, y: 0, width: 170, height: 66 },
    { x: 0, y: 76, width: 350, height: 66 },
  ];
  for (const [start, end, slot] of [
    [105, 105, 0],
    [285, 285, 1],
    [105, 285, 1],
    [285, 105, 0],
  ]) {
    const dx = dragOffset(cells, 2, start, end, 390);
    assert.equal(dropSlot(cells, 2, dx, -76), slot);
    assert.equal(dropSlot(cells, 2, dx, 0), 2);
  }
  assert.equal(dragOffset(cells, 1, 225, 120, 390), -105);
  assert.equal(dropSlot(cells, 1, 0, 76), 2);
});

// The session covers every active span of the current focus. Only the daily total is clipped at midnight.
function clocks(s, now) {
  return [hms(elapsed(focus(s), now)), hms(homeUsage(s, now).focusAt(now))];
}
test("Starting the same project again resets the session but keeps today's earlier work", () => {
  const s = fixture();
  startAtHome(s, t, { id: "a" });
  finish(s, t + 1500);
  startAtHome(s, t + 1800, { id: "a" });
  assert.deepEqual(clocks(s, t + 1800), ["00:00:00", "00:25:00"]);
  assert.deepEqual(clocks(s, t + 1865), ["00:01:05", "00:26:05"]);
  pause(s, t + 1865);
  assert.deepEqual(clocks(s, t + 2000), ["00:01:05", "00:26:05"]);
  const restored = reopen(s);
  resume(restored, t + 2000);
  assert.deepEqual(clocks(reopen(restored), t + 2030), [
    "00:01:35",
    "00:26:35",
  ]);
});
test("A focus spanning midnight keeps its session time while only the daily timer resets", () => {
  const s = fixture();
  const midnight = instant("2026-12-20", 0, s.prefs.zone);
  startAtHome(s, midnight - 600);
  assert.deepEqual(clocks(s, midnight), ["00:10:00", "00:00:00"]);
  assert.deepEqual(clocks(s, midnight + 1), ["00:10:01", "00:00:01"]);
  pause(s, midnight + 20);
  resume(s, midnight + 60);
  assert.deepEqual(clocks(s, midnight + 80), ["00:10:40", "00:00:40"]);
});
