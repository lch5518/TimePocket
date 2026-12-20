import { empty, freshWeek, parseBackup } from "../src/data.ts";
import { instant } from "../src/clock.ts";

// Synthetic v1 records from the UX document. The optional offset moves Saturday's
// sessions earlier for emulator checks made before 21:00 local time.
export function example(offset = 0) {
  const zone = "Asia/Qatar",
    s = empty(zone);
  s.prefs.bed = 1410;
  s.projects = [
    ["map", "동네 지도 앱"],
    ["book", "독서"],
    ["data", "건축 데이터 정리"],
    ["photo", "사진 정리"],
  ].map(([id, title]) => ({ id, title, archived: id === "photo" }));
  s.weeks["2026-12-14"] = { ...freshWeek(), goals: { map: 360, book: 120 } };
  s.weeks["2026-12-07"] = {
    ...freshWeek(),
    goals: { map: 60, book: 120, data: 90 },
  };
  function add(day, h, m, minutes, project, title) {
    const start = instant(
      "2026-" + day,
      h * 60 + m + (day === "12-19" ? offset : 0),
      zone,
    );
    const record = {
      id: "s" + s.sessions.length,
      spans: [{ start, end: start + minutes * 60 }],
      project,
      title,
      task: null,
      memo: "",
    };
    s.sessions.push(record);
    return record;
  }
  add("11-18", 18, 30, 120, "photo", "여행 사진 선별");
  add("11-22", 9, 0, 90, "book", "에세이 읽기");
  add("12-08", 20, 0, 120, "map", "검색 기능 기획");
  add("12-09", 10, 0, 90, "data", "도면 분류");
  add("12-11", 9, 0, 30, "book", "서평 쓰기");
  add("12-14", 7, 0, 60, "book", "아침 독서");
  add("12-15", 19, 0, 45, "data", "주소 중복 정리");
  add("12-17", 8, 15, 15, null, "아이디어 메모");
  add("12-18", 21, 0, 30, "book", "읽은 내용 정리");
  const map = add("12-19", 18, 0, 120, "map", "지도 화면 다듬기");
  const task = add("12-19", 20, 0, 15, null, "제안서 보내기");
  task.task = "proposal@2026-12-19";
  const start = task.spans[0].end,
    now = start + 45 * 60;
  map.spans.push({ start, end: now });
  return { s: parseBackup(JSON.stringify(s)), now };
}
