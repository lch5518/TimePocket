import type { Session, State } from "./data.ts";

export type Project = State["projects"][number];
export function projectName(s: State, id: string | null) {
  return s.projects.find((p) => p.id === id)?.title ?? "미분류";
}
export function recordName(s: State, r: Session) {
  if (r.title.trim()) return r.title;
  if (r.project) return projectName(s, r.project) + " 몰입";
  return r.task ? "할 일" : "미분류 몰입";
}
export function matchingProject(s: State, input: string, except?: string) {
  return s.projects.find((p) => p.id !== except && p.title === input.trim());
}
export function checkedTitle(s: State, input: string, except?: string) {
  const title = input.trim();
  if (!title || title.length > 80)
    throw Error("프로젝트 이름을 1~80자로 적어 주세요.");
  const existing = matchingProject(s, title, except);
  if (existing)
    throw Error(
      existing.archived
        ? "이번 주에서 보관을 해제하거나 다른 이름을 입력해 주세요."
        : "같은 이름의 프로젝트가 있어요.",
    );
  return title;
}
// Keep the original project index stable when the home order changes.
function ordered(projects: Project[], order: string[] = []) {
  const byId = new Map(
    projects.map(({ id, title, archived }, index) => [
      id,
      { id, title, index, archived },
    ]),
  );
  const result = [];
  for (const id of order) {
    const entry = byId.get(id);
    if (entry) result.push(entry);
    byId.delete(id);
  }
  return result.concat([...byId.values()]);
}
export function homeProjects(projects: Project[], order?: string[]) {
  return ordered(projects, order).flatMap(({ id, title, index, archived }) =>
    archived ? [] : [{ id, title, index }],
  );
}
export function moveHomeProject(s: State, id: string, target: string) {
  const entries = ordered(s.projects, s.homeOrder);
  const visible = entries.filter((p) => !p.archived).map((p) => p.id);
  const from = visible.indexOf(id),
    to = visible.indexOf(target);
  if (from < 0 || to < 0 || from === to) return;
  visible.splice(from, 1);
  visible.splice(to, 0, id);
  // Keep reserved slots for archived projects, even across multiple moves.
  let n = 0;
  s.homeOrder = entries.map((p) => (p.archived ? p.id : visible[n++]));
}
