import { useState } from "react";
import { createPortal } from "react-dom";
const pad = (v) => String(v).padStart(2, "0");
export default function Picker({ value, mode, onValueChange, onDismiss }) {
  const date = mode === "date";
  const [selected, set] = useState(
    date
      ? [
          value.getFullYear(),
          pad(value.getMonth() + 1),
          pad(value.getDate()),
        ].join("-")
      : pad(value.getHours()) + ":" + pad(value.getMinutes()),
  );
  const apply = () => {
    if (!selected) return;
    const day = date
      ? new Date(selected + "T12:00:00")
      : new Date("2026-01-02T" + selected);
    if (Number.isFinite(day.getTime())) onValueChange(null, day);
  };
  return createPortal(
    <div className="veil" onClick={onDismiss}>
      <section
        className="dialog"
        role="dialog"
        aria-modal="true"
        onClick={(e) => e.stopPropagation()}
      >
        <h2>{date ? "날짜 선택" : "시간 선택"}</h2>
        <input
          type={mode}
          min={date ? "1970-01-01" : undefined}
          max={date ? "2200-12-31" : undefined}
          value={selected}
          onChange={(e) => set(e.target.value)}
        />
        <button className="positive" disabled={!selected} onClick={apply}>
          확인
        </button>
        <button onClick={onDismiss}>취소</button>
      </section>
    </div>,
    document.body,
  );
}
