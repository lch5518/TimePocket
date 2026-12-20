import { addDay, civil, dayLabel, instant, weekOf, at, pad } from "./clock.ts";
import type { State, Session } from "./data.ts";
import { elapsed, projectTotals } from "./plan.ts";

export type Period = "day" | "week" | "month" | "all";
export const periodNames: Record<Period, string> = {
  day: "하루",
  week: "한 주",
  month: "한 달",
  all: "전체",
};
export function currentPeriodLabel(mode: Period) {
  return { day: "오늘", week: "이번 주", month: "이번 달", all: "전체 기간" }[
    mode
  ];
}
export type UsageSpan = { start: number; end: number; ongoing: boolean };
export type Entry = {
  record: Session;
  spans: UsageSpan[];
  seconds: number;
  latest: number;
};
export type Allocation = {
  id: string | null;
  title: string;
  archived: boolean;
  seconds: number;
  goal: number | null;
  percent: number | null;
  index: number;
  count: number;
};

function monthStart(day: string) {
  return day.slice(0, 7) + "-01";
}
function nextMonth(day: string) {
  return monthStart(addDay(monthStart(day), 32));
}
export function stepDate(
  anchor: string,
  mode: Period,
  direction: -1 | 1,
  today: string,
) {
  if (mode === "all") return anchor;
  let next: string;
  if (mode === "month") {
    const month =
      direction === -1
        ? monthStart(addDay(monthStart(anchor), -1))
        : nextMonth(anchor);
    const last = addDay(nextMonth(month), -1);
    next = addDay(
      month,
      Math.min(Number(anchor.slice(-2)), Number(last.slice(-2))) - 1,
    );
  } else next = addDay(anchor, (mode === "week" ? 7 : 1) * direction);
  return next > today ? today : next;
}
// Half-open civil periods. Compute both boundaries in the configured zone, even on DST days.
export function periodBounds(
  s: State,
  now: number,
  mode: Period,
  base?: string,
) {
  const { zone, weekStart } = s.prefs;
  const today = civil(now, zone).day;
  const anchor = !base || base > today ? today : base;
  const first =
    mode === "week"
      ? weekOf(anchor, weekStart)
      : mode === "month"
        ? monthStart(anchor)
        : anchor;
  const after =
    mode === "month"
      ? nextMonth(first)
      : addDay(first, mode === "week" ? 7 : 1);
  const current = mode === "all" || today < after;
  const from = mode === "all" ? 0 : instant(first, 0, zone);
  const to = current ? now : instant(after, 0, zone);
  const last = addDay(after, -1);
  const stamp = (day: string, full = false) =>
    (full || day.slice(0, 4) !== today.slice(0, 4)
      ? day.slice(0, 4) + "년 "
      : "") + dayLabel(day).split(" (")[0];
  const label =
    mode === "all"
      ? "전체 기간"
      : mode === "month"
        ? first.slice(0, 4) + "년 " + Number(first.slice(5, 7)) + "월"
        : mode === "day"
          ? (first.slice(0, 4) === today.slice(0, 4)
              ? ""
              : first.slice(0, 4) + "년 ") + dayLabel(first)
          : stamp(first) +
            " – " +
            (last.slice(0, 7) === first.slice(0, 7)
              ? Number(last.slice(-2)) + "일"
              : stamp(last, first.slice(0, 4) !== last.slice(0, 4)));
  return { mode, first, after, current, from, to, today, anchor, label };
}
export type Bounds = ReturnType<typeof periodBounds>;

// Cache completed work until an edit or local midnight. Only the active focus
// needs to be measured again on a tick. Project buttons are shown between sessions.
export function homeUsage(s: State, now: number) {
  const { from } = periodBounds(s, now, "day");
  const byProject = new Map<string, number>();
  let completed = 0;
  let current: Session | undefined;
  for (const record of s.sessions) {
    const seconds = elapsed(record, now, from, now);
    if (record.project && seconds) {
      byProject.set(
        record.project,
        (byProject.get(record.project) ?? 0) + seconds,
      );
    }
    if (record.task) continue;
    if (record.id === s.focus) current = record;
    else completed += seconds;
  }
  return {
    byProject,
    focusAt: (t: number) =>
      completed + (current ? elapsed(current, t, from, t) : 0),
  };
}

export function usage(s: State, now: number, mode: Period, base?: string) {
  const bounds = periodBounds(s, now, mode, base);
  const { from, to, first, current } = bounds;
  const goals = mode === "week" ? s.weeks[first]?.goals : undefined;
  const totals = new Map(projectTotals(s, now, from, to));
  const total = Array.from(totals.values()).reduce((n, x) => n + x, 0);
  const entries: Entry[] = [];
  const counts = new Map<string | null, number>();
  const interruptions = new Map<number, Entry>();
  for (const record of s.sessions) {
    const spans: UsageSpan[] = [];
    let seconds = 0;
    for (const span of record.spans) {
      const start = Math.max(span.start, from),
        end = Math.min(span.end ?? now, to);
      // Keep a just-created or zero-duration record editable, but never count it in two periods.
      if (
        end < start ||
        (end === start &&
          !(
            span.start === start &&
            (span.end === span.start || span.end === null) &&
            (start < to || current)
          ))
      )
        continue;
      spans.push({ start, end, ongoing: span.end === null && current });
      seconds += end - start;
    }
    if (!spans.length) continue;
    const entry = { record, seconds, spans, latest: spans.at(-1)!.start };
    entries.push(entry);
    counts.set(record.project, (counts.get(record.project) ?? 0) + 1);
    if (record.task && seconds > 0) interruptions.set(spans[0].start, entry);
  }
  entries.sort(
    (a, b) => b.latest - a.latest || a.record.id.localeCompare(b.record.id),
  );
  const rows: Allocation[] = [];
  function add(
    id: string | null,
    title: string,
    index: number,
    archived: boolean,
  ) {
    const seconds = totals.get(id) ?? 0;
    const count = counts.get(id) ?? 0;
    const minutes = id && goals && Object.hasOwn(goals, id) ? goals[id] : 0;
    const goal = minutes > 0 ? minutes * 60 : null;
    if (!count && (!id || (!goal && (!current || archived)))) return;
    rows.push({
      id,
      title,
      index,
      archived,
      seconds,
      count,
      goal,
      percent: total ? Math.round((100 * seconds) / total) : null,
    });
  }
  s.projects.forEach((x, i) => add(x.id, x.title, i, x.archived));
  rows.sort(
    (a, b) => b.seconds - a.seconds || a.title.localeCompare(b.title, "ko"),
  );
  add(null, "미분류", -1, false);
  return { bounds, total, rows, entries, interruptions };
}
export type Usage = ReturnType<typeof usage>;
export function progress(row: Allocation) {
  if (!row.goal) return null;
  const fraction = row.seconds / row.goal;
  return {
    fraction: Math.min(1, fraction),
    percent: Math.round(100 * fraction),
    left: row.goal - row.seconds,
  };
}
export function intervalLabel(span: UsageSpan, zone: string) {
  const a = civil(span.start, zone).day,
    b = civil(span.end, zone).day;
  const short = !span.ongoing && span.end - span.start < 60;
  const time = (t: number) =>
    at(t, zone) + (short ? ":" + pad(civil(t, zone).sec) : "");
  return (
    time(span.start) +
    " – " +
    (span.ongoing
      ? "진행 중"
      : (a !== b ? dayLabel(b) + " " : "") + time(span.end))
  );
}
// Only explain a gap when a separate task was actually recorded at the handoff.
export function interveningTasks(report: Usage, entry: Entry) {
  if (entry.record.task) return [];
  const out: Entry[] = [];
  for (let i = 0; i < entry.spans.length - 1; i++) {
    let cursor = entry.spans[i].end;
    const until = entry.spans[i + 1].start;
    while (cursor < until) {
      const other = report.interruptions.get(cursor);
      if (
        !other ||
        other.spans.length !== 1 ||
        other.spans[0].end > until ||
        other.spans[0].end <= cursor
      )
        break;
      if (other.record.project !== entry.record.project) out.push(other);
      cursor = other.spans[0].end;
    }
  }
  return out;
}
