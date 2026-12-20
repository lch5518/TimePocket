// Persist instants as epoch seconds. Calendar input is a civil date in the chosen zone.
export const nowSec = () => Math.floor(Date.now() / 1000);
export const pad = (n: number) => String(n).padStart(2, "0");
export const clock = (min: number) =>
  pad(Math.floor(min / 60)) + ":" + pad(min % 60);
export const numberDay = (d: string) => Date.parse(d + "T00:00:00Z") / 1000;
export function addDay(d: string, n: number) {
  return new Date((numberDay(d) + n * 86400) * 1000).toISOString().slice(0, 10);
}
export function weekday(d: string) {
  return new Date(numberDay(d) * 1000).getUTCDay();
}
export function weekOf(d: string, start: number) {
  return addDay(d, -(7 + weekday(d) - start) % 7);
}
export const days = ["일", "월", "화", "수", "목", "금", "토"];
export function dayLabel(d: string) {
  return (
    Number(d.slice(5, 7)) +
    "월 " +
    Number(d.slice(8)) +
    "일 (" +
    days[weekday(d)] +
    ")"
  );
}
export function systemZone() {
  return Intl.DateTimeFormat().resolvedOptions().timeZone || "UTC";
}
const formatters = new Map<string, Intl.DateTimeFormat>();
export function civil(t: number, zone: string) {
  let f = formatters.get(zone);
  if (!f) {
    f = new Intl.DateTimeFormat("en-GB", {
      timeZone: zone,
      hourCycle: "h23",
      year: "numeric",
      month: "2-digit",
      day: "2-digit",
      hour: "2-digit",
      minute: "2-digit",
      second: "2-digit",
    });
    formatters.set(zone, f);
  }
  const v: Record<string, string> = {};
  for (const p of f.formatToParts(t * 1000)) v[p.type] = p.value;
  return {
    day: v.year + "-" + v.month + "-" + v.day,
    minute: (Number(v.hour) % 24) * 60 + Number(v.minute),
    sec: Number(v.second),
  };
}
const instants = new Map<string, number>();
export function instant(day: string, minute: number, zone: string) {
  const k = zone + "|" + day + "|" + minute;
  const hit = instants.get(k);
  if (hit !== undefined) return hit;
  const wall = numberDay(day) + minute * 60;
  let x = wall;
  // Resolve with the local UTC offset. In a spring-forward gap, shift forward by the gap.
  for (let i = 0; i < 4; i++) {
    const c = civil(x, zone);
    const delta = wall - (numberDay(c.day) + c.minute * 60 + c.sec);
    if (delta === 0) break;
    x = i === 3 ? Math.max(x, x + delta) : x + delta;
  }
  if (instants.size > 2048) instants.clear();
  instants.set(k, x);
  return x;
}
export function at(t: number, z: string) {
  return clock(civil(t, z).minute);
}
// Keep full seconds for aggregation and clocks. Lists show minutes, except for short sessions.
export function durationParts(seconds: number) {
  const s = Math.max(0, Math.floor(seconds));
  const hours = Math.floor(s / 3600);
  const minutes = Math.floor(s / 60) % 60;
  const parts: [number, string][] = [];
  if (hours) parts.push([hours, "시간"]);
  if (minutes || !s) parts.push([minutes, "분"]);
  if (s && s < 60) parts.push([s, "초"]);
  return parts;
}
export function duration(seconds: number) {
  return durationParts(seconds)
    .map(([n, unit]) => n + unit)
    .join(" ");
}

export function durationInput(minutes: number) {
  return {
    hours: String(Math.floor(minutes / 60) || ""),
    minutes: String(minutes % 60 || ""),
  };
}
export type DurationInput = ReturnType<typeof durationInput>;

// Allow e.g. 90 in the minutes box and normalize it when the entry is reopened.
export function inputMinutes({ hours, minutes }: DurationInput) {
  if (!/^[0-9]*$/.test(hours.trim()) || !/^[0-9]*$/.test(minutes.trim()))
    return NaN;
  return Number(hours) * 60 + Number(minutes);
}
export function checkedMinutes(
  input: DurationInput,
  kind: "task" | "week" = "task",
) {
  const total = inputMinutes(input);
  const max = kind === "week" ? 7 * 1440 : 1440;
  if (!Number.isInteger(total))
    throw Error("시간과 분은 정수로 입력해 주세요.");
  if (total === 0 && kind === "week") return 0;
  if (total < 1 || total > max)
    throw Error(
      (kind === "week" ? "주간 목표는 " : "예상 시간은 1분 이상 ") +
        duration(max * 60) +
        " 이하로 입력해 주세요.",
    );
  return total;
}
export function hms(s: number) {
  s = Math.max(0, Math.floor(s));
  return (
    pad(Math.floor(s / 3600)) +
    ":" +
    pad(Math.floor(s / 60) % 60) +
    ":" +
    pad(s % 60)
  );
}
