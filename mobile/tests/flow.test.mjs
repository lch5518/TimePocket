import test from "node:test";
import assert from "node:assert/strict";
import { DatabaseSync } from "node:sqlite";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import {
  empty,
  parseBackup,
  check,
  repository,
  freshWeek,
} from "../src/data.ts";
import { instant, duration, addDay, civil, weekOf } from "../src/clock.ts";
import {
  weekBudget,
  projectTotals,
  plan,
  allocate,
  elapsed,
  activityDay,
  items,
  editRule,
  reminders,
  lookup,
} from "../src/plan.ts";
import {
  start,
  pause,
  resume,
  finish,
  switchTask,
  complete,
  stopTask,
  ignore,
  manual,
  manualGaps,
  setRemaining,
} from "../src/actions.ts";
const zone = "Asia/Qatar",
  day = "2026-12-16";
const H = (h, m = 0) => instant(day, h * 60 + m, zone);
function rule(id, minutes, deadline, extra = {}) {
  return {
    id,
    title: id,
    day,
    kind: "job",
    minutes,
    deadline,
    start: 1290,
    end: 1350,
    travel: 0,
    priority: false,
    repeat: [],
    skip: [],
    until: null,
    ...extra,
  };
}
const a = rule("proposal", 30, 1230),
  b = rule("training", 60, null, { kind: "fixed" }),
  key = "proposal@" + day;
function setup(...r) {
  const s = empty(zone);
  s.prefs.bed = 1410;
  s.rules = structuredClone(r);
  return s;
}
function reopen(s) {
  return parseBackup(JSON.stringify(s));
}
test("first launch has no fabricated balance, duplicate starts and pauses are harmless", () => {
  let s = empty(zone);
  assert.equal(plan(s, H(18)).known, false);
  start(s, H(18));
  start(s, H(18, 1));
  pause(s, H(18, 10));
  pause(s, H(18, 11));
  s = reopen(s);
  resume(s, H(18, 15));
  resume(s, H(18, 16));
  s = reopen(s);
  finish(s, H(18, 25));
  assert.equal(s.sessions.length, 1);
  assert.equal(elapsed(s.sessions[0], H(19)), 1200);
});
test("v2 evening, one tap and one reward, adjacent segments, early and on-time completion", () => {
  for (const m of [15, 30]) {
    let s = setup(a, b);
    assert.equal(duration(plan(s, H(18)).free), "2시간");
    start(s, H(18));
    assert.equal(plan(s, H(20)).due.id, key);
    assert.equal(s.sessions[0].spans[0].end, null);
    switchTask(s, key, H(20));
    switchTask(s, key, H(20, 1));
    assert.equal(s.sessions.length, 2);
    assert.equal(s.sessions[0].spans[0].end, s.sessions[1].spans[0].start);
    assert.equal(lookup(s, key, H(20, 10)).remaining, 1200);
    complete(s, key, H(20, m));
    s = reopen(s);
    assert.equal(
      duration(plan(s, H(20, m)).free),
      m === 15 ? "1시간 15분" : "1시간",
    );
    assert.equal(s.star, true);
    resume(s, H(20, m));
    complete(s, key, H(20, 40));
    assert.equal(s.reward, false);
    assert.equal(s.sessions[0].spans.length, 2);
    check(s);
  }
});
test("ignore does not close focus or repeat the prompt", () => {
  const s = setup(a);
  start(s, H(18));
  ignore(s, key);
  assert.equal(plan(s, H(20, 1)).due, undefined);
  assert.equal(elapsed(s.sessions[0], H(20, 1)), 7260);
});
test("two jobs and an equal-deadline priority", () => {
  const s = setup(a, rule("second", 60, 1260));
  assert.equal(plan(s, H(18)).free, 5400);
  s.rules[1].deadline = 1230;
  s.rules[0].priority = true;
  assert.equal(plan(s, H(18)).reserve[key], H(19));
});
test("v1 total, overlap, travel, late start, negative budget and weekly independence", () => {
  const r = rule("exercise", 60, null, {
    kind: "fixed",
    start: 1200,
    end: 1260,
  });
  const s = setup(r, rule("dinner", 45, null), rule("read", 45, null));
  const p = plan(s, H(18, 30));
  assert.equal(p.free, 5400);
  assert.equal(p.total, 9000);
  manual(s, { start: H(16), end: H(17) }, H(19), "", null);
  s.projects.push({ id: "project", title: "읽기", archived: false });
  s.weeks[day] = { ...freshWeek(), goals: { project: 360 } };
  assert.equal(plan(s, H(19)).total, 7200);
  assert.equal(plan(s, H(19)).free, 3600);
  s.rules.push({ ...r, id: "other", start: 1230, end: 1290 });
  assert.equal(plan(s, H(18, 30)).overlap, 1800);
  assert.equal(plan(s, H(18, 30)).total, 7200);
  s.rules[0].travel = 15;
  assert.equal(plan(s, H(18, 30)).free, 4500);
  assert.equal(plan(s, H(22, 30)).shortage, 1800);
  assert.equal(plan(s, H(22, 30)).free, 0);
  assert.equal(plan(s, H(20)).due.type, "fixed");
});
test("estimate overrun never marks a task done, stopping a task maintains focus and remaining work", () => {
  const s = setup(a, b);
  start(s, H(18));
  switchTask(s, key, H(20));
  assert.equal(lookup(s, key, H(20, 40)).remaining, 0);
  assert.equal(s.done[key], undefined);
  setRemaining(s, key, 10, H(20, 40));
  stopTask(s, H(20, 45));
  assert.equal(lookup(s, key, H(20, 45)).remaining, 300);
  assert.equal(s.star, false);
  check(s);
});
test("continuous session spans calendar week and DST by elapsed instants", () => {
  const s = empty(zone),
    t = instant("2026-12-21", 0, zone);
  start(s, t - 600);
  finish(s, t + 1200);
  assert.equal(weekOf("2026-12-20", 1), "2026-12-14");
  assert.equal(elapsed(s.sessions[0], t + 1500, 0, t), 600);
  assert.equal(elapsed(s.sessions[0], t + 1500, t), 1200);
  s.prefs.zone = "Pacific/Honolulu";
  assert.equal(elapsed(reopen(s).sessions[0], t + 1800), 1800);
  const ny = "America/New_York";
  assert.equal(
    instant("2026-03-08", 210, ny) - instant("2026-03-08", 90, ny),
    3600,
  );
  assert.equal(
    instant("2026-11-01", 180, ny) - instant("2026-11-01", 0, ny),
    14400,
  );
});
test("bedtime after midnight belongs to the same activity day", () => {
  const s = setup();
  s.prefs.bed = 90;
  assert.equal(activityDay(s, H(24, 30)), day);
  assert.equal(plan(s, H(24, 30)).free, 3600);
  assert.equal(plan(s, H(26)).due.type, "sleep");
});
test("recurring exception and future change leave other days intact", () => {
  const s = setup({ ...a, repeat: [0, 1, 2, 3, 4, 5, 6] });
  const x = items(s, day, H(18))[0];
  editRule(s, x, { ...x.rule, title: "한 번만" }, "once");
  assert.equal(items(s, day, H(18))[0].rule.title, "한 번만");
  const d = addDay(day, 1);
  const y = items(s, d, H(18))[0];
  assert.equal(y.rule.title, "proposal");
  editRule(s, y, null, "future");
  assert.equal(items(s, addDay(day, 3), H(18)).length, 0);
  assert.equal(items(reopen(s), day, H(18)).length, 1);
});
test("notification times follow rescheduling, no duplicates or late replay", () => {
  const s = setup(a, b);
  assert.deepEqual(reminders(s, H(18)), []);
  s.prefs.alerts = true;
  assert.equal(reminders(s, H(18))[0].time, H(20));
  s.rules[0].minutes = 40;
  assert.equal(reminders(s, H(18))[0].time, H(19, 50));
  assert.ok(!reminders(s, H(20)).some((e) => e.id === key));
  complete(s, key, H(18, 30));
  assert.ok(!reminders(s, H(18, 31)).some((e) => e.id === key));
  assert.equal(s.star, false);
});
test("manual overlap saves only gaps and preserves valid backups", () => {
  const s = setup();
  manual(s, { start: H(10), end: H(11) }, H(15), "", null);
  const r = { start: H(10, 30), end: H(11, 30) };
  assert.equal(manualGaps(s, r, H(15)).overlap, 1800);
  manual(s, r, H(15), "", null);
  assert.equal(
    s.sessions.reduce((n, x) => n + elapsed(x, H(15)), 0),
    5400,
  );
  reopen(s);
  s.sessions[1].spans[0].start = H(10, 59);
  assert.throws(() => reopen(s));
  assert.throws(() => parseBackup('{"version":2}'));
});
test("actual SQLite file restart, rejected writes, invalid backup, restore and deletion", (ctx) => {
  const folder = mkdtempSync(join(tmpdir(), "time-pocket-"));
  ctx.after(() => rmSync(folder, { force: true, recursive: true }));
  function open() {
    const db = new DatabaseSync(join(folder, "pocket.db"));
    const repo = repository({
      execSync: (sql) => db.exec(sql),
      runSync: (sql, ...args) => db.prepare(sql).run(...args),
      getFirstSync: (sql) => db.prepare(sql).get(),
    });
    return { db, repo };
  }
  const one = open();
  one.repo.change((s) => start(s, H(18)));
  const saved = JSON.stringify(one.repo.get());
  one.db.close();
  const two = open();
  assert.deepEqual(two.repo.get(), JSON.parse(saved));
  assert.throws(() => two.repo.restore("broken"));
  assert.deepEqual(two.repo.get(), JSON.parse(saved));
  assert.throws(() =>
    two.repo.change((s) => {
      s.prefs.bed = 1440;
    }),
  );
  assert.deepEqual(two.repo.get(), JSON.parse(saved));
  two.db.exec(
    "CREATE TRIGGER broken BEFORE UPDATE ON pocket BEGIN SELECT RAISE(ABORT,'disk full'); END;",
  );
  assert.throws(() => two.repo.change((s) => finish(s, H(19))));
  assert.deepEqual(two.repo.get(), JSON.parse(saved));
  two.db.exec("DROP TRIGGER broken");
  two.repo.clear();
  assert.equal(two.repo.get().sessions.length, 0);
  two.repo.restore(saved);
  two.db.close();
  const three = open();
  assert.deepEqual(three.repo.get(), JSON.parse(saved));
  three.db.close();
});
test("1000 deterministic short schedules agree with independent backward second-by-second placement", () => {
  let seed = 17;
  const rnd = (n) => {
    seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0;
    return seed % n;
  };
  for (let k = 0; k < 1000; k++) {
    const bed = 1 + rnd(110),
      now = rnd(bed);
    const blocks = Array.from({ length: rnd(6) }, () => {
      const start = rnd(bed);
      return { start, end: start + rnd(20) };
    });
    const jobs = Array.from({ length: rnd(6) }, (_, i) => ({
      key: "j" + i,
      remaining: rnd(25) + 1,
      deadline: rnd(bed + 4),
      priority: false,
    }));
    const free = new Set();
    for (let t = now; t < bed; t++)
      if (!blocks.some((r) => r.start <= t && t < r.end)) free.add(t);
    let shortage = 0;
    for (const j of jobs.sort((a, b) => b.deadline - a.deadline)) {
      let left = j.remaining;
      for (let t = Math.min(j.deadline, bed) - 1; t >= now && left; t--)
        if (free.delete(t)) left--;
      shortage += left;
    }
    let span = 0;
    if (!shortage) while (free.has(now + span)) span++;
    const result = allocate(now, bed, blocks, jobs);
    assert.equal(
      result.free,
      span,
      JSON.stringify({ blocks, now, bed, jobs, result }),
    );
    assert.equal(result.shortage, shortage);
  }
});
test("weekly budget merges sleep, transit and duplicate fixed slots. Goals never reduce the home balance", () => {
  const s = setup(a, b, { ...b, id: "same", travel: 30 });
  const startWeek = weekOf(day, 1);
  const before = plan(s, H(18)).free;
  const { a: from, b: to, budget } = weekBudget(s, startWeek, H(18));
  assert.equal(budget, (16.5 * 7 - 1.5 - 0.5) * 3600);
  s.projects.push({ id: "design", title: "디자인", archived: false });
  s.weeks[startWeek] = { ...freshWeek(), goals: { design: 360 } };
  manual(s, { start: from - 300, end: from + 900 }, H(18), "", "design");
  start(s, H(17));
  pause(s, H(17, 30));
  resume(s, H(17, 40));
  assert.deepEqual(projectTotals(s, H(18), from, to), [
    [null, 3000],
    ["design", 900],
  ]);
  assert.equal(plan(s, H(18)).free, before);
  assert.equal(weekBudget(s, startWeek, H(18)).budget, budget);
});
test("when two jobs are due, keep the original session across both switches and grant only one skin", () => {
  let s = setup(a, rule("second", 60, 1260));
  start(s, H(18));
  s.sessions[0].memo = "다음 장";
  const original = s.focus;
  const other = "second@" + day;
  assert.equal(plan(s, H(19, 30)).due.id, key);
  switchTask(s, key, H(19, 30));
  s = reopen(s);
  assert.equal(plan(s, H(20)).due, undefined);
  complete(s, key, H(20));
  assert.equal(plan(s, H(20)).due.id, other);
  assert.ok(s.star);
  s.prefs.skin = "sun";
  switchTask(s, other, H(20));
  complete(s, other, H(21));
  assert.equal(s.prefs.skin, "sun");
  assert.equal(s.reward, false);
  resume(s, H(21));
  s = reopen(s);
  assert.equal(s.focus, original);
  assert.equal(s.sessions[0].memo, "다음 장");
  assert.equal(elapsed(s.sessions[0], H(21, 30)), 7200);
});
test("manual completion or a task started while paused does not qualify for the focus reward", () => {
  const s = setup(a);
  start(s, H(18));
  pause(s, H(19));
  switchTask(s, key, H(19, 10));
  complete(s, key, H(19, 20));
  assert.equal(reopen(s).star, false);
});
test("rescheduling keeps prior work, removes the old alarm and leaves one new occurrence", () => {
  const s = setup(a);
  s.prefs.alerts = true;
  switchTask(s, key, H(18));
  stopTask(s, H(18, 15));
  const next = addDay(day, 1),
    i = lookup(s, key, H(18, 20));
  editRule(s, i, { ...a, day: next }, "once");
  assert.equal(items(s, day, H(18, 20)).length, 0);
  assert.equal(items(s, next, H(18, 20))[0].remaining, 900);
  assert.deepEqual(
    reminders(s, H(18, 20))
      .filter((e) => e.type === "job")
      .map((e) => e.time),
    [instant(next, 1215, zone)],
  );
});
test("malformed backups cannot strand an active task on a nonexistent occurrence", () => {
  const s = setup(a);
  start(s, H(18));
  switchTask(s, key, H(20));
  s.rules[0].skip.push(day);
  assert.throws(() => reopen(s));
  s.rules[0].skip = [];
  s.sessions[1].task = "proposal@2026-02-31";
  assert.throws(() => reopen(s));
});
