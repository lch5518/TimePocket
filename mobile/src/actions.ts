import { uid, type State, type Session, type Span } from "./data.ts";
import { checkedTitle } from "./projects.ts";
import {
  gaps,
  lookup,
  plan,
  type Plan,
  seconds,
  type Range,
  used,
} from "./plan.ts";
export function focus(s: State) {
  return s.sessions.find((x) => x.id === s.focus);
}
export function task(s: State) {
  return s.sessions.find((x) => x.id === s.task);
}
export const open = (r?: Session) => r?.spans[r.spans.length - 1]?.end === null;
function close(r: Session, t: number) {
  const last = r.spans[r.spans.length - 1];
  if (last.end !== null) return;
  if (last.start > t)
    throw Error(
      "기기 시각이 기록 시작보다 빨라요. 날짜와 시간을 확인해 주세요.",
    );
  last.end = t;
}
export function start(s: State, t: number, project: string | null = null) {
  if (s.focus || s.task) return;
  if (
    project !== null &&
    !s.projects.some((p) => p.id === project && !p.archived)
  )
    throw Error(
      "이 프로젝트를 시작할 수 없어요. 다른 프로젝트를 선택해 주세요.",
    );
  const id = uid();
  s.sessions.push({
    id,
    project,
    title: "",
    memo: "",
    task: null,
    spans: [{ start: t, end: null }],
  });
  s.focus = id;
  s.back = false;
  s.reward = false;
}
export type StartChoice = { id: string } | { title: string } | null;
export function canStartAtHome(s: State, p: Plan) {
  return !s.focus && !s.task && !p.due && (!p.known || p.free > 0);
}
// Home rechecks time at the tap. The explicit override in Today still uses start().
export function startAtHome(s: State, t: number, choice: StartChoice = null) {
  if (!canStartAtHome(s, plan(s, t))) return false;
  let project: string | null = null;
  if (choice && "title" in choice) {
    const title = checkedTitle(s, choice.title);
    project = uid();
    s.projects.push({ id: project, title, archived: false });
  } else if (choice) project = choice.id;
  start(s, t, project);
  return true;
}
export function pause(s: State, t: number) {
  const f = focus(s);
  if (!f || s.task || !open(f)) return;
  close(f, t);
  s.back = false;
}
export function resume(s: State, t: number) {
  const f = focus(s);
  if (!f || s.task || open(f)) return;
  f.spans.push({ start: t, end: null });
  s.back = false;
  s.reward = false;
}
export function finish(s: State, t: number) {
  const f = focus(s);
  if (!f || s.task) return;
  close(f, t);
  s.focus = null;
  s.back = false;
  s.reward = false;
}
export function ignore(s: State, id: string) {
  if (!s.ignored.includes(id)) s.ignored.push(id);
}
export function switchTask(s: State, key: string, t: number) {
  if (s.task) return;
  const i = lookup(s, key, t);
  if (!i || i.done || i.rule.kind !== "job") return;
  const f = focus(s);
  const id = uid();
  s.fromFocus = open(f);
  if (f) close(f, t);
  s.sessions.push({
    id,
    project: null,
    memo: "",
    title: i.rule.title,
    task: key,
    spans: [{ start: t, end: null }],
  });
  s.task = id;
  s.back = false;
  s.reward = false;
  ignore(s, key);
}
export function setRemaining(
  s: State,
  key: string,
  minutes: number,
  t: number,
) {
  s.adjust[key] = used(s, key, t) + minutes * 60;
}
export function complete(s: State, key: string, t: number) {
  if (s.done[key] !== undefined) return;
  const i = lookup(s, key, t);
  if (!i) return;
  const active = task(s);
  if (active?.task === key) {
    close(active, t);
    s.task = null;
    s.back = !!s.focus;
    s.reward = s.fromFocus && !s.star;
    s.fromFocus = false;
    if (s.reward) {
      s.star = true;
      s.prefs.skin = "star";
    }
  }
  s.done[key] = t;
}
export function stopTask(s: State, t: number) {
  const active = task(s);
  if (!active) return;
  close(active, t);
  s.task = null;
  s.back = !!s.focus;
  s.reward = false;
  s.fromFocus = false;
}
export function manualGaps(s: State, r: Range, now: number, except?: Span) {
  if (r.start >= r.end || r.end > now)
    throw Error("이미 지난 시간으로 시작과 종료를 확인해 주세요.");
  const taken = s.sessions.flatMap((x) =>
    x.spans
      .filter((a) => a !== except)
      .map((a) => ({ start: a.start, end: a.end ?? now })),
  );
  const parts = gaps(taken, r.start, r.end);
  if (parts.length === 0) throw Error("이미 기록한 구간이에요.");
  return { parts, overlap: r.end - r.start - seconds(parts) };
}
export function manual(
  s: State,
  r: Range,
  now: number,
  title: string,
  project: string | null,
  edit?: { id: string; index: number },
) {
  const rec = s.sessions.find((x) => x.id === edit?.id);
  const original = rec && edit ? rec.spans[edit.index] : undefined;
  if (edit && (!rec || !original || original.end === null))
    throw Error("저장된 구간을 다시 확인해 주세요.");
  const { parts } = manualGaps(s, r, now, original);
  if (rec && edit) {
    rec.spans.splice(edit.index, 1, ...parts);
    rec.spans.sort((a, b) => a.start - b.start);
  } else
    s.sessions.push({
      id: uid(),
      title,
      project,
      memo: "",
      task: null,
      spans: parts,
    });
}
