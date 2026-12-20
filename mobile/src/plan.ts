import { addDay, civil, instant } from "./clock.ts";
import { occurs, uid, type Rule, type State, type Session } from "./data.ts";

export type Range = { start: number; end: number };
export type Item = {
  key: string;
  day: string;
  rule: Rule;
  start: number;
  end: number;
  remaining: number;
  deadline: number;
  done: boolean;
};
export type Event = {
  id: string;
  title: string;
  time: number;
  end: number;
  type: "job" | "fixed" | "sleep";
  item?: Item;
};
export function covered(ranges: Range[], from: number, to: number) {
  const result: Range[] = [];
  for (const r of ranges.slice().sort((a, b) => a.start - b.start)) {
    const start = Math.max(from, r.start),
      end = Math.min(to, r.end);
    if (end <= start) continue;
    const last = result[result.length - 1];
    if (last && start <= last.end) last.end = Math.max(last.end, end);
    else result.push({ start, end });
  }
  return result;
}
export function gaps(ranges: Range[], from: number, to: number) {
  const open: Range[] = [];
  let cursor = from;
  for (const r of covered(ranges, from, to)) {
    if (r.start > cursor) open.push({ start: cursor, end: r.start });
    cursor = r.end;
  }
  if (to > cursor) open.push({ start: cursor, end: to });
  return open;
}
export const seconds = (ranges: Range[]) =>
  ranges.reduce((n, r) => n + r.end - r.start, 0);
export function elapsed(x: Session, now: number, start = 0, end = Infinity) {
  return x.spans.reduce(
    (n, r) =>
      n + Math.max(0, Math.min(end, r.end ?? now) - Math.max(start, r.start)),
    0,
  );
}
export function windowFor(s: State, day: string) {
  const { zone, wake, bed } = s.prefs;
  const start = instant(day, bed === null ? 0 : wake, zone);
  const end = instant(
    bed === null || bed < wake ? addDay(day, 1) : day,
    bed ?? 0,
    zone,
  );
  return {
    start,
    end,
    next: instant(addDay(day, 1), bed === null ? 0 : wake, zone),
  };
}
export function activityDay(s: State, now: number) {
  const { zone, wake, bed } = s.prefs;
  const { day, minute } = civil(now, zone);
  return bed !== null && minute < wake ? addDay(day, -1) : day;
}
export function onDay(s: State, r: Rule, day: string, now: number): Item {
  const { bed, wake, zone } = s.prefs;
  const key = r.id + "@" + day;
  const when = (minute: number) =>
    instant(
      bed !== null && bed < wake && minute < wake ? addDay(day, 1) : day,
      minute,
      zone,
    );
  const start = when(r.start);
  const end = instant(
    addDay(civil(start, zone).day, r.end <= r.start ? 1 : 0),
    r.end,
    zone,
  );
  const done = s.done[key] !== undefined;
  const deadline =
    r.deadline === null ? windowFor(s, day).end : when(r.deadline);
  const remaining = done
    ? 0
    : Math.max(0, (s.adjust[key] ?? r.minutes * 60) - used(s, key, now));
  return {
    key,
    rule: r,
    day,
    start: start - r.travel * 60,
    end,
    done,
    remaining,
    deadline,
  };
}
export function used(s: State, key: string, now: number) {
  return s.sessions.reduce(
    (n, x) => n + (x.task === key ? elapsed(x, now) : 0),
    0,
  );
}
export function items(s: State, day: string, now: number) {
  return s.rules
    .filter((r) => occurs(r, day))
    .map((r) => onDay(s, r, day, now));
}
export function lookup(s: State, key: string, now: number) {
  const [id, day] = key.split("@");
  const r = s.rules.find((r) => r.id === id);
  return r && occurs(r, day) ? onDay(s, r, day, now) : undefined;
}
export function editRule(
  s: State,
  item: Item,
  change: Rule | null,
  scope: "once" | "future",
) {
  if (s.sessions.find((x) => x.id === s.task)?.task === item.key)
    throw Error("진행 중인 할 일은 남은 시간을 바꾸거나 먼저 멈춰 주세요.");
  const original = s.rules.find((r) => r.id === item.rule.id)!;
  if (!original.repeat.length) {
    if (change) {
      if (change.day !== item.day) {
        const replacement = change.id + "@" + change.day;
        for (const x of s.sessions)
          if (x.task === item.key) x.task = replacement;
      }
      Object.assign(original, change);
      delete s.adjust[item.key];
    } else s.rules = s.rules.filter((x) => x.id !== original.id);
  } else {
    if (scope === "future") {
      const running = s.sessions.find((x) => x.id === s.task)?.task;
      if (running?.startsWith(original.id + "@") && running >= item.key)
        throw Error("먼저 진행 중인 할 일을 멈춰 주세요.");
      original.until = addDay(item.day, -1);
    } else original.skip.push(item.day);
    if (change) {
      const next = {
        ...change,
        id: uid(),
        day: item.day,
        skip: [],
        until: null,
        repeat: scope === "once" ? [] : change.repeat,
      };
      s.rules.push(next);
      const replacement = next.id + "@" + item.day;
      for (const x of s.sessions) if (x.task === item.key) x.task = replacement;
      if (item.done) s.done[replacement] = s.done[item.key];
    }
  }
  s.ignored = s.ignored.filter((k) => k !== item.key);
}
type Job = {
  key: string;
  deadline: number;
  remaining: number;
  priority: boolean;
};
export function allocate(
  now: number,
  bed: number,
  blocks: Range[],
  jobs: Job[],
) {
  const open = gaps(blocks, now, bed);
  const reserve: Record<string, number> = {};
  let cursor = bed,
    index = open.length - 1,
    shortage = 0;
  // Assign later deadlines first. Place the most important equal-deadline task earliest.
  const order = jobs
    .slice()
    .sort(
      (a, b) =>
        b.deadline - a.deadline ||
        Number(a.priority) - Number(b.priority) ||
        b.key.localeCompare(a.key),
    );
  for (const j of order) {
    cursor = Math.min(j.deadline, cursor);
    let need = j.remaining;
    while (need > 0 && index >= 0) {
      const gap = open[index];
      cursor = Math.min(cursor, gap.end);
      if (cursor <= gap.start) {
        index--;
        continue;
      }
      const spend = Math.min(need, cursor - gap.start);
      cursor -= spend;
      need -= spend;
    }
    if (need > 0) {
      shortage += need;
      cursor = now;
    }
    reserve[j.key] = Math.max(now, cursor);
  }
  const first = blocks
    .filter((b) => b.end > b.start && b.end > now && b.start < bed)
    .reduce((v, b) => Math.min(v, b.start), bed);
  const total = Math.max(
    0,
    seconds(open) - jobs.reduce((n, j) => n + j.remaining, 0),
  );
  return {
    reserve,
    shortage,
    total,
    free: Math.max(0, Math.min(first, cursor) - now),
  };
}
export function plan(s: State, now: number, day = activityDay(s, now)) {
  const { start, end, next } = windowFor(s, day);
  const from = Math.max(start, now);
  const today = items(s, day, now);
  const fixed = [
    ...items(s, addDay(day, -1), now),
    ...today,
    ...items(s, addDay(day, 1), now),
  ].filter(
    (i) => !i.done && i.rule.kind === "fixed" && i.end > from && i.start < end,
  );
  const jobs = today.filter((i) => !i.done && i.rule.kind === "job");
  const sleep = s.prefs.bed !== null && now >= end && now < next;
  const activeTask = s.sessions.find((x) => x.id === s.task)?.task;
  const calc = allocate(
    from,
    end,
    fixed,
    jobs.map((i) => ({ ...i, priority: i.rule.priority })),
  );
  const events: Event[] = [
    ...fixed.map((i) => ({
      id: i.key,
      type: "fixed" as const,
      title: i.rule.title,
      time: i.start,
      end: i.end,
      item: i,
    })),
    ...jobs
      .filter((i) => i.key !== activeTask)
      .map((i) => ({
        id: i.key,
        type: "job" as const,
        title: i.rule.title,
        time: i.remaining === 0 ? from : calc.reserve[i.key],
        end: i.deadline,
        item: i,
      })),
  ];
  if (s.prefs.bed !== null)
    events.push({
      id: "sleep@" + day,
      title: "잠들 시간이에요",
      time: end,
      end: next,
      type: "sleep",
    });
  const rank = { sleep: 0, fixed: 1, job: 2 };
  events.sort(
    (a, b) =>
      a.time - b.time ||
      rank[a.type] - rank[b.type] ||
      a.end - b.end ||
      Number(b.item?.rule.priority ?? false) -
        Number(a.item?.rule.priority ?? false) ||
      a.id.localeCompare(b.id),
  );
  const protectedNow = events.find(
    (e) => e.type !== "job" && e.time <= now && e.end > now,
  );
  const due = s.task
    ? undefined
    : (protectedNow ??
      events.find(
        (e) => e.time <= now && e.type === "job" && !s.ignored.includes(e.id),
      ));
  const overlap =
    seconds(
      fixed
        .map((i) => ({
          start: Math.max(i.start, from),
          end: Math.min(end, i.end),
        }))
        .filter((x) => x.end > x.start),
    ) - seconds(covered(fixed, from, end));
  const known =
    s.prefs.bed !== null ||
    fixed.length > 0 ||
    jobs.some((x) => x.deadline < end);
  return {
    ...calc,
    day,
    start,
    end,
    next,
    events,
    today,
    protectedNow,
    due,
    known,
    overlap,
    sleep,
  };
}
export type Plan = ReturnType<typeof plan>;
export function reminders(s: State, now: number) {
  if (!s.prefs.alerts) return [];
  const candidate = new Map<string, Event>();
  const first = activityDay(s, now);
  for (let i = 0; i < 8; i++) {
    const p = plan(s, now, addDay(first, i));
    for (const event of p.events) {
      if (
        event.time <= now ||
        s.ignored.includes(event.id) ||
        candidate.has(event.id)
      )
        continue;
      candidate.set(event.id, event);
    }
  }
  const times = new Set<number>();
  return [...candidate.values()]
    .sort((a, b) => a.time - b.time)
    .filter((e) => {
      if (times.has(e.time)) return false;
      times.add(e.time);
      return true;
    })
    .slice(0, 48);
}

export function weekBudget(s: State, day: string, now: number) {
  const zone = s.prefs.zone,
    a = instant(day, 0, zone),
    b = instant(addDay(day, 7), 0, zone);
  const fixed = [];
  let jobs = 0;
  for (let i = -1; i < 7; i++) {
    const d = addDay(day, i),
      window = windowFor(s, d);
    if (s.prefs.bed !== null)
      fixed.push({ start: window.end, end: window.next });
    for (const item of items(s, d, now)) {
      if (item.rule.kind === "fixed") fixed.push(item);
      else if (i >= 0) jobs += item.rule.minutes * 60;
    }
  }
  return { a, b, budget: b - a - seconds(covered(fixed, a, b)) - jobs };
}

export function projectTotals(s: State, t: number, from: number, to: number) {
  const map = new Map<string | null, number>();
  for (const r of s.sessions) {
    const n = elapsed(r, t, from, to);
    if (n) map.set(r.project, (map.get(r.project) ?? 0) + n);
  }
  return [...map.entries()].sort((a, b) => b[1] - a[1]);
}
