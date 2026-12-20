import test from "node:test";
import assert from "node:assert/strict";
import { example } from "./dashboard-fixture.mjs";
import { empty, parseBackup } from "../src/data.ts";
import {
  startAtHome,
  start,
  finish,
  pause,
  resume,
  manual,
} from "../src/actions.ts";
import {
  instant,
  duration,
  checkedMinutes,
  durationInput,
  hms,
} from "../src/clock.ts";
import {
  homeUsage,
  intervalLabel,
  currentPeriodLabel,
  periodBounds,
  usage,
  progress,
  stepDate,
  interveningTasks,
} from "../src/usage.ts";
const zone = "Asia/Qatar",
  H = (d, m = 0) => instant(d, m, zone);
const row = (r, id) => r.rows.find((x) => x.id === id);
function agree(r) {
  assert.equal(
    r.rows.reduce((sum, p) => sum + p.seconds, 0),
    r.total,
  );
  assert.equal(
    r.entries.reduce((sum, e) => sum + e.seconds, 0),
    r.total,
  );
  assert.equal(
    new Set(r.entries.map((e) => e.record.id)).size,
    r.entries.length,
  );
  for (const p of r.rows) {
    const items = r.entries.filter((e) => e.record.project === p.id);
    assert.equal(items.length, p.count);
    assert.equal(
      items.reduce((sum, e) => sum + e.seconds, 0),
      p.seconds,
    );
  }
}
test("v2.2 total usage in each period equals detail records with the same boundaries and IDs", () => {
  const { s, now } = example();
  for (const [mode, total, count] of [
    ["day", 3, 2],
    ["week", 5.5, 6],
    ["month", 9.5, 9],
    ["all", 13, 11],
  ]) {
    const r = usage(s, now, mode);
    agree(r);
    assert.equal(r.total, total * 3600);
    assert.equal(r.entries.length, count);
    if (mode !== "week") assert.ok(r.rows.every((x) => x.goal === null));
    if (mode === "all") {
      assert.equal(row(r, "photo").seconds, 7200);
      assert.ok(row(r, "photo").archived);
    }
  }
});
test("Shares are distinct from weekly progress. Above-target bar caps at 100% without hiding actual percent", () => {
  const { s, now } = example(),
    r = usage(s, now, "week");
  assert.deepEqual(
    r.rows.map((p) => [p.id, p.percent]),
    [
      ["map", 50],
      ["book", 27],
      ["data", 14],
      [null, 9],
    ],
  );
  assert.deepEqual(progress(row(r, "map")), {
    percent: 46,
    fraction: 2.75 / 6,
    left: 11700,
  });
  assert.equal(progress(row(r, "data")), null);
  assert.equal(progress(row(r, null)), null);
  assert.deepEqual(progress(row(usage(s, now, "week", "2026-12-13"), "map")), {
    percent: 200,
    fraction: 1,
    left: -3600,
  });
  const e = r.entries[0];
  assert.equal(e.spans.length, 2);
  assert.equal(e.seconds, 9900);
  assert.equal(interveningTasks(r, e)[0].record.title, "제안서 보내기");
});
test("Move, reclassify both spans, delete and add manual time without counting overlaps or inventing a reason for a gap", () => {
  const { s, now } = example();
  s.sessions.find((x) => x.title === "아이디어 메모").project = "map";
  const r = usage(s, now, "week");
  agree(r);
  assert.deepEqual(
    [r.total, row(r, "map").seconds, row(r, null).seconds],
    [19800, 10800, 900],
  );
  s.sessions.find((x) => x.spans.length === 2).project = "book";
  s.sessions = s.sessions.filter((x) => !x.task);
  const next = usage(s, now, "week");
  agree(next);
  assert.equal(row(next, "book").seconds, 15300);
  assert.equal(row(next, null), undefined);
  assert.deepEqual(interveningTasks(next, next.entries[0]), []);
  manual(s, { start: now - 5400, end: now }, now, "수동 입력", "map");
  const updated = usage(parseBackup(JSON.stringify(s)), now, "week");
  agree(updated);
  assert.equal(updated.total, 19800);
  assert.equal(row(updated, "map").seconds, 1800);
});
test("Week and day split at the configured local midnight with no double count, even when the week start changes", () => {
  const s = empty(zone),
    t = H("2026-12-14"),
    now = t + 7200;
  manual(s, { start: t - 600, end: t + 1200 }, now, "", null);
  for (const mode of ["day", "week"]) {
    const prior = usage(s, now, mode, "2026-12-13"),
      current = usage(s, now, mode);
    agree(prior);
    agree(current);
    assert.equal(prior.total, 600);
    assert.equal(current.total, 1200);
  }
  assert.equal(usage(s, now, "all").total, 1800);
  s.prefs.weekStart = 0;
  assert.equal(usage(s, now, "week").total, 1800);
  s.prefs.zone = "Asia/Seoul";
  assert.equal(usage(s, now, "day").total, 1800);
});
test("Time while paused never accrues, only current open segments are live, resumed segments count once", () => {
  const s = empty(zone),
    t = H("2026-12-14");
  startAtHome(s, t - 60, { title: "개발" });
  assert.equal(
    usage(s, t + 10, "day", "2026-12-13").entries[0].spans[0].ongoing,
    false,
  );
  assert.equal(usage(s, t + 10, "day").entries[0].spans[0].ongoing, true);
  pause(s, t + 35);
  assert.equal(usage(s, t + 600, "day").total, 35);
  resume(s, t + 700);
  const r = usage(s, t + 730, "day");
  agree(r);
  assert.equal(r.total, 65);
  assert.equal(r.entries.length, 1);
  assert.equal(r.entries[0].spans.length, 2);
  assert.deepEqual(interveningTasks(r, r.entries[0]), []);
});
test("Empty projects have no share and sub-minute records add up before formatting", () => {
  const s = empty(zone),
    now = H("2026-12-19", 800);
  assert.deepEqual(usage(s, now, "day").rows, []);
  s.projects = [
    { id: "b", title: "나", archived: false },
    { id: "a", title: "가", archived: false },
  ];
  let r = usage(s, now, "day");
  assert.deepEqual(
    r.rows.map((x) => [x.id, x.percent]),
    [
      ["a", null],
      ["b", null],
    ],
  );
  for (const [i, id] of ["b", "a"].entries())
    manual(
      s,
      { start: now - 100 + i * 40, end: now - 65 + i * 40 },
      now,
      "",
      id,
    );
  r = usage(s, now, "day");
  agree(r);
  assert.equal(duration(r.rows[0].seconds), "35초");
  assert.equal(r.total, 70);
  assert.equal(duration(r.total), "1분");
  assert.equal(usage(s, now, "day", "2026-12-18").rows.length, 0);
});
test("Historical goal-only rows, zero goals, empty periods, archived projects, and zero duration at midnight", () => {
  const { s, now } = example();
  s.sessions = [];
  s.weeks["2026-12-07"].goals.data = 0;
  let r = usage(s, now, "week", "2026-12-09");
  assert.deepEqual(
    r.rows.map((p) => p.id),
    ["book", "map"],
  );
  assert.equal(r.total, 0);
  assert.equal(r.rows[0].percent, null);
  const t = H("2026-12-18");
  s.prefs.bed = null;
  assert.equal(startAtHome(s, t), true);
  pause(s, t);
  assert.equal(usage(s, now, "day", "2026-12-17").entries.length, 0);
  r = usage(s, now, "day", "2026-12-18");
  agree(r);
  assert.equal(r.entries.length, 1);
  assert.equal(r.rows[0].percent, null);
});
test("Month ends, leap years, future navigation, DST and exact boundaries", () => {
  const s = empty(zone),
    now = H("2026-12-19");
  assert.equal(stepDate("2024-03-31", "month", -1, "2026-12-19"), "2024-02-29");
  assert.equal(stepDate("2026-12-18", "week", 1, "2026-12-19"), "2026-12-19");
  assert.equal(periodBounds(s, now, "day", "2026-12-20").first, "2026-12-19");
  const t = H("2026-12-01");
  manual(s, { start: t - 30, end: t }, now, "", null);
  manual(s, { start: t, end: t + 55 }, now, "", null);
  for (const [d, total] of [
    ["2026-11-30", 30],
    ["2026-12-02", 55],
  ]) {
    const r = usage(s, now, "month", d);
    agree(r);
    assert.equal(r.total, total);
    assert.equal(r.entries.length, 1);
  }
  s.prefs.zone = "America/New_York";
  for (const [date, hours] of [
    ["2026-03-08", 23],
    ["2026-11-01", 25],
  ]) {
    const { from, to } = periodBounds(s, now, "day", date);
    assert.equal(to - from, hours * 3600);
  }
});

test("Sub-minute records show seconds while normal intervals stay compact", () => {
  const t = H("2026-12-19", 540);
  assert.equal(
    intervalLabel({ start: t + 3, end: t + 17, ongoing: false }, zone),
    "09:00:03 – 09:00:17",
  );
  assert.equal(
    intervalLabel({ start: t, end: t + 3600, ongoing: false }, zone),
    "09:00 – 10:00",
  );
});

test("Durations show seconds below one minute and full hours without wrapping at midnight", () => {
  for (const [s, label] of [
    [-1, "0분"],
    [0, "0분"],
    [1, "1초"],
    [59, "59초"],
    [60, "1분"],
    [3599, "59분"],
    [3600, "1시간"],
    [3690, "1시간 1분"],
    [90000, "25시간"],
    [604800, "168시간"],
  ])
    assert.equal(duration(s), label);
});

test("Exact minute values from existing goals and task estimates survive editing", () => {
  for (let minutes = 0; minutes <= 10080; minutes++) {
    const v = durationInput(minutes);
    assert.equal(checkedMinutes(v, "week"), minutes);
    if (minutes > 0 && minutes <= 1440)
      assert.equal(checkedMinutes(v), minutes);
  }
  assert.deepEqual(durationInput(165), { hours: "2", minutes: "45" });
  assert.equal(checkedMinutes({ hours: "", minutes: "90" }), 90);
  assert.equal(checkedMinutes({ hours: "01", minutes: "05" }), 65);
  assert.equal(checkedMinutes({ hours: "", minutes: "" }, "week"), 0);
});
test("Task durations and optional weekly goals enforce their own limits without rounding", () => {
  for (const invalid of ["0.5", "1,5", "-1", "3e1", "1:30", "5분"]) {
    assert.throws(
      () => checkedMinutes({ hours: invalid, minutes: "" }),
      /정수/,
    );
    assert.throws(
      () => checkedMinutes({ hours: "1", minutes: invalid }, "week"),
      /정수/,
    );
  }
  assert.throws(() => checkedMinutes(durationInput(0)), /1분/);
  assert.throws(() => checkedMinutes(durationInput(1441)), /24시간/);
  assert.throws(() => checkedMinutes(durationInput(10081), "week"), /168시간/);
});
test("A restored project keeps the same day total and weekly goal after reopening the editor", () => {
  const { s, now } = example();
  const loaded = parseBackup(JSON.stringify(s));
  const goal = loaded.weeks["2026-12-14"].goals;
  goal.map = checkedMinutes(durationInput(goal.map), "week");
  const row = usage(loaded, now, "week").rows.find((r) => r.id === "map");
  assert.equal(duration(row.goal), "6시간");
  assert.equal(duration(progress(row).left), "3시간 15분");
  assert.equal(
    duration(homeUsage(loaded, now).byProject.get("map")),
    "2시간 45분",
  );
  assert.deepEqual(loaded, s);
});
test("Period labels identify the current day, week and month", () => {
  assert.deepEqual(["day", "week", "month", "all"].map(currentPeriodLabel), [
    "오늘",
    "이번 주",
    "이번 달",
    "전체 기간",
  ]);
});

test("Home shows each project's daily time and the focus clock excludes separate tasks", () => {
  const { s, now } = example();
  const daily = homeUsage(s, now);
  const report = usage(s, now, "day");
  for (const item of report.rows) {
    if (item.id) assert.equal(daily.byProject.get(item.id) ?? 0, item.seconds);
  }
  assert.equal(duration(daily.byProject.get("map")), "2시간 45분");
  assert.equal(duration(daily.byProject.get("book") ?? 0), "0분");
  assert.equal(hms(daily.focusAt(now)), "02:45:00");
  assert.equal(report.total, 3 * 3600);
});
test("Daily clock includes earlier and unassigned focus, freezes for pauses and catches up after reopen", () => {
  const { s, now } = example();
  start(s, now);
  const live = homeUsage(s, now);
  assert.equal(hms(live.focusAt(now + 1)), "02:45:01");
  assert.equal(hms(live.focusAt(now + 65)), "02:46:05");
  pause(s, now + 65);
  assert.equal(hms(homeUsage(s, now + 65).focusAt(now + 300)), "02:46:05");
  resume(s, now + 300);
  const restored = parseBackup(JSON.stringify(s));
  assert.equal(
    hms(homeUsage(restored, now + 302).focusAt(now + 331)),
    "02:46:36",
  );
  finish(s, now + 331);
  start(s, now + 360, "map");
  assert.equal(hms(homeUsage(s, now + 360).focusAt(now + 400)), "02:47:16");
  finish(s, now + 400);
  assert.equal(homeUsage(s, now + 400).byProject.get("map"), 9900 + 40);
});
test("At local midnight only today's portion of an ongoing session and edited assignments count", () => {
  const s = empty(zone);
  s.projects = [
    { id: "a", title: "독서", archived: false },
    { id: "b", title: "운동", archived: false },
  ];
  s.prefs.bed = 60;
  const midnight = H("2026-12-19");
  start(s, midnight - 120, "a");
  assert.equal(homeUsage(s, midnight - 1).focusAt(midnight - 1), 119);
  assert.equal(homeUsage(s, midnight).focusAt(midnight), 0);
  assert.equal(homeUsage(s, midnight).focusAt(midnight + 36), 36);
  finish(s, midnight + 36);
  assert.equal(
    duration(homeUsage(s, midnight + 36).byProject.get("a")),
    "36초",
  );
  s.sessions[0].project = "b";
  const changed = homeUsage(s, midnight + 40);
  assert.equal(changed.byProject.has("a"), false);
  assert.equal(changed.byProject.get("b"), 36);
  assert.equal(changed.focusAt(midnight + 40), 36);
  s.prefs.zone = "America/New_York";
  assert.equal(homeUsage(s, midnight + 40).focusAt(midnight + 40), 156);
});
