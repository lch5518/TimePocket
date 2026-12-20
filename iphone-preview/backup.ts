import { parseBackup } from "../mobile/src/data";
import { confirm, report } from "../mobile/src/ui";
export function exportBackup(state) {
  const data = new Blob([JSON.stringify(state)], { type: "application/json" });
  const a = document.createElement("a");
  a.href = URL.createObjectURL(data);
  a.download = "TimePocket-" + Date.now() + ".json";
  document.body.appendChild(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(a.href), 60000);
}
export function restore(u) {
  const picker = document.createElement("input");
  picker.type = "file";
  picker.accept = ".json,application/json";
  picker.onchange = async () => {
    const file = picker.files?.[0];
    if (!file) return;
    try {
      if (file.size > 15000000)
        throw Error("15MB 이하의 JSON 파일을 선택해 주세요.");
      const data = parseBackup(await file.text());
      data.prefs.alerts = false;
      confirm(
        "Safari에 복원할까요?",
        "프로젝트 " +
          data.projects.length +
          "개 · 기록 " +
          data.sessions.length +
          "개\n이 브라우저의 기록과 설정이 바뀌어요.",
        "복원",
        () => u.restore(JSON.stringify(data)),
        true,
      );
    } catch (err) {
      report(err);
    }
  };
  picker.click();
}
