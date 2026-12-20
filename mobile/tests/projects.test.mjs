import test from "node:test";
import assert from "node:assert/strict";
import { DatabaseSync } from "node:sqlite";
import { empty, parseBackup, repository } from "../src/data.ts";
import { instant } from "../src/clock.ts";
import {
  focus,
  startAtHome,
  pause,
  resume,
  finish,
  switchTask,
  complete,
  manual,
  canStartAtHome,
} from "../src/actions.ts";
import { plan } from "../src/plan.ts";
import { usage, interveningTasks } from "../src/usage.ts";
import {
  checkedTitle,
  matchingProject,
  homeProjects,
  recordName,
} from "../src/projects.ts";

const zone = "Asia/Qatar",
  day = "2026-12-19",
  H = (h, m = 0) => instant(day, h * 60 + m, zone);
const proposal = {
  id: "proposal",
  title: "제안서 보내기",
  day,
  kind: "job",
  minutes: 30,
  deadline: 1230,
  start: 1290,
  end: 1350,
  travel: 0,
  priority: false,
  repeat: [],
  skip: [],
  until: null,
};
const gym = {
  ...proposal,
  id: "training",
  title: "운동",
  kind: "fixed",
  deadline: null,
  minutes: 60,
};
const key = proposal.id + "@" + day;
function project(id, title, archived = false) {
  return { id, title, archived };
}
function reopen(s) {
  return parseBackup(JSON.stringify(s));
}
test("Listing the home buttons is read-only. One tap starts at tap time and quick start never inherits the last project", () => {
  const s = empty(zone);
  s.projects.push(project("map", "지도"));
  const original = structuredClone(s);
  assert.ok(canStartAtHome(s, plan(s, H(17, 58))));
  assert.equal(homeProjects(s.projects)[0].id, "map");
  assert.deepEqual(s, original);
  assert.equal(startAtHome(s, H(18), { id: "map" }), true);
  assert.equal(focus(s).spans[0].start, H(18));
  assert.equal(recordName(s, focus(s)), "지도 몰입");
  finish(s, H(19));
  startAtHome(s, H(19));
  assert.equal(focus(s).project, null);
  assert.equal(recordName(s, focus(s)), "미분류 몰입");
  assert.equal(reopen(s).sessions.length, 2);
});
test("Trim once, reject empty, duplicate, overlong, missing and archived projects. A valid new name creates no goal", () => {
  const s = empty(zone);
  s.projects = [project("a", "독서"), project("b", "사진", true)];
  assert.equal(checkedTitle(s, " 독서 ", "a"), "독서");
  assert.equal(matchingProject(s, " 사진 ").archived, true);
  for (const title of [" ", " 독서 ", "사진", "가".repeat(81)])
    assert.throws(() => startAtHome(s, H(18), { title }));
  for (const id of ["b", "gone"])
    assert.throws(() => startAtHome(s, H(18), { id }));
  assert.equal(s.sessions.length, 0);
  assert.equal(s.projects.length, 2);
  startAtHome(s, H(18), { title: "  " + "가".repeat(80) + "  " });
  assert.equal(focus(s).project, s.projects[2].id);
  assert.equal(s.projects[2].title.length, 80);
  assert.deepEqual(s.weeks, {});
});
test("First start wins across rapid taps, pause and resume. Renaming and archival preserve identity and manual titles", () => {
  const s = empty(zone);
  startAtHome(s, H(18), { title: " 지도 " });
  const id = focus(s).project;
  for (const choice of [null, { id }, { title: "다른 이름" }])
    assert.equal(startAtHome(s, H(18), choice), false);
  pause(s, H(18, 1));
  assert.equal(startAtHome(s, H(18, 2), { title: "실수" }), false);
  s.projects[0].archived = true;
  s.projects[0].title = "동네 지도 앱";
  assert.deepEqual(homeProjects(s.projects), []);
  resume(s, H(18, 3));
  assert.equal(focus(s).project, id);
  assert.equal(recordName(s, focus(s)), "동네 지도 앱 몰입");
  assert.equal(focus(s).title, "");
  focus(s).title = "디자인";
  assert.equal(recordName(s, focus(s)), "디자인");
  finish(s, H(18, 4));
  assert.equal(reopen(s).sessions.length, 1);
  assert.equal(s.projects.length, 1);
});
test("Each active project starts directly, with a stable home position and original project index across usage and rename", () => {
  const s = empty(zone);
  s.projects = ["바", "다", "라", "가", "나", "마", "사"].map((title, i) =>
    project("p" + i, title, i === 2),
  );
  manual(s, { start: H(16), end: H(16, 10) }, H(18), "", "p5");
  const buttons = homeProjects(s.projects);
  assert.deepEqual(
    buttons.map((p) => p.index),
    [0, 1, 3, 4, 5, 6],
  );
  for (const { id, index } of buttons) {
    assert.equal(startAtHome(s, H(18, index), { id }), true);
    assert.equal(focus(s).project, id);
    assert.equal(
      startAtHome(s, H(18, index), { id: id === "p0" ? "p1" : "p0" }),
      false,
    );
    finish(s, H(18, index) + 30);
    assert.deepEqual(homeProjects(reopen(s).projects), buttons);
  }
  s.projects[1].title = "새 이름";
  assert.deepEqual(homeProjects(s.projects)[1], {
    id: "p1",
    title: "새 이름",
    index: 1,
  });
});
test("Recompute protected job, fixed time and bedtime at the tap, never create an orphan", () => {
  for (const [rules, h, m] of [
    [[proposal], 20, 0],
    [[gym], 21, 30],
    [[], 23, 30],
  ]) {
    const s = empty(zone);
    s.rules = rules;
    s.prefs.bed = 1410;
    assert.equal(canStartAtHome(s, plan(s, H(18))), true);
    assert.equal(startAtHome(s, H(h, m), { title: "독서" }), false);
    assert.equal(s.projects.length + s.sessions.length, 0);
  }
});
test("A real job interrupts the same project for 15 minutes. Reopening, reward, notes and both segments survive", () => {
  let s = empty(zone);
  s.rules = [proposal, gym];
  s.prefs.bed = 1410;
  startAtHome(s, H(18), { title: "지도" });
  focus(s).memo = "레이어 추가";
  const id = focus(s).project;
  switchTask(s, key, H(20));
  assert.equal(startAtHome(s, H(20, 1)), false);
  complete(s, key, H(20, 15));
  assert.equal(s.star, true);
  assert.equal(plan(s, H(20, 15)).free, 4500);
  assert.equal(startAtHome(s, H(20, 15), { title: "다른 일" }), false);
  s = reopen(s);
  resume(s, H(20, 15));
  s = reopen(s);
  assert.equal(focus(s).memo, "레이어 추가");
  assert.equal(focus(s).project, id);
  finish(s, H(21));
  const report = usage(s, H(21), "week");
  assert.equal(report.total, 10800);
  assert.deepEqual(
    report.rows.map((r) => [r.id, r.seconds]),
    [
      [id, 9900],
      [null, 900],
    ],
  );
  assert.equal(report.entries[0].spans.length, 2);
  assert.equal(interveningTasks(report, report.entries[0])[0].seconds, 900);
});
test("Failed SQLite write leaves neither project nor session, a single retry persists both in version 1", (ctx) => {
  const db = new DatabaseSync(":memory:");
  ctx.after(() => db.close());
  const open = () =>
    repository({
      execSync: (sql) => db.exec(sql),
      runSync: (sql, ...args) => db.prepare(sql).run(...args),
      getFirstSync: (sql) => db.prepare(sql).get(),
    });
  const repo = open(),
    create = () => repo.change((s) => startAtHome(s, H(18), { title: "지도" }));
  db.exec(
    "CREATE TRIGGER fail BEFORE UPDATE ON pocket BEGIN SELECT RAISE(ABORT,'disk full'); END;",
  );
  assert.throws(create, /저장하지 못했어요/);
  assert.equal(repo.get().projects.length, 0);
  assert.equal(open().get().sessions.length, 0);
  db.exec("DROP TRIGGER fail");
  create();
  const saved = open().get();
  assert.equal(saved.version, 1);
  assert.equal(saved.projects.length, 1);
  assert.equal(saved.sessions.length, 1);
  assert.equal(focus(saved).project, saved.projects[0].id);
});
