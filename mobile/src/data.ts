import { z } from "zod";
import { addDay, civil, systemZone, weekday } from "./clock.ts";
const id = z.string().regex(/^[a-z0-9-]{1,65}$/);
const date = z
  .string()
  .regex(/^\d{4}-\d\d-\d\d$/)
  .refine((s) => {
    try {
      return (
        addDay(s, 0) === s && +s.slice(0, 4) >= 1970 && +s.slice(0, 4) <= 2200
      );
    } catch {
      return false;
    }
  });
const key = z
  .string()
  .regex(/^[a-z0-9-]{1,65}@\d{4}-\d\d-\d\d$/)
  .refine((k) => date.safeParse(k.split("@")[1]).success);
const txt = z.string().max(500);
const title = z.string().trim().min(1).max(80);
const natural = z.number().int().nonnegative();
const min = natural.max(1439);
const second = natural.max(7300000000);
const dayNo = natural.max(6);
const rule = z.strictObject({
  id,
  title,
  day: date,
  kind: z.enum(["fixed", "job"]),
  start: min,
  end: min,
  travel: natural.max(720),
  minutes: natural.min(1).max(1440),
  deadline: min.nullable(),
  priority: z.boolean(),
  repeat: z.array(dayNo).max(7),
  until: date.nullable(),
  skip: z.array(date),
});
const session = z.strictObject({
  id,
  title: txt,
  project: id.nullable(),
  memo: txt,
  task: key.nullable(),
  spans: z
    .array(z.strictObject({ start: second, end: second.nullable() }))
    .min(1),
});
const week = z.strictObject({
  goals: z.record(id, natural.max(7 * 1440)),
  themes: z.array(txt).length(7),
  note: txt,
  ideas: z.array(title),
});
export const schema = z.strictObject({
  version: z.literal(1),
  prefs: z.strictObject({
    zone: z.string().max(80),
    wake: min,
    bed: min.nullable(),
    weekStart: dayNo,
    alerts: z.boolean(),
    reduce: z.boolean(),
    skin: z.enum(["sun", "star"]),
  }),
  star: z.boolean(),
  rules: z.array(rule),
  sessions: z.array(session),
  projects: z.array(z.strictObject({ id, title, archived: z.boolean() })),
  homeOrder: z.array(id).optional(),
  weeks: z.record(date, week),
  done: z.record(key, second),
  ignored: z.array(z.string().max(120)),
  adjust: z.record(key, natural.max(10 ** 8)),
  focus: id.nullable(),
  task: id.nullable(),
  back: z.boolean(),
  reward: z.boolean(),
  fromFocus: z.boolean().default(false),
});
export type State = z.infer<typeof schema>;
export type Rule = z.infer<typeof rule>;
export type Session = z.infer<typeof session>;
export type Week = z.infer<typeof week>;
export type Span = Session["spans"][number];
export const uid = () =>
  Date.now().toString(36) + "-" + Math.random().toString(36).slice(2, 10);
export function empty(zone = systemZone()): State {
  return {
    version: 1,
    prefs: {
      zone,
      wake: 420,
      bed: null,
      weekStart: 1,
      alerts: false,
      reduce: false,
      skin: "sun",
    },
    star: false,
    rules: [],
    sessions: [],
    projects: [],
    weeks: {},
    done: {},
    ignored: [],
    adjust: {},
    focus: null,
    task: null,
    back: false,
    reward: false,
    fromFocus: false,
  };
}
export function freshWeek(): Week {
  return { goals: {}, themes: Array(7).fill(""), note: "", ideas: [] };
}
export function occurs(r: Rule, day: string) {
  return (
    day >= r.day &&
    (!r.until || day <= r.until) &&
    !r.skip.includes(day) &&
    (r.repeat.length ? r.repeat.includes(weekday(day)) : day === r.day)
  );
}
export function check(s: State) {
  const invalid = () => {
    throw new Error("기록의 시간이나 연결 정보가 맞지 않아요.");
  };
  const ids = new Set<string>();
  for (const i of [...s.projects, ...s.sessions, ...s.rules]) {
    if (ids.has(i.id)) invalid();
    ids.add(i.id);
  }
  if (s.prefs.bed === s.prefs.wake || (s.prefs.skin === "star" && !s.star))
    invalid();
  civil(1700000000, s.prefs.zone);
  const projectIds = new Set(s.projects.map((p) => p.id));
  if (
    s.homeOrder &&
    (new Set(s.homeOrder).size !== s.homeOrder.length ||
      s.homeOrder.some((id) => !projectIds.has(id)))
  )
    invalid();
  for (const w of Object.values(s.weeks))
    if (Object.keys(w.goals).some((id) => !projectIds.has(id))) invalid();
  for (const r of s.rules)
    if (r.kind === "fixed" && r.start === r.end) invalid();
  const spans: Span[] = [];
  let opened: string | null = null;
  for (const r of s.sessions) {
    if (r.project && !projectIds.has(r.project)) invalid();
    let last = 0;
    for (const span of r.spans) {
      if (span.start < last || (span.end !== null && span.end < span.start))
        invalid();
      if (span.end === null) {
        if (opened) invalid();
        opened = r.id;
      }
      last = span.end ?? Infinity;
      spans.push(span);
    }
  }
  let end = 0;
  for (const span of spans
    .filter((x) => x.end !== x.start)
    .sort((a, b) => a.start - b.start)) {
    if (span.start < end) invalid();
    end = span.end ?? Infinity;
  }
  if (s.focus && !s.sessions.some((x) => x.id === s.focus && !x.task))
    invalid();
  if (
    s.task &&
    !s.sessions.some(
      (x) =>
        x.id === s.task &&
        x.task &&
        s.rules.some(
          (r) =>
            r.kind === "job" &&
            r.id === x.task!.split("@")[0] &&
            occurs(r, x.task!.split("@")[1]),
        ) &&
        s.done[x.task] === undefined,
    )
  )
    invalid();
  if (s.task ? opened !== s.task : opened && opened !== s.focus) invalid();
  if ((s.back && (!s.focus || opened)) || (s.reward && (!s.star || !s.back)))
    invalid();
  if (s.fromFocus && (!s.focus || !s.task)) invalid();
  return s;
}
// Use the same UTF-8 size limit for SQLite and exported files.
const tooLarge = (raw: string) =>
  raw.length > 5_000_000 && new TextEncoder().encode(raw).length > 15_000_000;
export function parseBackup(raw: string) {
  if (tooLarge(raw)) throw new Error("백업 용량이 너무 커요.");
  try {
    return check(schema.parse(JSON.parse(raw)));
  } catch {
    throw new Error(
      "백업 형식이나 기록이 올바르지 않아요. 기존 기록은 유지돼요.",
    );
  }
}
export function clone(s: State): State {
  return JSON.parse(JSON.stringify(s));
}

type DB = {
  execSync: (sql: string) => void;
  runSync: (sql: string, ...p: (string | number)[]) => { changes: number };
  getFirstSync: <T>(sql: string) => T | null;
};
export function repository(db: DB) {
  db.execSync(
    "PRAGMA journal_mode=WAL;PRAGMA synchronous=FULL;PRAGMA secure_delete=ON;CREATE TABLE IF NOT EXISTS pocket(id INTEGER PRIMARY KEY CHECK(id=1),revision INTEGER NOT NULL,body TEXT NOT NULL);",
  );
  db.runSync(
    "INSERT OR IGNORE INTO pocket VALUES(1,0,?)",
    JSON.stringify(empty()),
  );
  function load() {
    const row = db.getFirstSync<{ body: string; revision: number }>(
      "SELECT body,revision FROM pocket WHERE id=1",
    );
    if (!row) throw new Error("저장 기록을 찾을 수 없어요.");
    return { value: parseBackup(row.body), revision: row.revision };
  }
  let { value, revision } = load();
  function save(next: State) {
    const parsed = schema.safeParse(next);
    if (!parsed.success)
      throw Error("저장할 내용을 확인해 주세요. 기존 기록은 유지돼요.");
    const valid = check(parsed.data);
    const raw = JSON.stringify(valid);
    if (tooLarge(raw))
      throw new Error(
        "저장 한도를 넘었어요. 백업 후 과거 기록을 정리해 주세요.",
      );
    let result;
    try {
      result = db.runSync(
        "UPDATE pocket SET body=?,revision=revision+1 WHERE id=1 AND revision=?",
        raw,
        revision,
      );
    } catch {
      throw Error("저장하지 못했어요. 다시 시도해 주세요.");
    }
    if (result.changes !== 1)
      throw new Error("저장 상태가 바뀌었어요. 앱을 다시 열어 주세요.");
    revision++;
    value = valid;
    return value;
  }
  return {
    get: () => value,
    change: (fn: (s: State) => void) => {
      const next = clone(value);
      fn(next);
      return save(next);
    },
    restore: (raw: string) => save(parseBackup(raw)),
    clear: () => {
      const next = save(empty());
      try {
        db.execSync("PRAGMA wal_checkpoint(TRUNCATE);");
      } catch {}
      return next;
    },
  };
}
